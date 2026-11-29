//! Signals: change counters for the runtime front end (tier 1). The value lives in the caller's
//! data, not here; a signal is only a version number that goes up when that data changes.
//! Nothing subscribes and nothing is called back: a reader keeps the versions it last saw
//! (`stamp`) and compares. The comptime front end resolves the same graph at compile time
//! (src/comptime/signals.zig). Ported from prototype/ui.zig ("Signals").

const std = @import("std");
const mem = @import("../core/mem.zig");
const simd = @import("../core/simd.zig");

/// A row of `Signals.version`. `unset` is a signal not created yet (`Cell.of`): it reads as
/// version 0 and is created by the first change.
pub const Signal = enum(u32) { unset = std.math.maxInt(u32), _ };

pub const Signals = struct {
    /// One counter per signal. Wraps; only equality is ever asked of it.
    version: []u32,
    len: u32 = 0,
    cap: u32,
    /// Bumps made inside an open transaction, added to `version` by the outermost `commit`.
    staged: []u32,
    /// Open transactions (`begin` without its `commit`).
    depth: u32 = 0,
    /// Something changed since the last frame. The frame's `finish` clears it; the scheduler
    /// reads it to decide whether a frame is needed.
    dirty: bool = false,

    pub fn init(carver: *mem.Carver, cap: u32) Signals {
        return .{ .cap = cap, .version = carver.slice(u32, simd.rows(cap)), .staged = carver.slice(u32, simd.rows(cap)) };
    }

    /// A new signal at version 0. Past `cap` every new signal shares the last row: they report
    /// each other's changes, which costs extra work but never a missed update.
    pub fn create(s: *Signals) Signal {
        const i = @min(s.len, s.cap - 1);
        s.len = i + 1;
        return @fromBackingInt(i);
    }

    /// Records that the data behind `sig` changed (or did not: `changed` is folded in
    /// arithmetically, so callers need no `if`).
    /// Inside a transaction the bump is staged: versions, and so every stamp, stay as they were
    /// until the outermost `commit`.
    pub fn bump(s: *Signals, sig: Signal, changed: bool) void {
        const open = s.depth != 0;
        const col = if (open) s.staged else s.version;
        // `unset` is no signal: it lands on the last (padding) row and adds nothing.
        const real = simd.andB(changed, sig != .unset);
        col[@min(@backingInt(sig), col.len - 1)] +%= @intFromBool(real);
        s.dirty = simd.orB(s.dirty, simd.andB(real, !open));
    }

    /// Opens a transaction: changes until the matching `commit` become visible together, as one
    /// update. Transactions nest; only the outermost commit publishes.
    pub fn begin(s: *Signals) void {
        s.depth += 1;
    }

    /// Closes a transaction. The outermost one adds every staged bump to its version (SIMD over
    /// the padded column) and marks dirty if any signal changed. A signal changed several times
    /// in one transaction moves its stamp once, so a reader recomputes once.
    pub fn commit(s: *Signals) void {
        s.depth -|= 1;
        if (s.depth != 0) return;
        var any: simd.U = @splat(0);
        const n = simd.padded(s.len);
        var i: usize = 0;
        while (i < n) : (i += simd.lanes) {
            const add = simd.loadU(s.staged, i);
            simd.storeU(s.version, i, simd.loadU(s.version, i) +% add);
            simd.storeU(s.staged, i, @splat(0));
            any |= add;
        }
        s.dirty = simd.orB(s.dirty, @reduce(.Or, any) != 0);
    }

    /// `bump` for data that is known to have changed.
    pub fn touch(s: *Signals, sig: Signal) void {
        s.bump(sig, true);
    }

    /// Fingerprint (FNV-1a) of a dependency list at its current versions. Equal stamps mean
    /// none of `deps` changed in between (barring a 64-bit collision). Order matters.
    pub fn stamp(s: *const Signals, deps: []const Signal) u64 {
        var h: u64 = 0xcbf2_9ce4_8422_2325;
        for (deps) |dep| {
            const i = @backingInt(dep);
            // `unset` reads as version 0: a clamped load, masked, with no jump on the dep.
            const v = s.version[@min(i, s.version.len - 1)] & (0 -% @as(u32, @intFromBool(dep != .unset)));
            h = (h ^ ((@as(u64, i) << 32) | v)) *% 0x0000_0100_0000_01b3;
        }
        return h;
    }
};

