//! Differential tests of damage tracking through the public `Frame` API: a context that keeps its
//! framebuffer and draws only what `trackDamage` reports, against one that draws every frame whole.
// tidy: allow-file(line-too-long) scene literals written one per line, as a reader draws them
// tidy: allow-file(missing-assertion) test harness: the expectations are the assertions
// tidy: allow-file(large-generic-function) one harness copy per scene, a few scenes

const std = @import("std");
const testing = std.testing;
const damage = @import("damage.zig");
const mem = @import("../core/mem.zig");
const types = @import("../core/types.zig");
const Id = types.Id;
const Region = damage.Region;
const cull = damage.cull;
const max_rects = damage.max_rects;
const R = @Vector(max_rects, f32);
const Spanned = @import("../runtime/spanned.zig").Spanned;

// ---- audit-draw: proving tests (findings/audit-draw.md) -----------------------------------

/// Two contexts build the same frames: one tracks damage and draws into a kept framebuffer
/// (`sw.Setup.draw`), the other draws every frame whole into its own.
const Audit = struct {
    const context = @import("../runtime/context.zig");
    const Frame = @import("../runtime/frame.zig").Frame;
    const sw = @import("../render/sw/sw.zig");
    const font = @import("../render/sw/font.zig");
    const Input = @import("../core/input.zig").Input;
    const Quad = @import("draw_list.zig").Quad;
    const fb_w = 160;
    const fb_h = 96;
    const limits: context.Limits = .{ .nodes = 64, .texts = 16, .customs = 4, .strings = 1024, .damage = true };

    const Side = struct {
        buf: [context.Context.requiredBytes(limits)]u8 align(mem.column_align) = undefined,
        px: [sw.Framebuffer.len(fb_w, fb_h)]u32 = undefined,
        glyphs: [256]Quad = undefined,
        first: [limits.texts]u32 = undefined,
        count: [limits.texts]u32 = undefined,
    };

    const Result = struct {
        /// The first frame whose kept picture differs from the whole one.
        stale: ?usize = null,
        /// Pixels that differ in that frame.
        pixels: usize = 0,
        /// Damage rects the tracking context reported in the last frame.
        rects: u32 = 0,
        /// Bounds of the differing pixels, and the damage of that frame.
        box: [4]usize = .{ 0, 0, 0, 0 },
        damage: Region = .empty,
        /// Of the differing pixels: those inside a damage rect, and those the frame left as they were.
        inside: usize = 0,
        kept: usize = 0,
        /// Quads the tracking context's last frame kept.
        quads: u32 = 0,
        /// The first differing pixel: kept, whole, and kept before this frame.
        sample: [3]u32 = .{ 0, 0, 0 },
    };

    fn run(comptime builder: fn (*Frame, usize) void, frames: usize) !Result {
        return runWith(struct {
            fn build(f: *Frame, i: usize) void {
                builder(f, i);
            }
            fn end(f: *Frame, _: usize) context.Output {
                return f.end(.{});
            }
        }, frames);
    }

    /// `run` over `Sc.build(f, i)` and `Sc.end(f, i)`.
    fn runWith(comptime Sc: type, frames: usize) !Result {
        return runMode(Sc, frames, false);
    }

    /// `runWith`; with `rounded` the tracking context keeps its list whole and the harness culls
    /// it against the region rounded outwards to whole pixels, which is what the back end
    /// scissors to (`Region.scissor`).
    fn runMode(comptime Sc: type, frames: usize, comptime rounded: bool) !Result {
        const S = struct {
            var part: Side = .{};
            var full: Side = .{};
            var prev: [sw.Framebuffer.len(fb_w, fb_h)]u32 = undefined;
        };
        @memset(&S.prev, 0);
        var part_ctx = try context.Context.init(&S.part.buf, limits);
        var full_ctx = try context.Context.init(&S.full.buf, limits);
        if (rounded) part_ctx.trackDamageWhole() else part_ctx.trackDamage();
        if (@hasDecl(Sc, "setup")) {
            Sc.setup(&part_ctx, 0);
            Sc.setup(&full_ctx, 1);
        }
        var part_fb = sw.Framebuffer.init(&S.part.px, fb_w, fb_h, .rgba8);
        var full_fb = sw.Framebuffer.init(&S.full.px, fb_w, fb_h, .rgba8);
        @memset(&S.part.px, 0);
        @memset(&S.full.px, 0);
        // Physical pixels per logical one: a scene's `scale`, else 1.
        const scale: f32 = if (@hasDecl(Sc, "scale")) Sc.scale else 1;
        const in: Input = .{ .viewport = .{ fb_w / scale, fb_h / scale }, .scale = scale };
        var res: Result = .{};
        for (0..frames) |i| {
            inline for (.{ &part_ctx, &full_ctx }, .{ &S.part, &S.full }, .{ &part_fb, &full_fb }, .{ true, false }) |ctx, side, fb, tracked| {
                var f = ctx.begin(&in);
                Sc.build(&f, i);
                const out = Sc.end(&f, i);
                if (tracked) res.rects = out.draw.damage.count();
                if (tracked) res.damage = out.draw.damage;
                if (tracked) res.quads = out.draw.quad_len;
                if (tracked and rounded) {
                    var g = ctx.draw.damage;
                    const k: R = @splat(scale);
                    g.x0 = @floor(g.x0 * k) / k;
                    g.y0 = @floor(g.y0 * k) / k;
                    g.x1 = @ceil(g.x1 * k) / k;
                    g.y1 = @ceil(g.y1 * k) / k;
                    cull(&ctx.draw, &g);
                }
                var setup: sw.Setup = .{ .gfx = .{ .images = &font.images } };
                setup.draw(fb, out.draw, font.glyphs(out.draw, &side.glyphs, &side.first, &side.count), .black, scale);
            }
            var diff: usize = 0;
            var box: [4]usize = .{ fb_w, fb_h, 0, 0 };
            res.inside = 0;
            res.kept = 0;
            for (part_fb.pixels, full_fb.pixels, &S.prev, 0..) |a, b, *was, at| {
                defer was.* = a;
                if (a == b) continue;
                diff += 1;
                const x = at % part_fb.stride;
                const y = at / part_fb.stride;
                box = .{ @min(box[0], x), @min(box[1], y), @max(box[2], x + 1), @max(box[3], y + 1) };
                res.kept += @intFromBool(a == was.*);
                const fx: f32 = @floatFromInt(x);
                const fy: f32 = @floatFromInt(y);
                res.inside += @intFromBool(part_ctx.draw.damage.touches(.{ fx, fy, fx + 1, fy + 1 }));
                if (diff == 1) res.sample = .{ a, b, was.* };
            }
            if (diff != 0) {
                res.stale = i;
                res.pixels = diff;
                res.box = box;
                res.damage = part_ctx.draw.damage;
                return res;
            }
        }
        return res;
    }

    const bg: types.Style = .{ .size = .{ .px(fb_w), .px(fb_h) }, .fill = .rgb(10, 10, 10) };

    fn hidden(f: *Frame, i: usize) void {
        _ = f.open(Id.from("bg"), bg);
        _ = f.leaf(Id.from("box"), .{ .size = .{ .px(40), .px(20) }, .fill = .rgb(200, 0, 0), .participation = if (i == 1) .hidden else .all });
        f.close();
    }

    fn clipToggle(f: *Frame, i: usize) void {
        _ = f.open(Id.from("bg"), bg);
        _ = f.open(Id.from("card"), .{ .float = true, .offset = .{ 40, 30 }, .size = .{ .px(60), .px(30) }, .clip = i != 1 });
        _ = f.leaf(Id.from("glow"), .{ .size = .{ .px(60), .px(30) }, .fill = .rgb(255, 255, 0), .params = features.shadow(6) });
        f.close();
        f.close();
    }

    fn moved(f: *Frame, i: usize) void {
        _ = f.open(Id.from("bg"), bg);
        const x: f32 = @floatFromInt(10 + 30 * i);
        _ = f.leaf(Id.from("shadow"), .{ .float = true, .offset = .{ x, 30 }, .size = .{ .px(30), .px(20) }, .fill = .rgba(255, 255, 255, 160), .radius = 4, .params = features.shadow(4) });
        _ = f.leaf(Id.from("box"), .{ .float = true, .offset = .{ x, 30 }, .size = .{ .px(30), .px(20) }, .fill = .rgba(200, 0, 0, 128), .radius = 4, .transform = .{ 0.9, 0.3, -0.3, 0.9, 0, 0 } });
        if (i != 2) _ = f.text("hello", .{ .color = if (i == 3) .rgb(0, 255, 0) else .white });
        f.close();
    }
};
const features = @import("features.zig");

