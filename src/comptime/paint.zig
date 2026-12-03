//! Paint for a comptime UI: the draw list `paint.emit` (src/draw/paint.zig) gives for the same
//! UI pushed into a runtime tree, built from read-only tables. Tier 1. Ported from
//! prototype/ui.zig (`paint.emit`, `Quad`); only where the inputs live is new.
//!
//! Every field of a node's `Quad` but `rect` and `clip` comes from its look, its paint extras
//! and the opacity and clip radii it inherits, and in a comptime UI all of those are constant.
//! So the compiler builds one **template** per node that can paint (a colour with alpha, not
//! fully transparent), in paint order, and a frame only copies the template and writes the two
//! rectangles from the layout outputs in `Dynamic`. Rows that paint nothing cost nothing.
//!
//! `emitText` interleaves measured labels with the quads in draw order. Custom draws use the runtime
//! front end (a custom widget makes every column dynamic). Transforms use the current laid-out
//! rectangles and immutable extras; untransformed specs retain their constant templates.

const std = @import("std");
const tree = @import("../core/tree.zig");
const columns = @import("columns.zig");
const geometry = @import("../draw/geometry.zig");
const draw_list = @import("../draw/draw_list.zig");
const encode = @import("../draw/paint.zig").encode;
const Spec = @import("spec.zig").Spec;
const tables = @import("tables.zig");
const Options = @import("validate.zig").Options;
const Quad = draw_list.Quad;
const Span = @import("../core/strings.zig").Span;
const none = @import("../core/types.zig").none;
const DrawList = draw_list.DrawList;

const V4 = @Vector(4, f32); // tidy: allow(fixed-vector-width) a rect's four edges, not lanes
const sign: V4 = .{ 1, 1, -1, -1 };
const identity: [6]f32 = .{ 1, 0, 0, 1, 0, 0 };