/// A value paired with its signal. Nothing here the caller could not write with `Signals.bump`;
/// it exists so the common case is one call.
///
/// `of` makes one without a `Signals`, so it can be a field's default (`count: Cell(i32) =
/// .of(0)`); its signal is created by the first `set` that changes the value.
pub fn Cell(comptime T: type) type {
    return struct {
        value: T,
        signal: Signal = .unset,

        const Self = @This();

        pub fn init(signals: *Signals, value: T) Self {
            return .{ .value = value, .signal = signals.create() };
        }
        /// A cell whose signal is created on its first change.
        pub fn of(value: T) Self {
            return .{ .value = value };
        }
        pub fn get(self: *const Self) T {
            return self.value;
        }
        /// Stores `value`; the signal is bumped only if it differs from the old one.
        pub fn set(self: *Self, signals: *Signals, value: T) void {
            const changed = !std.meta.eql(self.value, value);
            self.value = value;
            if (self.signal == .unset) {
                if (!changed) return;
                self.signal = signals.create();
            }
            signals.bump(self.signal, changed);
        }
    };
}

/// A value computed from other signals (a memo), with its own signal and the stamp of the
/// inputs it was last computed from. `update` names the inputs once and calls the function
/// only when one of them changed since the last computation:
///
///     total: Derived(i32) = .of(0),
///     ...
///     const t = app.total.update(sig, &.{ a.signal, b.signal }, add, .{ a.get(), b.get() });
///
/// The arguments are evaluated on every call (pass what is cheap to read); the function runs at
/// most once per change of its inputs. `stale` and `set` are the same steps, for a computation
/// that is not one function call.
///
/// Its own signal is bumped only when the new value differs, so a recompute that lands on the
/// same value leaves everything downstream valid.
pub fn Derived(comptime T: type) type {
    return struct {
        cell: Cell(T),
        /// `Signals.stamp` of the inputs at the last `set`.
        stamp: u64 = 0,
        /// `set` has run (or `init`): `stamp` is meaningful.
        computed: bool = false,

        const Self = @This();

        pub fn init(signals: *Signals, deps: []const Signal, value: T) Self {
            return .{ .cell = .init(signals, value), .stamp = signals.stamp(deps), .computed = true };
        }
        /// A memo holding `value` until its first `update`, which always computes.
        pub fn of(value: T) Self {
            return .{ .cell = .of(value) };
        }
        pub fn get(self: *const Self) T {
            return self.cell.value;
        }
        pub fn signal(self: *const Self) Signal {
            return self.cell.signal;
        }
        /// An input changed since the last `set`.
        pub fn stale(self: *const Self, signals: *const Signals, deps: []const Signal) bool {
            return !self.computed or signals.stamp(deps) != self.stamp;
        }
        /// Stores a value computed from `deps` at their current versions.
        pub fn set(self: *Self, signals: *Signals, deps: []const Signal, value: T) void {
            self.stamp = signals.stamp(deps);
            self.computed = true;
            self.cell.set(signals, value);
        }
        /// The value, recomputed as `@call(.auto, func, args)` first when an input in `deps`
        /// changed since the last computation (or there was none).
        pub fn update(self: *Self, signals: *Signals, deps: []const Signal, comptime func: anytype, args: anytype) T {
            if (self.stale(signals, deps)) self.set(signals, deps, @call(.auto, func, args));
            return self.cell.value;
        }
    };
}

