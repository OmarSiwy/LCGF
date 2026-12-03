//! The band pool's own cost (src/render/sw/bands.zig): frames of `n` bands whose work is a short
//! hidden chain of multiplies, so what is timed is the claiming of bands (`next`), the start of a
//! frame (`generation`) and the wait for its end (`pending`). Prints ns per band, the minimum over
//! the runs. Not wired into build.zig; build it against the module directly:
//!
//!   zig build-exe -OReleaseFast -mcpu=x86_64_v3 --dep bands -Mroot=bench/micro/bandsbench.zig \
//!       -Mbands=src/render/sw/bands.zig
//!   ./root [threads] [runs]
const std = @import("std");
const bands = @import("bands");
const linux = std.os.linux;

/// Multiplies a band does: about the work of a few hundred pixels, so claiming a band matters.
const work = 64;

const Job = struct {
    seed: u64,

    fn band(j: *const Job, k: u32, n: u32) void {
        std.debug.assert(k < n);
        var x = hide(j.seed +% k);
        for (0..work) |_| x = x *% 0x9e3779b97f4a7c15 +% 1;
        std.mem.doNotOptimizeAway(x);
    }
};

pub fn main(init: std.process.Init) !void {
    var args = try init.minimal.args.iterateAllocator(init.gpa);
    defer args.deinit();
    _ = args.next();
    const threads = if (args.next()) |a| try std.fmt.parseInt(u32, a, 10) else 4;
    const runs = if (args.next()) |a| try std.fmt.parseInt(u32, a, 10) else 200;
    var pool: bands.Pool = undefined;
    try pool.init(init.io, threads);
    defer pool.deinit();
    var buf: [1024]u8 = undefined;
    var out = std.Io.File.stdout().writerStreaming(init.io, &buf);
    const w = &out.interface;
    try w.print("threads {d}, {d} multiplies a band, min of {d} runs\n", .{ pool.count, work, runs });
    for ([_]u32{ 4, 16, 64, 256, 1024 }) |n| {
        const job: Job = .{ .seed = hide(@as(u64, n)) };
        var best: u64 = std.math.maxInt(u64);
        for (0..runs) |_| {
            const t0 = now();
            // Frames of `n` bands, enough of them to dwarf the clock's resolution.
            for (0..16) |_| pool.run(hide(n), &job, Job.band);
            best = @min(best, now() - t0);
        }
        const per_band = @as(f64, @floatFromInt(best)) / @as(f64, @floatFromInt(16 * n));
        try w.print("bands {d:>5}: {d:>8.1} ns per band\n", .{ n, per_band });
    }
    try w.flush();
}

/// Returns `v` through an asm barrier, so the optimizer cannot fold what depends on it.
fn hide(v: anytype) @TypeOf(v) {
    var x = v;
    std.mem.doNotOptimizeAway(&x);
    return x;
}

fn now() u64 {
    var ts: linux.timespec = undefined;
    _ = linux.clock_gettime(.MONOTONIC, &ts);
    return @as(u64, @intCast(ts.sec)) * 1_000_000_000 + @as(u64, @intCast(ts.nsec));
}
