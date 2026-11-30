//! The examples of the docs site's pages (docs/*.md), compiled and run by `zig build docs`. Every ```zig
//! block a page shows is a verbatim piece of a file here (ci/snippets.py checks that).
//! The sizes here are exact and checked; the timings in the guide are measurements.

const std = @import("std");
const testing = std.testing;
const lcgf = @import("lcgf");
const Context = lcgf.context.Context;
const s = lcgf.spec;

test "memory: bytes per node of capacity" {
    // -- bytes
    const small = Context.requiredBytes(.{ .nodes = 4096 });
    const large = Context.requiredBytes(.{ .nodes = 8192 });
    try testing.expectEqual(1005 * 4096, large - small); // 1005 bytes per node
    // -- end
}

const Mixer = struct { title: []const u8 = "Mixer", volume: f32 = 0.5, muted: bool = false, pan: f32 = 0 };
const th: lcgf.widgets_base.Theme = .default;
const mixer = s.col(.{ .pad = @splat(8), .gap = 4 }, .{
    s.label(.title),
    s.row(.{ .gap = 8 }, .{ lcgf.widgets_checkbox.ct.checkbox(th, .mute, .muted, "Mute"), lcgf.widgets_slider.ct.slider(th, .volume, .volume, .{}) }),
    s.row(.{ .gap = 8 }, .{ s.label(.title), lcgf.widgets_slider.ct.slider(th, .pan, .pan, .{}) }),
});

test "memory: the comptime front end keeps state and two masks" {
    // -- comptime
    const S = lcgf.signals.Signals(Mixer, mixer);
    try testing.expectEqual(32, @sizeOf(Mixer));
    try testing.expectEqual(u13, S.Mask); // 13 nodes, one bit each
    try testing.expectEqual(40, @sizeOf(S.Runtime)); // the state, two masks, padding
    // -- end
}

test "sizing: a limit hit is reported, never written past" {
    const S = struct {
        // -- tiny
        const tiny: lcgf.context.Limits = .{ .nodes = 4, .texts = 1, .customs = 1 };
        var buf: [Context.requiredBytes(tiny)]u8 align(lcgf.mem.column_align) = undefined;
        // -- end
    };
    var ctx = try Context.init(&S.buf, S.tiny);
    const in: lcgf.input.Input = .{ .viewport = .{ 100, 100 } };
    // -- overflow
    var f = ctx.begin(&in);
    for (0..10) |i| _ = f.leaf(lcgf.types.Id.from("cell").with(@intCast(i)), .{ .size = .{ .px(8), .px(8) } });
    const out = f.end(.{});
    // Ten leaves, room for four: the frame is short and says why.
    try testing.expect(out.status.nodes);
    try testing.expect(!out.status.ok());
    // -- end
}