/// A reaction to signals that the caller runs (saving a file, sending a message), at most once
/// per frame. No callback is stored: `due` says whether to run it now and the caller runs it,
/// in its own code, in its own order:
///
///     if (save.due(&ctx.signals, &.{ volume.signal, muted.signal }, ctx.frame)) writeSettings();
///
/// It is due on first use, then whenever an input changed since it last ran. Changes made after
/// it ran in a frame wait for the next frame, so a burst of changes runs it once.
pub const Effect = struct {
    /// `Signals.stamp` of the inputs when it last ran.
    stamp: u64 = 0,
    /// Frame it last ran in.
    frame: u32 = @import("../core/types.zig").none,

    /// True when the effect should run now; then it counts as run in `frame`.
    pub fn due(e: *Effect, signals: *const Signals, deps: []const Signal, frame: u32) bool {
        const now = signals.stamp(deps);
        const run = simd.andB(now != e.stamp, frame != e.frame);
        if (run) {
            e.stamp = now;
            e.frame = frame;
        }
        return run;
    }
};

const testing = std.testing;

/// Signals over a static buffer, for tests.
fn fixture(comptime cap: u32) Signals {
    const S = struct {
        var buffer: [2 * (simd.rows(cap) * 4 + mem.column_align)]u8 align(mem.column_align) = undefined;
    };
    var carver: mem.Carver = .{ .buf = &S.buffer };
    return .init(&carver, cap);
}

test "bump: a change raises the version and marks dirty; no change does neither" {
    var s = fixture(4);
    const a = s.create();
    const b = s.create();
    try testing.expect(a != b);
    try testing.expectEqual(@as(u32, 0), s.version[@backingInt(a)]);

    s.bump(a, false);
    try testing.expectEqual(@as(u32, 0), s.version[@backingInt(a)]);
    try testing.expect(!s.dirty);

    s.bump(a, true);
    s.touch(a);
    try testing.expectEqual(@as(u32, 2), s.version[@backingInt(a)]);
    try testing.expectEqual(@as(u32, 0), s.version[@backingInt(b)]);
    try testing.expect(s.dirty);
    // A later unchanged bump does not clear it.
    s.bump(b, false);
    try testing.expect(s.dirty);
}

test "bump: versions wrap instead of overflowing" {
    var s = fixture(1);
    const a = s.create();
    s.version[@backingInt(a)] = std.math.maxInt(u32);
    s.touch(a);
    try testing.expectEqual(@as(u32, 0), s.version[@backingInt(a)]);
}

test "create: past capacity, new signals share the last row" {
    var s = fixture(2);
    _ = s.create();
    const last = s.create();
    const extra = s.create();
    try testing.expectEqual(last, extra);
    try testing.expectEqual(@as(u32, 2), s.len);
}

test "Cell: set bumps its signal only when the value changes" {
    var s = fixture(4);
    var n: Cell(u32) = .init(&s, 3);
    var p: Cell([2]f32) = .init(&s, .{ 1, 2 });
    try testing.expect(n.signal != p.signal);
    try testing.expectEqual(@as(u32, 3), n.get());

    n.set(&s, 3);
    p.set(&s, .{ 1, 2 });
    try testing.expect(!s.dirty);
    try testing.expectEqual(@as(u32, 0), s.version[@backingInt(n.signal)]);

    n.set(&s, 4);
    try testing.expectEqual(@as(u32, 4), n.get());
    try testing.expectEqual(@as(u32, 1), s.version[@backingInt(n.signal)]);
    try testing.expectEqual(@as(u32, 0), s.version[@backingInt(p.signal)]);
    try testing.expect(s.dirty);
}