test "audit: the differential harness itself sees moves, shadows, transforms, removal and text" {
    const r = try Audit.run(Audit.moved, 5);
    try testing.expectEqual(@as(?usize, null), r.stale);
}

test "audit: a node hidden by Style.participation leaves its pixels in the kept framebuffer" {
    const r = try Audit.run(Audit.hidden, 3);
    try testing.expectEqual(@as(?usize, null), r.stale);
}

test "audit: a parent that stops clipping leaves its child's shadow cut in the kept framebuffer" {
    const r = try Audit.run(Audit.clipToggle, 3);
    try testing.expectEqual(@as(?usize, null), r.stale);
}

test "audit: commands encoded again after the cull name quads the cull removed" {
    // What lcgf_app's software window does for a frame with a `Frame.textSpans` leaf
    // (src/app/text.zig `Bitmap.end`): `trackDamage`, then `end(.{ .text = spanned.mono() })`.
    const protocol = @import("../text/protocol.zig");
    const S = struct {
        var buf: [Audit.context.Context.requiredBytes(Audit.limits)]u8 align(mem.column_align) = undefined;
        var rows: [Spanned.requiredBytes(4)]u8 align(mem.column_align) = undefined;
    };
    var ctx = try Audit.context.Context.init(&S.buf, Audit.limits);
    ctx.trackDamage();
    var carver: mem.Carver = .{ .buf = &S.rows };
    var spanned: Spanned = .init(&carver, 4);
    ctx.enableSpans(&spanned);
    const in: Audit.Input = .{ .viewport = .{ Audit.fb_w, Audit.fb_h } };
    const spans = [_]protocol.Span{.{ .start = 6, .style = .{ .color = .rgb(255, 0, 0) } }};
    for (0..2) |i| {
        var f = ctx.begin(&in);
        _ = f.open(Id.from("bg"), Audit.bg);
        // Unchanged, so the second frame's cull drops it; `b` changes and is kept.
        _ = f.leaf(Id.from("a"), .{ .size = .{ .px(40), .px(10) }, .fill = .rgb(0, 0, 200) });
        _ = f.textSpans("hello world", .{}, &spans, .{});
        _ = f.leaf(Id.from("b"), .{ .size = .{ .px(40), .px(10) }, .fill = if (i == 0) .rgba(200, 0, 0, 128) else .rgba(0, 200, 0, 128) });
        f.close();
        const out = f.end(.{ .text = spanned.mono() });
        const d = out.draw;
        // What every back end assumes (sw.zig `drawBatch`: `s.quads[batch.first..][0..batch.count]`
        // over `quads[0..quad_len]`).
        var drawn: u32 = 0;
        for (0..d.cmd_len) |k| switch (d.command(@intCast(k))) {
            .quads => |b| {
                try testing.expect(b.first + b.count <= d.quad_len);
                drawn += b.count;
            },
            else => {},
        };
        try testing.expectEqual(d.quad_len, drawn);
    }
}