/// Paint of `spec` laid out by `ct_layout.Layout(spec, options)` (see the file comment).
pub fn Paint(comptime spec: Spec, comptime options: Options) type {
    const C = columns.Columns(spec, options);
    const n = C.node_count;
    const D = @import("dynamic.zig").Regions(spec);
    const labels = @import("layout.zig").labelRows(spec);
    const p = C.pushed;
    // Presence is descriptor-indexed even when alternatives share retained geometry.
    // Only rows a region can hide need this guard; ordinary offscreen controls may
    // deliberately extend an input target back inside their ancestor's clip.
    const can_be_absent: [n]bool = blk: {
        @setEvalBranchQuota(10_000 + 100 * n);
        var rows: [n]bool = @splat(false);
        for (D.regions) |region| {
            const first = if (region.kind == .when) region.row else region.row + 1;
            for (first..region.end) |i| rows[i] = true;
        }
        break :blk rows;
    };
    for ([_][]const u8{ "look", "extra", "scope", "clips" }) |name|
        if (C.classOf(name) != .constant) @compileError("column '" ++ name ++ "' is dynamic (a custom widget builds its rows at run time): paint it with the runtime tree");

    const transformed = blk: {
        for (p.x.row[1..p.xlen]) |x| if (!std.mem.eql(f32, &x.transform, &identity)) break :blk true;
        break :blk false;
    };
    // `draw.inherit`'s opacity and clip sweeps over the extras rows, while compiling.
    const Inherited = struct { alpha: [n + 1]f32, clip_radii: [n + 1][4]f32 };
    const inh: Inherited = blk: {
        @setEvalBranchQuota(10_000 + 200 * n);
        var out: Inherited = undefined;
        tables.inherit(&p, &out.alpha, &out.clip_radii);
        break :blk out;
    };

    // The rows that paint a quad, in row order: `paint.emit`'s condition without `visible`.
    const in_row_order: []const u32 = blk: {
        @setEvalBranchQuota(10_000 + 200 * n);
        var rows: [n]u32 = undefined;
        const len = tables.paintRows(&p, n, &inh.alpha, &rows);
        const final = rows[0..len].*;
        break :blk &final;
    };
    const m = in_row_order.len;
    const painted: [m]u32 = sortByKey(C, spec, options, in_row_order[0..m].*);
    const nb = blk: {
        @setEvalBranchQuota(10_000 + 200 * n);
        break :blk tables.batchCount(&p, &painted);
    };

    return struct {
        pub const Cols = C;
        /// Nodes that can paint a quad: the most quads a frame emits.
        pub const quad_count = m;

        /// Row k: the node of template k, in paint order.
        pub const node: [m]u32 = painted;
        /// Every descriptor in paint order. Sorted quads occupy the original quad
        /// positions; other rows and the labels they paint keep their original positions.
        pub const order: [n]u32 = blk: {
            @setEvalBranchQuota(10_000 + 20 * n * m);
            var out: [n]u32 = undefined;
            tables.paintOrder(n, in_row_order, &painted, &out);
            break :blk out;
        };

        pub const label_count = labels.len;
        const Label = tables.Label;
        // A subtree containing a label cannot fold. Its text is a boundary in the
        // sorted quad stream, including the label's own background before its run.
        const label_plans: [label_count]Label = blk: {
            @setEvalBranchQuota(10_000 + 100 * n);
            var out: [label_count]Label = undefined;
            tables.labelPlans(&p, &order, &painted, labels, &inh.alpha, &out);
            break :blk out;
        };
        /// Row k: the node whose `child_clip` clips template k, its parent.
        pub const clip_node: [m]u32 = blk: {
            var out: [m]u32 = undefined;
            for (&out, node) |*o, i| o.* = p.c.parent[sourceOf(i)];
            break :blk out;
        };
        /// Row k: the quad template k paints, `rect` and `clip` zero. Read-only data.
        pub const templates: [m]Quad = blk: {
            @setEvalBranchQuota(10_000 + 200 * n);
            var out: [m]Quad = undefined;
            tables.templates(&p, &node, &inh.alpha, &inh.clip_radii, &out);
            break :blk out;
        };
        /// Row k: template k's batch key, texture << 16 | material, as `DrawList.op.key`.
        pub const keys: [m]u32 = made_batches.keys;

        /// The commands when every template is visible, as `paint.encode` would build them:
        /// consecutive templates with equal keys form one batch. Read-only data.
        pub const Batches = struct { first: [nb]u32, count: [nb]u32, key: [nb]u32 };
        pub const batch_count = nb;
        pub const batches: Batches = made_batches.b;
        const made_batches = blk: {
            @setEvalBranchQuota(10_000 + 200 * n);
            var k: [m]u32 = undefined;
            var out: Batches = undefined;
            const got = tables.batches(&p, &node, &k, &out.first, &out.count, &out.key);
            std.debug.assert(got == nb);
            break :blk .{ .keys = k, .b = out };
        };

        const Self = @This();
        pub const Dirty = std.bit_set.Static(m);
        /// Payload fields independent of visibility, batch keys, layout and inherited styles.
        /// RGB preserves template alpha. Material data preserves the static feature selector.
        pub const Target = enum { fill_rgb, border_rgb, material_data, uv };

        pub fn Binding(comptime State: type) type {
            return struct { field: std.meta.FieldEnum(State), node: u32, target: Target };
        }

        /// Resolve state fields to template indices while compiling. A field setter visits
        /// just its own entries. For clipped layouts, advance through visibility once to
        /// translate sorted template indices into the compacted draw list.
        pub fn Patches(comptime State: type, comptime bindings: []const Binding(State)) type {
            const Field = std.meta.FieldEnum(State);
            const Entry = struct { template: u32, target: Target };
            for (bindings, 0..) |b, k| {
                if (std.mem.indexOfScalar(u32, &painted, b.node) == null)
                    @compileError("paint binding must target a painted node");
                const Value = switch (b.target) {
                    .fill_rgb, .border_rgb => types.Color,
                    .material_data => [3]f32,
                    .uv => [4]f32,
                };
                if (@FieldType(State, @tagName(b.field)) != Value)
                    @compileError("invalid paint binding type for field '" ++ @tagName(b.field) ++ "'");
                for (bindings[0..k]) |prev| if (prev.node == b.node and prev.target == b.target)
                    @compileError("multiple paint bindings write one quad field");
            }
            return struct {
                pub fn list(comptime field: Field) []const Entry {
                    comptime var entries: []const Entry = &.{};
                    inline for (painted, 0..) |i, k| inline for (bindings) |b| {
                        if (b.node == i and b.field == field)
                            entries = entries ++ [_]Entry{.{ .template = k, .target = b.target }};
                    };
                    return entries;
                }

                pub fn apply(comptime field: Field, state: *const State, ram: *const C.Dynamic, d: *DrawList, dirty: *Dirty) void {
                    const value = @field(state, @tagName(field));
                    var rows: VisibleRows = .{};
                    inline for (comptime list(field)) |entry| {
                        if (rows.of(Self, ram, d, entry.template)) |i| {
                            const q = &d.quads[i];
                            switch (entry.target) {
                                .fill_rgb => q.fill = (q.fill & 0xff000000) | (value.bitsOf() & 0xffffff),
                                .border_rgb => q.border_color = (q.border_color & 0xff000000) | (value.bitsOf() & 0xffffff),
                                .material_data => q.params[1..4].* = value,
                                .uv => q.uv = value,
                            }
                            dirty.set(i);
                        }
                    }
                }

                /// Rebuild after layout/visibility changes or before the first upload.
                pub fn rebuild(state: *const State, ram: *const C.Dynamic, d: *DrawList, dirty: *Dirty) void {
                    emit(ram, d);
                    applyAll(state, ram, d, dirty);
                }

                /// Rebuild a measured frame and then apply its state-bound quad fields.
                pub fn rebuildText(state: *const State, ram: *const C.Dynamic, spans: *const [label_count]Span, strings: []const u8, d: *DrawList, dirty: *Dirty) void {
                    emitText(ram, spans, strings, d);
                    applyAll(state, ram, d, dirty);
                }

                pub fn rebuildLiveText(state: *const State, ram: *const C.Dynamic, sel: D.Selection, spans: *const [label_count]Span, strings: []const u8, d: *DrawList, dirty: *Dirty) void {
                    emitLiveText(ram, sel, spans, strings, d);
                    applyAll(state, ram, d, dirty);
                }

                fn applyAll(state: *const State, ram: *const C.Dynamic, d: *DrawList, dirty: *Dirty) void {
                    inline for (@typeInfo(State).@"struct".field_names) |name|
                        apply(@field(Field, name), state, ram, d, dirty);
                    dirty.* = .full;
                }
            };
        }

        /// One frame's draw list from the layout outputs in `ram`: every template whose node is
        /// visible, with its rect and its parent's clip; then the commands: `batches` when every
        /// template is visible, else `paint.encode` over the ops (a hidden quad shifts the
        /// batches after it and may join its neighbours). `d` comes from
        /// `DrawList.init(carver, quad_count, 0, 0)` or larger.
        pub fn emit(ram: *const C.Dynamic, d: *DrawList) void {
            emitOver(@This(), ram, d);
            d.strings = "";
        }

        // ---- the table source `emitOver` and `emitLiveTextOver` read ----
        const batch_first = batches.first;
        const batch_counts = batches.count;
        const batch_key = batches.key;

        inline fn rectOf(ram: *const C.Dynamic, descriptor: u32) V4 {
            const slot = C.slot(descriptor);
            return .{ f32Of(ram.rect[0][slot]), f32Of(ram.rect[1][slot]), f32Of(ram.rect[2][slot]), f32Of(ram.rect[3][slot]) };
        }

        fn sourceOf(i: u32) u32 {
            const source = p.x.row[p.c.extra[i]].paint_reference;
            std.debug.assert(source == none or source < i);
            return if (source == none) i else source;
        }

        inline fn outsetOf(i: u32) [4]f32 {
            return p.x.row[p.c.extra[i]].paint_outset;
        }
        inline fn paramsOf(i: u32) [4]f32 {
            return p.c.look[i].params;
        }
        inline fn parentOf(i: u32) u32 {
            return p.c.parent[i];
        }
        /// Dynamic absent rows have zero size; expanded shadows must not revive them.
        inline fn presentOf(ram: *const C.Dynamic, i: u32) u32 {
            return if (comptime D.count != 0) ram.visible[i] else 1;
        }
        inline fn visibleOf(ram: *const C.Dynamic, i: u32) u32 {
            return ram.visible[i];
        }
        inline fn paintsOf(i: u32) u32 {
            return @intFromBool(p.x.row[p.c.scope[i]].active_participation.paint);
        }
        inline fn alphaOf(i: u32) f32 {
            return inh.alpha[p.c.scope[i]];
        }
        inline fn clipRadiiOf(i: u32) [4]f32 {
            return inh.clip_radii[p.c.scope[i]];
        }
        inline fn liveOf(mask: *const D.Mask, i: u32) u32 {
            return @intFromBool(mask[i] != 0);
        }

        pub fn worldOf(ram: *const C.Dynamic, node_id: u32) [6]f32 {
            if (comptime !transformed) return identity;
            var result = identity;
            var i = node_id;
            // Bound: each step goes to the parent, an earlier row, until row 0.
            while (true) {
                const x = p.x.row[p.c.extra[i]];
                result = geometry.compose(geometry.about(x.transform, rectOf(ram, i), x.transform_origin), result);
                if (i == 0) break;
                i = p.c.parent[i];
            }
            return result;
        }

        /// Exact pointer query over the same world matrices and all rounded ancestor clips.
        /// This is also usable by Events.atPaint without creating a runtime tree.
        pub fn hit(ram: *const C.Dynamic, i: u32, screen: [2]f32) bool {
            if (i >= n or ram.visible[i] == 0) return false;
            return hitTarget(ram, i, screen, .{});
        }

        /// Caller-owned policy, with the same local shape and ancestor clips as runtime hits.
        pub fn hitTarget(ram: *const C.Dynamic, i: u32, screen: [2]f32, policy: @import("../interact/targets.zig").Policy) bool {
            if (i >= n or !p.x.row[p.c.scope[i]].active_participation.hit) return false;
            // Check region descriptors before worldOf/rectOf can read stale geometry
            // or another choice alternative's live slot, whether slots overlap or not.
            if (can_be_absent[i] and ram.visible[i] == 0) return false;
            const own_inverse = geometry.inverse(worldOf(ram, i)) orelse return false;
            const own = p.x.row[p.c.extra[i]];
            const own_radii = tree.radiiOf(own.radii, p.c.look[i].radius);
            if (!@import("../interact/targets.zig").contains(rectOf(ram, i), own_radii, geometry.point(own_inverse, screen), policy)) return false;
            var a = i;
            while (a != 0) {
                a = p.c.parent[a];
                if (p.c.clips[a] == 0) continue;
                const x = p.x.row[p.c.extra[a]];
                const inverse = geometry.inverse(worldOf(ram, a)) orelse return false;
                const rect = geometry.expand(rectOf(ram, a), @splat(-x.border));
                const radii: [4]f32 = @max(@as(V4, x.radii) - @as(V4, @splat(x.border)), @as(V4, @splat(0)));
                if (!geometry.roundedContains(rect, radii, geometry.point(inverse, screen))) return false;
            }
            return true;
        }

        inline fn quadVisible(ram: *const C.Dynamic, i: u32) u32 {
            return quadVisibleOver(@This(), ram, i);
        }

        /// Paint a measured layout from its original spans, indexed in `strings`.
        /// The caller provides storage for `quad_count` quads and `label_count` runs.
        pub fn emitText(ram: *const C.Dynamic, spans: *const [label_count]Span, strings: []const u8, d: *DrawList) void {
            if (D.count != 0) @compileError("paint a dynamic measured layout with emitLiveText");
            emitLiveText(ram, .{}, spans, strings, d);
        }

        /// As in runtime paint, clipped live labels retain runs and only visible labels
        /// emit commands. The selection is the one used by Layout.run's `.live`.
        pub fn emitLiveText(ram: *const C.Dynamic, sel: D.Selection, spans: *const [label_count]Span, strings: []const u8, d: *DrawList) void {
            const mask = if (label_count == 0) {} else D.mask(sel);
            emitLiveTextOver(@This(), ram, &mask, spans, strings, d);
        }

        /// The clip `paint.emit` gives node `i`'s children, as x0, y0, x1, y1. With no clipping
        /// node `child_clip` is not kept: every row is "no clip".
        inline fn clipOf(ram: *const C.Dynamic, i: u32) [4]f32 {
            if (comptime !@hasField(C.Dynamic, "child_clip")) return @as(V4, @splat(-std.math.inf(f32))) * sign;
            return @as(V4, ram.child_clip[C.slot(i)]) * sign;
        }
    };
}