test "stamp: changes with any dependency's version, and with the list" {
    var s = fixture(4);
    const a = s.create();
    const b = s.create();
    const ab = s.stamp(&.{ a, b });
    try testing.expectEqual(ab, s.stamp(&.{ a, b }));
    try testing.expect(ab != s.stamp(&.{a}));
    try testing.expect(ab != s.stamp(&.{ b, a }));
    try testing.expect(s.stamp(&.{}) != ab);
    s.bump(b, false);
    try testing.expectEqual(ab, s.stamp(&.{ a, b }));
    s.touch(b);
    try testing.expect(ab != s.stamp(&.{ a, b }));
}

test "Derived: recomputed once per input change; downstream sees only real changes" {
    var s = fixture(8);
    var a: Cell(i32) = .init(&s, 2);
    var b: Cell(i32) = .init(&s, 3);
    const deps = [_]Signal{ a.signal, b.signal };
    var sum: Derived(i32) = .init(&s, &deps, a.get() + b.get());
    // A second level reads the first through its signal.
    var sign: Derived(bool) = .init(&s, &.{sum.signal()}, sum.get() > 0);
    var computes: u32 = 0;

    const Step = struct {
        fn run(sg: *Signals, x: *Cell(i32), y: *Cell(i32), d: *Derived(i32), e: *Derived(bool), n: *u32) void {
            const in = [_]Signal{ x.signal, y.signal };
            if (d.stale(sg, &in)) {
                n.* += 1;
                d.set(sg, &in, x.get() + y.get());
            }
            const up = [_]Signal{d.signal()};
            if (e.stale(sg, &up)) e.set(sg, &up, d.get() > 0);
        }
    };

    Step.run(&s, &a, &b, &sum, &sign, &computes);
    try testing.expectEqual(@as(u32, 0), computes);

    a.set(&s, 4);
    b.set(&s, 1);
    Step.run(&s, &a, &b, &sum, &sign, &computes);
    Step.run(&s, &a, &b, &sum, &sign, &computes);
    try testing.expectEqual(@as(u32, 1), computes);
    try testing.expectEqual(@as(i32, 5), sum.get());

    // Inputs changed, sum did not: the second level keeps its stamp and its signal.
    const sign_version = s.version[@backingInt(sign.signal())];
    const sum_stamp = sign.stamp;
    a.set(&s, 3);
    b.set(&s, 2);
    Step.run(&s, &a, &b, &sum, &sign, &computes);
    try testing.expectEqual(@as(u32, 2), computes);
    try testing.expectEqual(sum_stamp, sign.stamp);

    a.set(&s, -9);
    Step.run(&s, &a, &b, &sum, &sign, &computes);
    try testing.expect(!sign.get());
    try testing.expectEqual(sign_version + 1, s.version[@backingInt(sign.signal())]);
}

test "begin, commit: changes inside a transaction appear together, once" {
    var s = fixture(4);
    var a: Cell(u32) = .init(&s, 0);
    var b: Cell(u32) = .init(&s, 0);
    const deps = [_]Signal{ a.signal, b.signal };
    var sum: Derived(u32) = .init(&s, &deps, 0);

    s.begin();
    a.set(&s, 1);
    a.set(&s, 2);
    s.begin(); // nested: only the outer commit publishes
    b.set(&s, 5);
    s.commit();
    // Nothing visible yet: no stamp moved, nothing to recompute, no frame requested.
    try testing.expect(!sum.stale(&s, &deps));
    try testing.expect(!s.dirty);
    s.commit();

    try testing.expect(s.dirty);
    try testing.expect(sum.stale(&s, &deps));
    sum.set(&s, &deps, a.get() + b.get());
    try testing.expectEqual(@as(u32, 7), sum.get());
    try testing.expect(!sum.stale(&s, &deps));
    try testing.expectEqual(@as(u32, 2), s.version[@backingInt(a.signal)]);
    try testing.expectEqual(@as(u32, 1), s.version[@backingInt(b.signal)]);
    for (s.staged) |v| try testing.expectEqual(@as(u32, 0), v);
}