test "audit: a span's colour is not a paint input of its run, so changing it damages nothing" {
    const protocol = @import("../text/protocol.zig");
    const S = struct {
        var buf: [Audit.context.Context.requiredBytes(Audit.limits)]u8 align(mem.column_align) = undefined;
        var rows: [Spanned.requiredBytes(4)]u8 align(mem.column_align) = undefined;
    };
    var ctx = try Audit.context.Context.init(&S.buf, Audit.limits);
    ctx.trackDamageWhole();
    var carver: mem.Carver = .{ .buf = &S.rows };
    var spanned: Spanned = .init(&carver, 4);
    ctx.enableSpans(&spanned);
    const in: Audit.Input = .{ .viewport = .{ Audit.fb_w, Audit.fb_h } };
    const red = [_]protocol.Span{.{ .start = 6, .style = .{ .color = .rgb(255, 0, 0) } }};
    const blue = [_]protocol.Span{.{ .start = 6, .style = .{ .color = .rgb(0, 0, 255) } }};
    var rects: [2]u32 = undefined;
    for (0..2) |i| {
        var f = ctx.begin(&in);
        _ = f.open(Id.from("bg"), Audit.bg);
        _ = f.textSpans("hello world", .{}, if (i == 0) &red else &blue, .{});
        f.close();
        const out = f.end(.{ .text = spanned.mono() });
        rects[i] = out.draw.damage.count();
    }
    try testing.expectEqual(1, rects[0]);
    // "world" is drawn blue where it was red: its rect is owed.
    try testing.expect(rects[1] > 0);
}