// ---- the frame over a table source ----------------------------------------------------------------
//
// Where a frame's draw list comes from: a comptime UI's `Paint` (every table a constant, so it
// folds into the frame) or tables read at run time (the same frame). `t` has the paint
// tables (`node`, `templates`, `keys`, `clip_node`, `label_plans`, the batches) and answers
// for row `i`: its paint source, outset, look parameters, parent, presence, participation,
// opacity and clip radii; `g` is the frame's geometry, which `t.rectOf`, `t.clipOf`,
// `t.worldOf` and `t.visibleOf` read.

/// How far a frame's emit has got: the next quad and op.
pub const Cursor = struct { quad: u32 = 0, op: u32 = 0 };

/// Whether row `i` of `t` paints its quad this frame (`paint.emit`'s condition).
pub inline fn quadVisibleOver(t: anytype, g: anytype, i: u32) u32 {
    const source = t.sourceOf(i);
    const rect = geometry.expand(t.rectOf(g, source), t.outsetOf(i));
    const bounds = geometry.paintBounds(rect, t.paramsOf(i), t.worldOf(g, source), t.clipOf(g, t.parentOf(source)));
    return t.presentOf(g, i) & t.paintsOf(i) & @intFromBool(geometry.hasArea(bounds));
}

/// Templates [first, end) with their rects and clips, a quad and op each when visible.
/// Advances `cursor` past what it kept. Asserts that `first` is at most `end`.
pub inline fn emitQuadsOver(t: anytype, g: anytype, d: *DrawList, first: usize, end: usize, cursor: *Cursor) void {
    // A UI that paints no quad (only text) has no templates to index.
    if (t.quad_count == 0) return;
    std.debug.assert(first <= end);
    for (first..end) |k| {
        const i = t.node[k];
        var quad = t.templates[k];
        const source = t.sourceOf(i);
        quad.rect = geometry.expand(t.rectOf(g, source), t.outsetOf(i));
        quad.xform = t.worldOf(g, source);
        quad.clip = t.clipOf(g, t.clip_node[k]);
        d.quads[cursor.quad] = quad;
        d.op.kind[cursor.op] = @backingInt(DrawList.Kind.quads);
        d.op.key[cursor.op] = t.keys[k];
        d.op.ref[cursor.op] = cursor.quad;
        const visible = quadVisibleOver(t, g, i);
        // tidy: allow(member-accumulator) the inlined caller's local; a copy measured no change
        cursor.quad += visible;
        // tidy: allow(member-accumulator) as `cursor.quad`
        cursor.op += visible;
    }
}

/// The quads alone, then the commands: the batches when every template is visible, else
/// `paint.encode` over the ops (a hidden quad shifts the batches after it and may join its
/// neighbours).
pub inline fn emitOver(t: anytype, g: anytype, d: *DrawList) void {
    var cursor: Cursor = .{};
    emitQuadsOver(t, g, d, 0, t.quad_count, &cursor);
    d.quad_len = cursor.quad;
    d.op_len = cursor.op;
    d.run_len = 0;
    d.custom_len = 0;
    // Once per frame, not per row.
    if (cursor.quad == t.quad_count) {
        const nb = t.batch_count;
        @memset(d.cmd.kind[0..nb], @backingInt(DrawList.Kind.quads));
        @memcpy(d.cmd.first[0..nb], t.batch_first[0..nb]);
        @memcpy(d.cmd.count[0..nb], t.batch_counts[0..nb]);
        @memcpy(d.cmd.key[0..nb], t.batch_key[0..nb]);
        d.cmd_len = nb;
    } else encode(d);
}