test "commit: a transaction without changes requests nothing; unbalanced commits are harmless" {
    var s = fixture(2);
    var a: Cell(u32) = .init(&s, 1);
    s.begin();
    a.set(&s, 1);
    s.commit();
    try testing.expect(!s.dirty);
    s.commit();
    try testing.expectEqual(@as(u32, 0), s.depth);
    a.set(&s, 2);
    try testing.expect(s.dirty);
    try testing.expectEqual(@as(u32, 1), s.version[@backingInt(a.signal)]);
}

test "Effect: due on first use, then once per frame in which an input changed" {
    var s = fixture(4);
    var a: Cell(u32) = .init(&s, 0);
    var other: Cell(u32) = .init(&s, 0);
    var save: Effect = .{};
    const deps = [_]Signal{a.signal};

    try testing.expect(save.due(&s, &deps, 1));
    try testing.expect(!save.due(&s, &deps, 1));
    try testing.expect(!save.due(&s, &deps, 2));

    // A burst inside one frame: the effect runs once and sees the latest value.
    a.set(&s, 1);
    try testing.expect(save.due(&s, &deps, 3));
    a.set(&s, 2);
    a.set(&s, 3);
    try testing.expect(!save.due(&s, &deps, 3));
    // The changes after it ran are not lost: they run it next frame.
    try testing.expect(save.due(&s, &deps, 4));
    try testing.expect(!save.due(&s, &deps, 5));

    // Signals it does not read never make it due.
    other.set(&s, 9);
    try testing.expect(!save.due(&s, &deps, 6));
}

// ---- through the runtime front end ---------------------------------------------

test "signals in the host loop: a change wakes the host for one frame, effects run in it" {
    const Context = @import("context.zig").Context;
    const Input = @import("../core/input.zig").Input;
    const limits: @import("context.zig").Limits = .{ .nodes = 16, .texts = 2, .customs = 1, .strings = 64, .signals = 4, .depth = 4 };
    const S = struct {
        var buffer: [Context.requiredBytes(limits)]u8 align(mem.column_align) = undefined;
    };
    var ctx = try Context.init(&S.buffer, limits);
    const in: Input = .{ .viewport = .{ 100, 100 } };
    var count: Cell(u32) = .init(&ctx.signals, 0);
    var title: Cell(u32) = .init(&ctx.signals, 0);
    var save: Effect = .{};
    var saves: u32 = 0;

    const App = struct {
        fn frame(c: *Context, i: *const Input, n: *Cell(u32), e: *Effect, runs: *u32) void {
            var f = c.begin(i);
            _ = f.leaf(.none, .{ .size = .{ .px(@floatFromInt(n.get())), .px(10) } });
            if (e.due(&c.signals, &.{n.signal}, c.frame)) runs.* += 1;
            _ = f.end(.{});
        }
    };

    // Start-up: the first frame and its settle frame, then idle.
    App.frame(&ctx, &in, &count, &save, &saves);
    App.frame(&ctx, &in, &count, &save, &saves);
    try testing.expect(!ctx.needsFrame(&in));
    try testing.expectEqual(@as(u32, 1), saves);

    // Setting the same value is not a change: the host stays asleep.
    count.set(&ctx.signals, 0);
    try testing.expect(!ctx.needsFrame(&in));

    // A change, even made between frames, wakes the host; one frame consumes it.
    count.set(&ctx.signals, 5);
    try testing.expect(ctx.needsFrame(&in));
    App.frame(&ctx, &in, &count, &save, &saves);
    try testing.expect(!ctx.needsFrame(&in));
    try testing.expectEqual(@as(u32, 2), saves);

    // A transaction: nothing is requested until it commits, then one frame and one save.
    ctx.signals.begin();
    count.set(&ctx.signals, 6);
    count.set(&ctx.signals, 7);
    title.set(&ctx.signals, 1);
    try testing.expect(!ctx.needsFrame(&in));
    ctx.signals.commit();
    try testing.expect(ctx.needsFrame(&in));
    App.frame(&ctx, &in, &count, &save, &saves);
    try testing.expect(!ctx.needsFrame(&in));
    try testing.expectEqual(@as(u32, 3), saves);

    // A signal the effect does not read wakes the host but does not run it.
    title.set(&ctx.signals, 2);
    App.frame(&ctx, &in, &count, &save, &saves);
    try testing.expectEqual(@as(u32, 3), saves);
}