test "audit: a node raised to another stacking layer damages nothing" {
    const overlay = @import("../layout/overlay.zig");
    const S = struct {
        var layers: [
            blk: {
                var counter: mem.Carver = .{ .buf = null };
                _ = overlay.Layers.init(&counter, Audit.limits.nodes);
                break :blk counter.off;
            }
        ]u8 align(mem.column_align) = undefined;
        var ly: overlay.Layers = undefined;

        fn build(f: *Audit.Frame, _: usize) void {
            _ = f.open(Id.from("bg"), Audit.bg);
            _ = f.leaf(Id.from("back"), .{ .float = true, .offset = .{ 20, 20 }, .size = .{ .px(60), .px(40) }, .fill = .rgb(200, 0, 0) });
            _ = f.leaf(Id.from("front"), .{ .float = true, .offset = .{ 50, 30 }, .size = .{ .px(60), .px(40) }, .fill = .rgb(0, 0, 200) });
            f.close();
        }
        fn end(f: *Audit.Frame, i: usize) Audit.context.Output {
            // The second frame raises "back" (row 2: the root, bg, back) over "front".
            ly.reset();
            if (i == 1) ly.c.own[2] = 1;
            return f.end(.{ .text = @import("../text/protocol.zig").Mono{}, .layers = &ly });
        }
    };
    var carver: mem.Carver = .{ .buf = &S.layers };
    S.ly = overlay.Layers.init(&carver, Audit.limits.nodes);
    const r = try Audit.runWith(S, 3);
    try testing.expectEqual(@as(?usize, null), r.stale);
}

test "audit: a text run drawn on more lines than it measured leaves its colour stale" {
    // `TextStyle.wrap` is false (the default): `Mono.measure` gives the run one line, which is
    // all `hashInto` adds to the node's bounds, but `Mono.quads` wraps the bytes at the run's
    // width, so "hello world" in a 30 px box draws lines below the measured one.
    const r = try Audit.run(struct {
        fn build(f: *Audit.Frame, i: usize) void {
            _ = f.open(Id.from("bg"), Audit.bg);
            _ = f.textStyled("hello world", .{ .px = 10, .color = if (i == 1) .rgb(255, 0, 0) else .white }, .{ .size = .{ .px(30), .px(12) } });
            f.close();
        }
    }.build, 3);
    if (r.stale != null) std.debug.print("audit narrow text: frame {?d}: {d} px differ in {any}, damage {any}\n", .{ r.stale, r.pixels, r.box, r.damage.rect(0) });
    try testing.expectEqual(@as(?usize, null), r.stale);
}

test "audit: a text leaf hidden by Style.participation leaves its glyphs" {
    const r = try Audit.run(struct {
        fn build(f: *Audit.Frame, i: usize) void {
            _ = f.open(Id.from("bg"), Audit.bg);
            _ = f.textStyled("hello", .{ .px = 10 }, .{ .participation = if (i == 1) .hidden else .all });
            f.close();
        }
    }.build, 3);
    try testing.expectEqual(@as(?usize, null), r.stale);
}
test "audit: a cull before decorate leaves no batch past the quads (Frame API, span decorations)" {
    const protocol = @import("../text/protocol.zig");
    const S = struct {
        var buf: [Audit.context.Context.requiredBytes(Audit.limits)]u8 align(mem.column_align) = undefined;
        var rows: [Spanned.requiredBytes(4)]u8 align(mem.column_align) = undefined;
    };
    var ctx = try Audit.context.Context.init(&S.buf, Audit.limits);
    ctx.trackDamage();
    var carver: mem.Carver = .{ .buf = &S.rows };
    var spanned: Spanned = .init(&carver, 4);
    ctx.enableSpans(&spanned);
    const in: Audit.Input = .{ .viewport = .{ Audit.fb_w, Audit.fb_h } };
    const spans = [_]protocol.Span{
        .{ .start = 0, .style = .{}, .decoration = .{ .underline = true } },
        .{ .start = 6, .style = .{ .color = .rgb(255, 0, 0) }, .decoration = .{ .strike = true } },
    };
    for (0..3) |i| {
        var f = ctx.begin(&in);
        _ = f.open(Id.from("bg"), Audit.bg);
        _ = f.leaf(Id.from("a"), .{ .size = .{ .px(40), .px(10) }, .fill = .rgb(0, 0, 200) });
        _ = f.textSpans("hello world", .{}, &spans, .{});
        _ = f.leaf(Id.from("b"), .{ .size = .{ .px(40), .px(10) }, .fill = if (i == 1) .rgba(200, 0, 0, 128) else .rgba(0, 200, 0, 128) });
        f.close();
        const d = f.end(.{ .text = spanned.mono() }).draw;
        var drawn: u32 = 0;
        for (0..d.cmd_len) |k| switch (d.command(@intCast(k))) {
            .quads => |b| {
                try testing.expect(b.first + b.count <= d.quad_len);
                drawn += b.count;
            },
            else => {},
        };
        try testing.expectEqual(d.quad_len, drawn);
    }
}