/// The quads with the labels' runs between them, in draw order. `mask` is the frame's live
/// mask (`t.liveOf`): a dead label keeps no run.
pub inline fn emitLiveTextOver(t: anytype, g: anytype, mask: anytype, spans: anytype, strings: []const u8, d: *DrawList) void {
    if (t.label_count == 0) {
        emitOver(t, g, d);
        d.strings = strings;
        return;
    }
    const style: types.TextStyle = .{};
    var cursor: Cursor = .{};
    var first: u32 = 0;
    var r: u32 = 0;
    for (t.label_plans[0..t.label_count], spans[0..t.label_count]) |label, span| {
        emitQuadsOver(t, g, d, first, label.quad_end, &cursor);
        first = label.quad_end;
        d.runs[r] = .{
            .rect = t.rectOf(g, label.node) + @as(V4, label.padding),
            .clip = t.clipOf(g, label.parent),
            .start = span.start,
            .bytes = span.bytes,
            .px = style.px,
            .color = label.color,
            .font = @backingInt(style.font),
            .wrap = @intFromBool(style.wrap),
            .opacity = t.alphaOf(label.node),
            .xform = t.worldOf(g, label.node),
            .clip_radii = t.clipRadiiOf(label.parent),
        };
        d.op.kind[cursor.op] = @backingInt(DrawList.Kind.text);
        d.op.key[cursor.op] = 0;
        d.op.ref[cursor.op] = r;
        cursor.op += t.visibleOf(g, label.node) & t.paintsOf(label.node);
        r += t.liveOf(mask, label.node);
    }
    emitQuadsOver(t, g, d, first, t.quad_count, &cursor);
    d.quad_len = cursor.quad;
    d.op_len = cursor.op;
    d.run_len = r;
    d.custom_len = 0;
    d.strings = strings;
    encode(d);
}

/// Template `k`'s quad in a draw list that may skip hidden templates, for patches made in
/// template order: `k` itself when every template is drawn, else the visible ones before it
/// counted (from where the last call stopped). Null when `k` is not drawn.
pub const VisibleRows = struct {
    cursor: usize = 0,
    visible: usize = 0,

    pub inline fn of(r: *VisibleRows, t: anytype, g: anytype, d: *const DrawList, k: usize) ?usize {
        if (d.quad_len == t.quad_count) return k;
        for (t.node[r.cursor..k]) |i| r.visible += quadVisibleOver(t, g, i);
        r.cursor = k;
        return if (quadVisibleOver(t, g, t.node[k]) != 0) r.visible else null;
    }
};

/// `rows` (the nodes that paint, in row order) reordered so that equal batch keys follow each
/// other where that cannot change the picture. A comptime UI has one stacking layer (it has no
/// overlay), so the order within it is row order, and a quad may move before an earlier one
/// only when their rects provably never overlap: both lie in one subtree that `Layout` folds
/// (its positions relative to the subtree's root and its sizes are the same in every viewport)
/// and their rects, from the compiler's layout, are at least 1 px apart on some axis (a margin
/// for rounding and antialiased edges). Clips only shrink what a quad covers. Greedy: emit the
/// earliest quad that may go next with the key of the one just emitted, else the earliest
/// that may go next. Quads with the same key keep their order, so do any two that may overlap.
fn sortByKey(comptime C: type, comptime spec: Spec, comptime options: Options, comptime rows: anytype) @TypeOf(rows) {
    const m = rows.len;
    const n = C.node_count;
    const plan = @import("layout.zig").FoldPlan(C);
    @setEvalBranchQuota(100_000 + 1_000 * n + 50 * m * m * m);
    var group: [n]u32 = undefined;
    tables.foldGroups(&C.pushed, n, &plan.root, &group);
    const P = @import("layout.zig").Plain(spec, options);
    var scratch: P.Scratch = undefined;
    const all_off: P.Regions.Selection = @splat(.{});
    if (m >= 3) P.passes(&scratch, .{ 1000, 1000 }, .{ .live = all_off });
    var out: [m]u32 = undefined;
    var done: [m]bool = undefined;
    tables.sortByKey(&C.pushed, &rows, &group, .{ &scratch.pos[0], &scratch.pos[1] }, .{ &scratch.size[0], &scratch.size[1] }, &out, &done);
    return out;
}

inline fn f32Of(x: anytype) f32 {
    return if (@TypeOf(x) == f32) x else @floatFromInt(x);
}

// ---- tests -------------------------------------------------------------------------------------

const testing = std.testing;
const sp = @import("spec.zig");
const examples = @import("examples.zig");
const ct_layout = @import("layout.zig");
const layout = @import("../layout/layout.zig");
const paint = @import("../draw/paint.zig");
const mem = @import("../core/mem.zig");
const Texts = @import("../core/texts.zig").Texts;
const Customs = @import("../core/customs.zig").Customs;
const types = @import("../core/types.zig");
const Id = types.Id;
const Layers = @import("../layout/overlay.zig").Layers;

/// A clipping, rounded, bordered panel of tiles on two textures and two materials, one faded,
/// one unfilled, one floated: every template field and both visibility cases.
pub const tiles = blk: {
    const tex: types.Texture = @fromBackingInt(3);
    const mat: types.Material = @fromBackingInt(2);
    const red: types.Color = .rgb(200, 0, 0);
    break :blk sp.col(.{ .pad = @splat(4), .gap = 2, .fill = .rgb(20, 20, 30), .clip = true, .radius = 6, .border = 1, .border_color = .white }, .{
        sp.row(.{ .gap = 2 }, .{
            tile(.{ .fill = red }),
            tile(.{ .fill = red, .texture = tex, .uv = .{ 0, 0, 0.5, 0.5 } }),
            tile(.{ .fill = red }),
            tile(.{ .fill = red, .material = mat, .params = .{ 1, 2, 3, 4 } }),
        }),
        sp.row(.{ .gap = 2, .opacity = 0.5 }, .{
            tile(.{ .fill = red, .texture = tex, .radii = .{ 1, -1, 3, -1 }, .radius = 2 }),
            tile(.{}),
            tile(.{ .fill = .transparent, .border = 2, .border_color = red }),
            tile(.{ .fill = red, .opacity = 0 }),
        }),
        tile(.{ .fill = red, .float = true, .offset = .{ 40, 2 } }),
    });
};

fn tile(comptime st: types.Style) Spec {
    var x = st;
    x.size = .{ .px(16), .px(16) };
    return sp.col(x, .{});
}