test "signals past Limits.signals share a row: extra wake-ups, never a missed one" {
    const Context = @import("context.zig").Context;
    const Input = @import("../core/input.zig").Input;
    const limits: @import("context.zig").Limits = .{ .nodes = 8, .texts = 1, .customs = 1, .strings = 16, .signals = 2, .depth = 4 };
    const S = struct {
        var buffer: [Context.requiredBytes(limits)]u8 align(mem.column_align) = undefined;
    };
    var ctx = try Context.init(&S.buffer, limits);
    const in: Input = .{};
    var a: Cell(u8) = .init(&ctx.signals, 0);
    const b: Cell(u8) = .init(&ctx.signals, 0);
    var c: Cell(u8) = .init(&ctx.signals, 0);
    try testing.expectEqual(b.signal, c.signal);
    const view: Derived(u8) = .init(&ctx.signals, &.{b.signal}, 0);
    for (0..2) |_| {
        var f = ctx.begin(&in);
        _ = f.end(.{});
    }
    try testing.expect(!ctx.needsFrame(&in));
    a.set(&ctx.signals, 1);
    try testing.expect(!view.stale(&ctx.signals, &.{b.signal}));
    c.set(&ctx.signals, 1);
    try testing.expect(ctx.needsFrame(&in));
    try testing.expect(view.stale(&ctx.signals, &.{b.signal}));
}

test "Cell.of, Derived.of: no Signals until the first change; update computes once per change" {
    var s = fixture(4);
    const App = struct {
        count: Cell(i32) = .of(2),
        doubled: Derived(i32) = .of(0),
        calls: u32 = 0,

        fn double(app: *@This(), n: i32) i32 {
            app.calls += 1;
            return n * 2;
        }
    };
    var app: App = .{};
    try testing.expectEqual(Signal.unset, app.count.signal);
    // The first update computes, then holds while the count is the same.
    try testing.expectEqual(@as(i32, 4), app.doubled.update(&s, &.{app.count.signal}, App.double, .{ &app, app.count.get() }));
    try testing.expectEqual(@as(i32, 4), app.doubled.update(&s, &.{app.count.signal}, App.double, .{ &app, app.count.get() }));
    try testing.expectEqual(@as(u32, 1), app.calls);
    // The memo's own change (0 to 4) marked dirty; a frame would clear it. Setting the same
    // value creates nothing and changes nothing.
    s.dirty = false;
    app.count.set(&s, 2);
    try testing.expectEqual(Signal.unset, app.count.signal);
    try testing.expect(!s.dirty);
    // The first change creates the signal, marks dirty and makes the memo stale once.
    app.count.set(&s, 5);
    try testing.expect(app.count.signal != .unset);
    try testing.expect(s.dirty);
    try testing.expectEqual(@as(i32, 10), app.doubled.update(&s, &.{app.count.signal}, App.double, .{ &app, app.count.get() }));
    try testing.expectEqual(@as(i32, 10), app.doubled.update(&s, &.{app.count.signal}, App.double, .{ &app, app.count.get() }));
    try testing.expectEqual(@as(u32, 2), app.calls);
    // A memo's own signal follows the same rule: created when its value first changes.
    try testing.expect(app.doubled.signal() != .unset);
}

test "touch: a signal never set is a no-op" {
    var s = fixture(4);
    const App = struct { items: Cell(u32) = .of(0) };
    const app: App = .{};
    s.touch(app.items.signal);
    s.bump(.unset, false);
    try testing.expect(!s.dirty);
    try testing.expectEqual(@as(u32, 0), s.version[s.version.len - 1]);
}