/// The damage rects of the second frame of a `textSpans` leaf whose spans are `first`, then `second`.
fn spanDamage(first: []const @import("../text/protocol.zig").Span, second: []const @import("../text/protocol.zig").Span) !u32 {
    const S = struct {
        var buf: [Audit.context.Context.requiredBytes(Audit.limits)]u8 align(mem.column_align) = undefined;
        var rows: [Spanned.requiredBytes(4)]u8 align(mem.column_align) = undefined;
    };
    var ctx = try Audit.context.Context.init(&S.buf, Audit.limits);
    ctx.trackDamageWhole();
    var carver: mem.Carver = .{ .buf = &S.rows };
    var spanned: Spanned = .init(&carver, 4);
    ctx.enableSpans(&spanned);
    const in: Audit.Input = .{ .viewport = .{ Audit.fb_w, Audit.fb_h } };
    var rects: u32 = 0;
    for (0..3) |i| {
        var f = ctx.begin(&in);
        _ = f.open(Id.from("bg"), Audit.bg);
        _ = f.textSpans("hello world", .{}, if (i == 1) second else first, .{});
        f.close();
        const out = f.end(.{ .text = spanned.mono() });
        // Frame 1 changes the spans; frame 2 changes them back, frame 0 is whole.
        if (i == 1) rects = out.draw.damage.count();
    }
    return rects;
}

test "audit: a span's size, font, decoration or start is a paint input" {
    const protocol = @import("../text/protocol.zig");
    const base = [_]protocol.Span{.{ .start = 6, .style = .{ .px = 12 } }};
    const big = [_]protocol.Span{.{ .start = 6, .style = .{ .px = 20 } }};
    const face = [_]protocol.Span{.{ .start = 6, .style = .{ .px = 12, .font = @fromBackingInt(1) } }};
    const line = [_]protocol.Span{.{ .start = 6, .style = .{ .px = 12 }, .decoration = .{ .underline = true } }};
    const later = [_]protocol.Span{.{ .start = 8, .style = .{ .px = 12 } }};
    for ([_][]const protocol.Span{ &big, &face, &line, &later }) |changed| {
        try testing.expect(try spanDamage(&base, changed) > 0);
    }
    // The same spans damage nothing.
    try testing.expectEqual(0, try spanDamage(&base, &base));
}

test "audit: a wrapping run still draws the lines it measures, a non-wrapping one never breaks" {
    const protocol = @import("../text/protocol.zig");
    const S = struct {
        var buf: [Audit.context.Context.requiredBytes(Audit.limits)]u8 align(mem.column_align) = undefined;
        var quads: [64]Audit.Quad = undefined;
        var first: [Audit.limits.texts]u32 = undefined;
        var count: [Audit.limits.texts]u32 = undefined;
    };
    var ctx = try Audit.context.Context.init(&S.buf, Audit.limits);
    const in: Audit.Input = .{ .viewport = .{ Audit.fb_w, Audit.fb_h } };
    var f = ctx.begin(&in);
    _ = f.open(Id.from("bg"), Audit.bg);
    // 11 bytes of 10 px (5 px a cell, here the bundled font's advance) in a 30 px box.
    const narrow: types.Style = .{ .size = .{ .px(30), .fit } };
    _ = f.textStyled("hello world", .{ .px = 10 }, narrow);
    _ = f.textStyled("hello world", .{ .px = 10, .wrap = true }, narrow);
    f.close();
    const out = f.end(.{});
    const mono: protocol.Mono = .{};
    const n = mono.quads(out.draw, &S.quads, .{ .first = &S.first, .count = &S.count });
    try testing.expectEqual(22, n);
    // The plain run's quads share one row of y; the wrapping run's span several.
    var rows_plain: u32 = 0;
    var rows_wrap: u32 = 0;
    for (S.quads[S.first[0]..][0..S.count[0]], 0..) |q, j| rows_plain += @intFromBool(j > 0 and q.rect[1] != S.quads[S.first[0]].rect[1]);
    for (S.quads[S.first[1]..][0..S.count[1]], 0..) |q, j| rows_wrap += @intFromBool(j > 0 and q.rect[1] != S.quads[S.first[1]].rect[1]);
    try testing.expectEqual(0, rows_plain);
    try testing.expect(rows_wrap > 0);
    // And the lines drawn are the lines the run measured (`tx.c.h` is `lines * px * line`).
    const tx = f.texts();
    const lines_wrap = tx.c.h[1] / (10 * mono.line);
    var seen: [8]f32 = undefined;
    var distinct: usize = 0;
    for (S.quads[S.first[1]..][0..S.count[1]]) |q| {
        const known = for (seen[0..distinct]) |y| {
            if (y == q.rect[1]) break true;
        } else false;
        if (!known) {
            seen[distinct] = q.rect[1];
            distinct += 1;
        }
    }
    try testing.expectEqual(@as(usize, @intFromFloat(@round(lines_wrap))), distinct);
}