const paint_examples = examples.all ++ [_]examples.Example{.{ .name = "tiles", .State = struct {}, .spec = tiles }};

// tidy: allow-fn(recursion) depth is the Spec's nesting, fixed in source
fn pushAll(t: anytype, comptime s: Spec, parent: u32) void {
    const id: Id = if (s.id) |name| .hash(name) else .none;
    const i = t.push(parent, id, &s.style);
    inline for (s.children) |c| pushAll(t, c, i);
    t.seal(i);
}

/// `a` equals `b`: quad bytes, text runs, custom draws and commands.
fn expectSameDraw(a: *const DrawList, b: *const DrawList) !void {
    try testing.expectEqual(a.quad_len, b.quad_len);
    try testing.expectEqualSlices(u8, a.quadBytes(), b.quadBytes());
    try testing.expectEqualSlices(draw_list.TextRun, a.runs[0..a.run_len], b.runs[0..b.run_len]);
    try testing.expectEqual(a.custom_len, b.custom_len);
    try testing.expectEqualSlices(u8, a.strings, b.strings);
    try testing.expectEqual(a.op_len, b.op_len);
    try testing.expectEqualSlices(u8, a.op.kind[0..a.op_len], b.op.kind[0..b.op_len]);
    try testing.expectEqualSlices(u32, a.op.key[0..a.op_len], b.op.key[0..b.op_len]);
    try testing.expectEqualSlices(u32, a.op.ref[0..a.op_len], b.op.ref[0..b.op_len]);
    try testing.expectEqual(a.cmd_len, b.cmd_len);
    for (0..a.cmd_len) |k| try testing.expectEqual(a.command(@intCast(k)), b.command(@intCast(k)));
}

/// Paints `e` with the runtime tree (`Tree.push`, `layout.run`, `paint.emitLayered` in
/// `Paint.order`: row order but for the quads `sortByKey` moved) and with `Layout` and
/// `Paint`, and requires the same draw list.
fn expectSamePaint(comptime e: examples.Example, viewport: [2]f32) !void {
    const L = ct_layout.Layout(e.spec, e.options);
    const P = Paint(e.spec, e.options);
    const C = P.Cols;
    var buf: [1 << 18]u8 align(64) = undefined;
    var carver: mem.Carver = .{ .buf = &buf };
    var t = tree.Tree.init(&carver, C.node_count);
    var tx = Texts.init(&carver, 1);
    var cu = Customs.init(&carver, 1);
    var want = DrawList.init(&carver, C.node_count, 1, 1);
    var got = DrawList.init(&carver, P.quad_count, 0, 0);
    pushAll(&t, e.spec, 0);
    layout.run(&t, &tx, viewport);
    // Independent painter-order oracle: every inversion must be disjoint in the actual
    // runtime layout. Equal commands in a shared order alone cannot establish this.
    for (P.node, 0..) |i, k| for (P.node[k + 1 ..]) |j| {
        if (i < j or t.c.visible[i] == 0 or t.c.visible[j] == 0) continue;
        const a = t.rect(i);
        const b = t.rect(j);
        try testing.expect(a.x1 <= b.x0 or b.x1 <= a.x0 or a.y1 <= b.y0 or b.y1 <= a.y0);
    };
    var order = P.order;
    const ly: Layers = .{ .c = .{ .own = &.{}, .layer = &.{}, .order = &order } };
    paint.emitLayered(&t, &tx, &cu, "", &ly, &want);

    var scratch: L.Scratch = undefined;
    var ram: C.Dynamic = undefined;
    L.run(&scratch, &ram, viewport, .{});
    P.emit(&ram, &got);
    try expectSameDraw(&want, &got);
}

test "Paint.templates: one read-only quad per node that can paint, every field but the rects" {
    const P = Paint(tiles, .{});
    // The panel and seven tiles: not the rows, the unfilled tile or the transparent one.
    try testing.expectEqual(8, P.quad_count);
    // In paint order: the second white tile of the first row is sorted before the textured one.
    try testing.expectEqualSlices(u32, &.{ 0, 2, 4, 3, 5, 7, 9, 11 }, &P.node);
    try testing.expectEqual([4]f32{ 0, 0, 0.5, 0.5 }, P.templates[3].uv);
    try testing.expectEqual(3 << 16, P.keys[3]);
    try testing.expectEqual(2, P.keys[4]);
    try testing.expectEqual([4]f32{ 1, 2, 3, 4 }, P.templates[4].params);
    // The faded row's tiles take its opacity; the corner radii fill in from `radius`.
    try testing.expectEqual(0.5, P.templates[5].opacity);
    try testing.expectEqual([4]f32{ 1, 2, 3, 2 }, P.templates[5].radii);
    // Children of the clipping panel get its radii less its border as clip radii.
    try testing.expectEqual([4]f32{ 5, 5, 5, 5 }, P.templates[1].clip_radii);
    // The root is its own parent, so it is clipped by its own clip, as `paint.emit` does.
    try testing.expectEqual([4]f32{ 5, 5, 5, 5 }, P.templates[0].clip_radii);
}

test "Paint.emit: equals paint.emit over the runtime tree, every example and viewport" {
    inline for (paint_examples) |e| if (comptime !std.mem.eql(u8, e.name, "custom")) {
        inline for (.{ [2]f32{ 800, 600 }, [2]f32{ 320, 240 }, [2]f32{ 96, 64 }, [2]f32{ 30, 20 }, [2]f32{ 1, 1 }, [2]f32{ 333.5, 21.25 } }) |vp| {
            const max = e.options.viewport orelse .{ std.math.inf(f32), std.math.inf(f32) };
            if (vp[0] <= max[0] and vp[1] <= max[1]) try expectSamePaint(e, vp);
        }
    };
}

test "Paint.emit: a node outside its parent's clip paints nothing" {
    const P = Paint(tiles, .{});
    const L = ct_layout.Layout(tiles, .{});
    var buf: [1 << 14]u8 align(64) = undefined;
    var carver: mem.Carver = .{ .buf = &buf };
    var d = DrawList.init(&carver, P.quad_count, 0, 0);
    var scratch: L.Scratch = undefined;
    var ram: P.Cols.Dynamic = undefined;
    L.run(&scratch, &ram, .{ 800, 600 }, .{});
    P.emit(&ram, &d);
    try testing.expectEqual(P.quad_count, d.quad_len);
    // In a 30 x 20 panel (clip 1..29 x 1..19) only the first two tiles of the first row show,
    // the second in part.
    L.run(&scratch, &ram, .{ 30, 20 }, .{});
    P.emit(&ram, &d);
    try testing.expectEqual(3, d.quad_len);
}

test "Paint.batches: the commands of a frame with every quad visible, computed while compiling" {
    const P = Paint(tiles, .{});
    // Keys in paint order: white x3, texture 3, material 2, texture 3, white x2.
    try testing.expectEqual(5, P.batch_count);
    try testing.expectEqualSlices(u32, &.{ 0, 3, 4, 5, 6 }, &P.batches.first);
    try testing.expectEqualSlices(u32, &.{ 3, 1, 1, 1, 2 }, &P.batches.count);
    const L = ct_layout.Layout(tiles, .{});
    var buf: [1 << 14]u8 align(64) = undefined;
    var carver: mem.Carver = .{ .buf = &buf };
    var d = DrawList.init(&carver, P.quad_count, 0, 0);
    var scratch: L.Scratch = undefined;
    var ram: P.Cols.Dynamic = undefined;
    L.run(&scratch, &ram, .{ 800, 600 }, .{});
    P.emit(&ram, &d);
    try testing.expectEqual(P.batch_count, d.cmd_len);
    // The same as encoding the op stream at run time.
    const table = d.command(1);
    encode(&d);
    try testing.expectEqual(P.batch_count, d.cmd_len);
    try testing.expectEqual(table, d.command(1));
}

test "sortByKey: quads join their key's batch only past quads they cannot overlap" {
    // In row order the tiles give 6 batches; sorted, the first row's two white tiles run on
    // into the panel's batch. The textured tile of the second row stays after the first row's
    // material tile: they lie in different folded subtrees, so nothing proves them apart.
    try testing.expectEqual(5, Paint(tiles, .{}).batch_count);
    // Overlapping tiles (floated onto each other) keep row order: white, texture, white.
    const tex: types.Texture = @fromBackingInt(3);
    const stacked = comptime sp.col(.{}, .{sp.row(.{}, .{
        tile(.{ .fill = .white }),
        tile(.{ .fill = .white, .texture = tex, .float = true, .offset = .{ 4, 4 } }),
        tile(.{ .fill = .white, .float = true, .offset = .{ 8, 8 } }),
    })});
    const P = Paint(stacked, .{});
    try testing.expectEqualSlices(u32, &.{ 2, 3, 4 }, &P.node);
    try testing.expectEqual(3, P.batch_count);
    try expectSamePaint(.{ .name = "stacked", .State = struct {}, .spec = stacked }, .{ 100, 100 });
}

test "Paint.Patches: per-field lists target visible compacted instances" {
    const P = Paint(tiles, .{});
    const L = ct_layout.Layout(tiles, .{});
    const State = struct { color: types.Color, sample: [4]f32, unrelated: bool };
    const Patch = P.Patches(State, &.{
        .{ .field = .color, .node = 3, .target = .fill_rgb },
        .{ .field = .color, .node = 4, .target = .fill_rgb },
        .{ .field = .sample, .node = 3, .target = .uv },
    });
    try testing.expectEqual(2, Patch.list(.color).len);
    try testing.expectEqual(0, Patch.list(.unrelated).len);
    var buf: [1 << 14]u8 align(64) = undefined;
    var carver: mem.Carver = .{ .buf = &buf };
    var d = DrawList.init(&carver, P.quad_count, 0, 0);
    var scratch: L.Scratch = undefined;
    var ram: P.Cols.Dynamic = undefined;
    var dirty: P.Dirty = .empty;
    var state: State = .{ .color = .rgba(10, 20, 30, 0), .sample = .{ 1, 2, 3, 4 }, .unrelated = false };
    L.run(&scratch, &ram, .{ 30, 20 }, .{});
    Patch.rebuild(&state, &ram, &d, &dirty);
    try testing.expectEqual(types.Color.rgb(10, 20, 30).bitsOf(), d.quads[2].fill);
    try testing.expectEqual(state.sample, d.quads[2].uv);
    dirty = .empty;
    state.color = .white;
    Patch.apply(.color, &state, &ram, &d, &dirty);
    try testing.expectEqual(1, dirty.count());
    try testing.expect(dirty.isSet(2));
    try testing.expectEqual(types.Color.white.bitsOf(), d.quads[2].fill);
}

test "sortByKey: shadow expansion preserves the original painter order" {
    const features = @import("../draw/features.zig");
    const spec = comptime sp.row(.{ .gap = 2 }, .{
        tile(.{ .fill = .white }),
        tile(.{ .fill = .white, .texture = @fromBackingInt(1), .params = features.shadow(5) }),
        tile(.{ .fill = .white }),
    });
    try testing.expectEqualSlices(u32, &.{ 1, 2, 3 }, &Paint(spec, .{}).node);
}

test "paint patches across clipped, resized and unchanged frames match the runtime tree" {
    const P = Paint(tiles, .{});
    const L = ct_layout.Layout(tiles, .{});
    const State = struct { color: types.Color, sample: [4]f32, material: [3]f32 };
    const Patch = P.Patches(State, &.{
        .{ .node = 2, .field = .color, .target = .fill_rgb },
        .{ .node = 3, .field = .color, .target = .fill_rgb },
        .{ .node = 9, .field = .color, .target = .border_rgb },
        .{ .node = 3, .field = .sample, .target = .uv },
        .{ .node = 5, .field = .material, .target = .material_data },
    });
    var buf: [1 << 16]u8 align(64) = undefined;
    var carver: mem.Carver = .{ .buf = &buf };
    var t = tree.Tree.init(&carver, P.Cols.node_count);
    var tx = Texts.init(&carver, 1);
    var cu = Customs.init(&carver, 1);
    var want = DrawList.init(&carver, P.Cols.node_count, 1, 1);
    var got = DrawList.init(&carver, P.quad_count, 0, 0);
    pushAll(&t, tiles, 0);
    var order = P.order;
    const ly: Layers = .{ .c = .{ .own = &.{}, .layer = &.{}, .order = &order } };
    var scratch: L.Scratch = undefined;
    var ram: P.Cols.Dynamic = undefined;
    var state: State = .{ .color = .white, .sample = .{ 0, 0, 1, 1 }, .material = .{ 1, 2, 3 } };
    var dirty: P.Dirty = .empty;
    var uploaded: [P.quad_count]Quad = undefined;
    for ([_][2]f32{ .{ 800, 600 }, .{ 30, 20 }, .{ 1, 1 }, .{ 800, 600 } }) |vp| {
        L.run(&scratch, &ram, vp, .{});
        layout.run(&t, &tx, vp);
        Patch.rebuild(&state, &ram, &got, &dirty);
        for (0..3) |frame| {
            if (frame == 1) {
                state.color = .rgb(state.color.b +% 15, state.color.r +% 37, state.color.g);
                state.sample[0] += 0.125;
                state.material[1] += 2.5;
                Patch.apply(.sample, &state, &ram, &got, &dirty);
                Patch.apply(.material, &state, &ram, &got, &dirty);
                Patch.apply(.color, &state, &ram, &got, &dirty);
            }
            for ([_]u32{ 2, 3 }) |i| t.c.look[i].fill = state.color.bitsOf();
            t.c.look[9].border_color = state.color.bitsOf();
            t.x.row[t.c.extra[3]].uv = state.sample;
            t.c.look[5].params[1..4].* = state.material;
            paint.emitLayered(&t, &tx, &cu, "", &ly, &want);
            try expectSameDraw(&want, &got);

            var changed = dirty.iterator(.{});
            while (changed.next()) |i| {
                if (i < got.quad_len) uploaded[i] = got.quads[i];
            }
            try testing.expectEqualSlices(u8, want.quadBytes(), std.mem.sliceAsBytes(uploaded[0..got.quad_len]));
            dirty = .empty;
        }
    }
}