// ---- coverage: the public Frame API, a kept framebuffer against whole redraws ---------------

test "audit: a node removed in the last row, and one added in a new last row" {
    const r = try Audit.run(struct {
        fn build(f: *Audit.Frame, i: usize) void {
            _ = f.open(Id.from("bg"), Audit.bg);
            _ = f.leaf(Id.from("a"), .{ .size = .{ .px(40), .px(10) }, .fill = .rgb(200, 0, 0) });
            _ = f.leaf(Id.from("b"), .{ .size = .{ .px(40), .px(10) }, .fill = .rgb(0, 200, 0) });
            // Frame 0 and 2 have a third row, frame 1 loses it, frame 3 has a fourth.
            if (i != 1) _ = f.leaf(Id.from("c"), .{ .size = .{ .px(40), .px(10) }, .fill = .rgb(0, 0, 200) });
            if (i == 3) _ = f.leaf(Id.from("d"), .{ .size = .{ .px(30), .px(10) }, .fill = .rgb(200, 200, 0) });
            f.close();
        }
    }.build, 5);
    try testing.expectEqual(@as(?usize, null), r.stale);
}

test "audit: rows that come and go before others damage what they covered, not what follows" {
    const S = struct {
        // Rows of a list, then a big panel after it in the tree; the list changes every fourth
        // frame, and between two changes a catcher of clicks over it all comes and goes.
        const rows = [_]usize{ 3, 5, 4, 4, 1, 6, 0, 2 };
        fn build(f: *Audit.Frame, i: usize) void {
            _ = f.open(Id.from("bg"), Audit.bg);
            _ = f.open(Id.from("list"), .{ .float = true, .size = .{ .px(30), .px(96) } });
            for (0..rows[(i / 4) % rows.len]) |k| {
                const shade: u8 = @intCast(40 * k + 10 * ((i / 4) % 3));
                _ = f.leaf(Id.from("row").with(@intCast(k)), .{ .size = .{ .px(30), .px(10) }, .fill = .rgb(shade, 90, 0) });
            }
            f.close();
            _ = f.leaf(Id.from("panel"), .{ .float = true, .offset = .{ 40, 10 }, .size = .{ .px(100), .px(80) }, .fill = .rgb(0, 0, 90) });
            _ = f.leaf(Id.from("dot"), .{ .float = true, .offset = .{ 60, 20 }, .size = .{ .px(8), .px(8) }, .fill = .white });
            if (i % 4 == 1) _ = f.leaf(Id.from("catcher"), .{ .float = true, .size = .{ .px(Audit.fb_w), .px(Audit.fb_h) } });
            f.close();
        }
    };
    for (2..8 * S.rows.len) |frames| {
        const res = try Audit.run(S.build, frames);
        try testing.expectEqual(null, res.stale);
        // The list's column, and never the panel beside it.
        const box = res.damage.bounds();
        try testing.expect(box[2] <= 30);
        if (frames % 4 != 1) try testing.expectEqual(0, res.rects); // the catcher, or nothing
    }
}