test "shared choice slots paint and hit only the active hosted region" {
    const interop = @import("interop.zig");
    const red: types.Color = comptime .rgb(255, 0, 0);
    const blue: types.Color = comptime .rgb(0, 0, 255);
    const first = interop.region(.first, .{ .size = .{ .px(16), .px(12) }, .fill = red });
    const second = comptime blk: {
        var box = sp.col(.{ .size = .{ .px(40), .px(20) }, .fill = blue, .clip = true }, .{
            sp.col(.{ .size = .{ .px(4), .px(6) }, .clip = true, .fill = .white, .texture = @fromBackingInt(1) }, .{}),
        });
        box.id = "second";
        break :blk box;
    };
    const ui = sp.col(.{ .clip = true }, .{sp.choice(.mode, .{}, .{ first, second })});
    const L = ct_layout.Layout(ui, .{});
    const P = Paint(ui, .{});
    const E = @import("events.zig").Events(ui);
    var buf: [1 << 14]u8 align(64) = undefined;
    var carver: mem.Carver = .{ .buf = &buf };
    var d = DrawList.init(&carver, P.quad_count, 0, 0);
    var scratch: L.Scratch = undefined;
    var ram: P.Cols.Dynamic = undefined;
    const empty: [4]f32 = @splat(0);
    const targets = @import("../interact/targets.zig");
    const entries = [_]targets.Entry{
        .{ .node = 2, .policy = .{ .minimum = .{ 24, 24 } } },
        .{ .node = 3, .policy = .{ .minimum = .{ 24, 24 } } },
    };
    try testing.expect(P.Cols.slot_count < P.Cols.node_count);
    try testing.expectEqual(P.Cols.slot(2), P.Cols.slot(3));
    for ([_]u32{ 0, 1, 9, 0 }) |mode| {
        const sel: L.Regions.Selection = .{.{ .n = mode }};
        L.run(&scratch, &ram, .{ 60, 40 }, .{ .live = sel });
        P.emit(&ram, &d);
        const rects = interop.widgetRects(E, &ram);
        const hit = E.at(&rects, 2, 2);
        // Policy routing must retain the descriptor visibility check even when an
        // inactive alternative shares the selected one's nonempty geometry slot.
        try testing.expectEqual(hit, try E.atPaintTargets(P, &ram, &.{}, 2, 2));
        try testing.expectEqual(hit, try E.atPaintTargets(P, &ram, &entries, 2, 2));
        switch (mode) {
            0 => {
                try testing.expectEqual(E.Widget.first, hit);
                try testing.expectEqual(1, d.quad_len);
                try testing.expectEqual(red.bitsOf(), d.quads[0].fill);
                try testing.expectEqual([4]f32{ 0, 0, 16, 12 }, d.quads[0].rect);
                try testing.expectEqual(empty, interop.rectOf(&ram, 3));
            },
            1 => {
                try testing.expectEqual(E.Widget.second, hit);
                try testing.expectEqual(2, d.quad_len);
                try testing.expectEqual(blue.bitsOf(), d.quads[0].fill);
                try testing.expectEqual([4]f32{ 0, 0, 40, 20 }, d.quads[0].rect);
                try testing.expectEqual(d.quads[0].rect, d.quads[1].clip);
                try testing.expectEqual(empty, interop.rectOf(&ram, 2));
            },
            else => {
                try testing.expectEqual(null, hit);
                try testing.expectEqual(0, d.quad_len);
            },
        }
    }
}

test "unshared inactive choice targets stay absent while ordinary offscreen targets can expand" {
    const ui = sp.col(.{ .clip = true }, .{
        sp.choice(.mode, .{}, .{Spec{ .kind = .row, .id = "only", .name = "Only", .style = .{ .size = .{ .px(16), .px(12) } } }}),
        Spec{ .kind = .row, .id = "outside", .name = "Outside", .style = .{ .float = true, .offset = .{ -8, 20 }, .size = .{ .px(4), .px(4) } } },
    });
    const P = Paint(ui, .{});
    const E = @import("events.zig").Events(ui);
    const targets = @import("../interact/targets.zig");
    const entries = [_]targets.Entry{
        .{ .node = 2, .policy = .{ .minimum = .{ 24, 24 } } },
        .{ .node = 3, .policy = .{ .minimum = .{ 16, 16 } } },
    };
    try testing.expectEqual(P.Cols.node_count, P.Cols.slot_count);
    inline for (.{ ct_layout.Plain(ui, .{}), ct_layout.Layout(ui, .{}) }) |L| {
        var scratch: L.Scratch = undefined;
        var ram: P.Cols.Dynamic = undefined;
        for ([_]u32{ 0, 1, 0 }) |mode| {
            const sel: L.Regions.Selection = .{.{ .n = mode }};
            L.run(&scratch, &ram, .{ 60, 40 }, .{ .live = sel });
            const expected: ?E.Widget = if (mode == 0) .only else null;
            try testing.expectEqual(expected, try E.atPaintTargets(P, &ram, &.{}, 2, 2));
            try testing.expectEqual(expected, try E.atPaintTargets(P, &ram, &entries, 2, 2));
            try testing.expectEqual(0, ram.visible[3]);
            try testing.expectEqual(@as(?E.Widget, null), E.atPaint(P, &ram, 1, 22));
            try testing.expectEqual(E.Widget.outside, try E.atPaintTargets(P, &ram, &entries, 1, 22));
        }
    }
}

// tidy: allow-fn(recursion) depth is the Spec's nesting, fixed in source
fn pushMeasured(t: *tree.Tree, tx: *Texts, comptime s: Spec, parent: u32, spans: []const Span) void {
    const row = t.push(parent, if (s.id) |name| .hash(name) else .none, &s.style);
    if (s.kind == .label) t.c.text[row] = tx.push(row, spans[tx.len], &.{});
    inline for (s.children) |child| pushMeasured(t, tx, child, row, spans);
    t.seal(row);
}