test "audit: a rounded quad whose radius changes" {
    const r = try Audit.run(struct {
        fn build(f: *Audit.Frame, i: usize) void {
            _ = f.open(Id.from("bg"), Audit.bg);
            const radius = [_]f32{ 0, 8, 3, 10, 0 };
            _ = f.leaf(Id.from("box"), .{ .size = .{ .px(50), .px(30) }, .fill = .rgb(200, 0, 0), .border = 2, .border_color = .rgb(255, 255, 0), .radius = radius[i % radius.len] });
            f.close();
        }
    }.build, 6);
    try testing.expectEqual(@as(?usize, null), r.stale);
}

test "audit: a transform changing under a clip" {
    const r = try Audit.run(struct {
        const xforms = [_][6]f32{
            .{ 1, 0, 0, 1, 0, 0 },
            .{ 0.94, 0.34, -0.34, 0.94, 0, 0 },
            .{ 1.4, 0, 0, 0.7, 3, -2 },
            .{ 1, 0, 0, 1, 0, 0 },
            .{ 0.5, -0.8, 0.8, 0.5, 4, 2 },
        };
        fn build(f: *Audit.Frame, i: usize) void {
            _ = f.open(Id.from("bg"), Audit.bg);
            _ = f.open(Id.from("card"), .{ .float = true, .offset = .{ 30, 20 }, .size = .{ .px(70), .px(40) }, .clip = true, .fill = .rgb(30, 30, 60) });
            _ = f.leaf(Id.from("spin"), .{ .size = .{ .px(50), .px(30) }, .fill = .rgb(200, 100, 0), .transform = xforms[i % xforms.len] });
            f.close();
            f.close();
        }
    }.build, 6);
    try testing.expectEqual(@as(?usize, null), r.stale);
}

test "audit: a canvas node whose camera changes" {
    const canvas = @import("canvas.zig");
    const CanvasDraw = @import("draw_list.zig").CanvasDraw;
    const S = struct {
        var rows: [2][2 * Audit.limits.customs]CanvasDraw = undefined;
        var inst: [canvas.Instances.requiredBytes(4, 0, 1, .{})]u8 align(mem.column_align) = undefined;
        var shapes: canvas.Instances = undefined;
        const cams = [_]canvas.Camera{
            .{},
            .{ .origin = .{ 10, 5 } },
            .{ .origin = .{ 10, 5 }, .scale = 2 },
            .{ .scale = 0.5, .offset = .{ 20, 10 } },
            .{},
        };
        fn setup(ctx: *Audit.context.Context, side: usize) void {
            ctx.enableCanvas(&rows[side]);
        }
        fn build(f: *Audit.Frame, i: usize) void {
            _ = f.open(Id.from("bg"), Audit.bg);
            const o: @import("../runtime/frame.zig").CanvasOptions = .{ .camera = cams[i % cams.len], .ranges = &.{shapes.since(0)} };
            // Drawn at last frame's camera, then, once the node has answered its input, at this one's.
            var before = o;
            before.camera = cams[(i + cams.len - 1) % cams.len];
            const n = f.canvas(.from("sheet"), .{ .size = .{ .px(100), .px(60) }, .fill = .rgb(20, 20, 40) }, &shapes, if (late) before else o);
            if (late) f.setCanvas(n, &shapes, o);
            f.close();
        }
        var late = false;
    };
    var carver: mem.Carver = .{ .buf = &S.inst };
    S.shapes = .init(&carver, 4, 0, 1, .{});
    _ = S.shapes.rect(.{ 5, 5 }, .{ 40, 25 }, .{ .color = .rgb(255, 200, 0), .fill = true, .stroke = false });
    _ = S.shapes.segment(.{ 0, 0 }, .{ 60, 40 }, .{ .color = .rgb(0, 255, 255), .width = 3 });
    const Run = struct {
        pub const setup = S.setup;
        pub const build = S.build;
        fn end(f: *Audit.Frame, _: usize) Audit.context.Output {
            return f.end(.{});
        }
    };
    var damaged: [2]Region = undefined;
    for (&damaged, [_]bool{ false, true }) |*d, late| {
        S.late = late;
        const r = try Audit.runWith(Run, 10);
        try testing.expectEqual(@as(?usize, null), r.stale);
        d.* = r.damage;
    }
    // The camera a frame ends with is the one it draws, and damages, whichever way it was given.
    try testing.expectEqual(damaged[0], damaged[1]);
    try testing.expectEqual(1, damaged[1].count());
}

test "audit: trackDamageWhole and trackDamage report the same region for the same frames" {
    const S = struct {
        var a: [Audit.context.Context.requiredBytes(Audit.limits)]u8 align(mem.column_align) = undefined;
        var b: [Audit.context.Context.requiredBytes(Audit.limits)]u8 align(mem.column_align) = undefined;
    };
    var culled = try Audit.context.Context.init(&S.a, Audit.limits);
    var whole = try Audit.context.Context.init(&S.b, Audit.limits);
    culled.trackDamage();
    whole.trackDamageWhole();
    const in: Audit.Input = .{ .viewport = .{ Audit.fb_w, Audit.fb_h } };
    for (0..6) |i| {
        var got: [2]Region = undefined;
        inline for (.{ &culled, &whole }, 0..) |ctx, side| {
            var f = ctx.begin(&in);
            Audit.moved(&f, i);
            got[side] = f.end(.{}).draw.damage;
        }
        for (0..max_rects) |k| {
            try testing.expectEqual(got[1].rect(@intCast(k)), got[0].rect(@intCast(k)));
        }
        if (i > 0) try testing.expect(culled.draw.quad_len <= whole.draw.quad_len);
    }
}

test "audit: mergeAcrossText then encode, before any cull, covers every quad once" {
    const order = @import("order.zig");
    const S = struct {
        var buf: [Audit.context.Context.requiredBytes(Audit.limits)]u8 align(mem.column_align) = undefined;
    };
    var ctx = try Audit.context.Context.init(&S.buf, Audit.limits);
    const in: Audit.Input = .{ .viewport = .{ Audit.fb_w, Audit.fb_h } };
    var f = ctx.begin(&in);
    _ = f.open(Id.from("bg"), Audit.bg);
    for (0..3) |k| {
        _ = f.leaf(.none, .{ .size = .{ .px(40), .px(10) }, .fill = .rgb(@intCast(60 * k), 100, 0) });
        _ = f.text("hi", .{});
    }
    f.close();
    _ = f.end(.{});
    const d = &ctx.draw;
    order.mergeAcrossText(d);
    var seen_quad: [64]u8 = @splat(0);
    var texts: u32 = 0;
    for (0..d.cmd_len) |k| switch (d.command(@intCast(k))) {
        .quads => |b| for (b.first..b.first + b.count) |q| {
            seen_quad[q] += 1;
        },
        .text => texts += 1,
        else => {},
    };
    for (seen_quad[0..d.quad_len]) |c| try testing.expectEqual(1, c);
    try testing.expectEqual(d.run_len, texts);
}

test "audit: a paragraph style that moves the glyphs of a styled leaf is a paint input" {
    // The harness draws glyphs with plain `Mono`, which ignores paragraph styles, so this checks
    // the damage the frames report instead of pixels.
    const protocol = @import("../text/protocol.zig");
    const S = struct {
        var buf: [Audit.context.Context.requiredBytes(Audit.limits)]u8 align(mem.column_align) = undefined;
        var rows: [Spanned.requiredBytes(4)]u8 align(mem.column_align) = undefined;
        const spans = [_]protocol.Span{.{ .start = 6, .style = .{ .px = 10, .color = .rgb(255, 0, 0) } }};
    };
    var ctx = try Audit.context.Context.init(&S.buf, Audit.limits);
    ctx.trackDamageWhole();
    var carver: mem.Carver = .{ .buf = &S.rows };
    var spanned: Spanned = .init(&carver, 4);
    ctx.enableSpans(&spanned);
    const in: Audit.Input = .{ .viewport = .{ Audit.fb_w, Audit.fb_h } };
    // Same text, same box; only the paragraph's spacing or alignment changes.
    const paragraphs = [_]@import("../text/layout/stack.zig").Paragraph{
        .{},
        .{ .letter_spacing = 3 },
        .{ .letter_spacing = 3 },
        .{ .letter_spacing = 3, .alignment = .center },
        .{ .letter_spacing = 3, .alignment = .center, .word_spacing = 4 },
    };
    const want = [_]bool{ true, true, false, true, true };
    for (paragraphs, want) |p, changed| {
        var f = ctx.begin(&in);
        _ = f.open(Id.from("bg"), Audit.bg);
        _ = f.textSpans("hello world", .{ .px = 10 }, &S.spans, .{ .size = .{ .px(120), .px(30) } });
        f.close();
        const st = spanned.styled(p);
        const mono: protocol.MonoParagraphs = .{ .rows = st.rows, .styles = st.styles, .table = st.table, .spans = st.spans };
        const rects = f.end(.{ .text = mono }).draw.damage.count();
        try testing.expectEqual(changed, rects > 0);
    }
}