fn expectRuntimeText(comptime s: Spec, spans: []const Span, strings: []const u8, viewport: [2]f32, got: *const DrawList) !void {
    var buf: [64 * 1024]u8 align(64) = undefined;
    var carver: mem.Carver = .{ .buf = &buf };
    var t = tree.Tree.init(&carver, @import("flatten.zig").count(s));
    var tx = Texts.init(&carver, 4);
    var cu = Customs.init(&carver, 1);
    var expected = DrawList.init(&carver, t.cap, tx.cap, 0);
    pushMeasured(&t, &tx, s, 0, spans);
    (@import("../text/protocol.zig").Mono{}).measure(&tx);
    layout.run(&t, &tx, viewport);
    paint.emit(&t, &tx, &cu, strings, &expected);
    try expectSameDraw(&expected, got);
}

test "measured paint interleaves text and quads across clipping, shared choices and RGB patches" {
    const Scene = struct {
        const strings = "firstsecond";
        const spans = [2]Span{ .{ .bytes = 5 }, .{ .start = 5, .bytes = 6 } };
        const panel: types.Style = .{ .clip = true, .opacity = 0.5, .pad = @splat(1), .border = 1 };
        const before = tile(.{ .fill = .white });
        const after = tile(.{ .fill = .white, .texture = @fromBackingInt(2) });
        const a: Spec = .{ .kind = .label, .bind = "a", .style = .{ .fill = .rgb(0, 0, 80), .pad = @splat(2) } };
        const b: Spec = .{ .kind = .label, .bind = "b", .style = .{ .opacity = 0.5, .pad = .{ 3, 1, 4, 1 } } };
        fn page(comptime middle: Spec, comptime last: Spec) Spec {
            return sp.row(.{ .clip = true, .gap = 1 }, .{ before, middle, last });
        }
    };
    const ui = Scene.page(sp.choice(.mode, Scene.panel, .{ Scene.a, Scene.b }), Scene.after);
    const L = ct_layout.Layout(ui, .{});
    const P = Paint(ui, .{});
    const State = struct { tint: types.Color = .white };
    const Patch = P.Patches(State, &.{.{ .node = 5, .field = .tint, .target = .fill_rgb }});
    const Mono = @import("../text/protocol.zig").Mono;
    var buf: [32768]u8 align(64) = undefined;
    var carver: mem.Carver = .{ .buf = &buf };
    var d = DrawList.init(&carver, P.quad_count, P.label_count, 0);
    var scratch: L.Scratch = undefined;
    var ram: P.Cols.Dynamic = undefined;
    const tinted = comptime blk: {
        var last = Scene.after;
        last.style.fill = .rgb(80, 60, 40);
        break :blk last;
    };
    inline for (.{ 0, 1, 2 }) |mode| {
        const alt = comptime switch (mode) {
            0 => sp.col(Scene.panel, .{Scene.a}),
            1 => sp.col(Scene.panel, .{Scene.b}),
            else => sp.col(Scene.panel, .{}),
        };
        const live_spans = Scene.spans[@min(mode, 2)..@min(mode + 1, 2)];
        for ([_][2]f32{ .{ 240, 100 }, .{ 12, 12 } }) |viewport| {
            const sel: L.Regions.Selection = .{.{ .n = mode }};
            const with = .{ .live = sel, .spans = &Scene.spans, .font = Mono{} };
            L.run(&scratch, &ram, viewport, with);
            var dirty: P.Dirty = .empty;
            Patch.rebuildLiveText(&.{}, &ram, sel, &Scene.spans, Scene.strings, &d, &dirty);
            try expectRuntimeText(Scene.page(alt, Scene.after), live_spans, Scene.strings, viewport, &d);
            Patch.apply(.tint, &.{ .tint = tinted.style.fill }, &ram, &d, &dirty);
            try expectRuntimeText(Scene.page(alt, tinted), live_spans, Scene.strings, viewport, &d);
        }
    }

    const plain = Scene.page(sp.col(Scene.panel, .{Scene.a}), Scene.after);
    const LP = ct_layout.Layout(plain, .{});
    const PP = Paint(plain, .{});
    var plain_scratch: LP.Scratch = undefined;
    var plain_ram: LP.Cols.Dynamic = undefined;
    const vp = [2]f32{ 240, 100 };
    LP.run(&plain_scratch, &plain_ram, vp, .{ .spans = Scene.spans[0..1], .font = Mono{} });
    PP.emitText(&plain_ram, Scene.spans[0..1], Scene.strings, &d);
    try expectRuntimeText(plain, Scene.spans[0..1], Scene.strings, vp, &d);
}

test "pure comptime affine painting and exact hit agree with the runtime tree" {
    const s = sp.col(.{ .size = .{ .px(100), .px(80) }, .clip = true }, .{
        sp.col(.{ .size = .{ .px(40), .px(40) }, .clip = true, .radius = 20, .transform = .{ 1, 0.25, 0.5, 1, 30, 5 }, .fill = .rgb(20, 30, 40) }, .{
            sp.col(.{ .size = .{ .px(60), .px(30) }, .fill = .white, .transform = .{ 1, 0, 0, 1, -10, 0 } }, .{}),
        }),
        sp.col(.{ .size = .{ .px(10), .px(10) }, .fill = .white, .offset = .{ 200, 0 }, .transform = .{ 1, 0, 0, 1, -190, 0 } }, .{}),
        sp.col(.{ .size = .{ .px(10), .px(10) }, .fill = .white, .transform = .{ 0, 0, 0, 0, 0, 0 } }, .{}),
    });
    try expectSamePaint(.{ .name = "affine", .State = struct {}, .spec = s }, .{ 100, 80 });
    const L = ct_layout.Layout(s, .{});
    const P = Paint(s, .{});
    var scratch: L.Scratch = undefined;
    var ram: P.Cols.Dynamic = undefined;
    L.run(&scratch, &ram, .{ 100, 80 }, .{});
    var raw: [32 * 1024]u8 align(mem.column_align) = undefined;
    var carver: mem.Carver = .{ .buf = &raw };
    var t = tree.Tree.init(&carver, 8);
    var tx = Texts.init(&carver, 1);
    pushAll(&t, s, 0);
    layout.run(&t, &tx, .{ 100, 80 });
    for (0..80) |y| for (0..100) |x| {
        const point: [2]f32 = .{ @floatFromInt(x), @floatFromInt(y) };
        try testing.expectEqual(geometry.hitNode(&t, 2, point) and t.c.visible[2] != 0, P.hit(&ram, 2, point));
    };
    try testing.expect(!P.hit(&ram, 4, .{ 0, 0 }));
}
