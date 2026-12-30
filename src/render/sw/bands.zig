//! One frame drawn by several threads, a band of rows each: pixels of different bands are
//! independent, so the threads share nothing but a counter of the next band (Blend2D's and
//! vello_cpu's multithreaded contexts split the target the same way). The caller's thread works
//! too; the others are spawned once and sleep between frames.
//!
//! Bands are taken from a counter, so more bands than threads balance a load whose rows are not
//! equally busy. But every band walks the whole draw list: a quad wholly above or below a band
//! costs two compares there (`Software.drawQuads`) and the read of its 136 bytes, so with
//! thousands of quads one band a thread is fastest.
//!
//!     var pool: bands.Pool = undefined;
//!     try pool.init(io, 4);
//!     defer pool.deinit();
//!     pool.run(pool.count, &frame_args, drawBand); // drawBand(args, k, n): gfx.frame(.{ .fb, .scissor = sw.tile(fb, k, n) }, ...)
//!
//! The renderer itself stays free of threads and of the OS; this file is for hosts that have both.

const std = @import("std");
const builtin = @import("builtin");

pub const max_threads = 16;

pub const Pool = struct {
    io: std.Io,
    /// Threads at work on a frame, the caller's included.
    count: u32,
    workers: [max_threads - 1]std.Thread = undefined,
    /// Bumped to start a frame; workers sleep on it.
    generation: Line = .{},
    /// Workers still on the current frame; the caller sleeps on it.
    pending: Line = .{},
    /// The next band to draw.
    next: Line = .{},
    bands: u32 = 0,
    context: *anyopaque = undefined,
    band: *const fn (context: *anyopaque, k: u32, n: u32) void = undefined,
    quit: bool = false,

    /// An atomic alone on its cache line (P4): every thread's `fetchAdd` on `next` would otherwise
    /// take, band after band, the line the caller spins on (`pending`) and the workers sleep on
    /// (`generation`).
    const Line = struct {
        value: std.atomic.Value(u32) align(std.atomic.cache_line) = .init(0),

        comptime {
            std.debug.assert(@sizeOf(Line) == std.atomic.cache_line);
        }
    };

    /// Spins before sleeping: a frame is a few hundred microseconds, a futex wake about ten.
    const spins = 1 << 12;

    /// Starts `count - 1` worker threads (at most `max_threads - 1`).
    /// A single-threaded build gets a pool of the caller's thread alone.
    pub fn init(pool: *Pool, io: std.Io, count: u32) std.Thread.SpawnError!void {
        pool.* = .{ .io = io, .count = if (builtin.single_threaded) 1 else std.math.clamp(count, 1, max_threads) };
        if (builtin.single_threaded) return;
        for (pool.workers[0 .. pool.count - 1], 0..) |*w, i| {
            // The default stack: only the pages used are backed, and libc takes a program's
            // thread-local bytes (256 KB of std's own in a safe build) out of it.
            w.* = std.Thread.spawn(.{}, worker, .{pool}) catch |err| {
                pool.count = @intCast(i + 1);
                pool.deinit();
                return err;
            };
        }
    }

    /// Stops and joins every worker thread; the pool is then the caller's thread alone.
    pub fn deinit(pool: *Pool) void {
        if (builtin.single_threaded) return;
        pool.quit = true;
        _ = pool.generation.value.fetchAdd(1, .release);
        pool.io.futexWake(u32, &pool.generation.value.raw, max_threads);
        for (pool.workers[0 .. pool.count - 1]) |w| w.join();
        pool.count = 1;
    }

    /// Calls `band(context, k, n)` once for each k < n, `count` at a time, and returns when all
    /// have. `context` must outlive the call. Asserts that the pool was initialized (`init`).
    pub fn run(pool: *Pool, n: u32, context: anytype, comptime band: fn (@TypeOf(context), u32, u32) void) void {
        const erased = struct {
            fn call(c: *anyopaque, k: u32, total: u32) void {
                band(@ptrCast(@alignCast(c)), k, total);
            }
        };
        std.debug.assert(pool.count >= 1);
        std.debug.assert(pool.count <= max_threads);
        if (pool.count == 1 or n <= 1) {
            for (0..n) |k| band(context, @intCast(k), n);
            return;
        }
        pool.share(n, @ptrCast(@constCast(context)), erased.call);
    }

    /// `run` over the workers, past the generic shell: one copy for every band function.
    fn share(pool: *Pool, n: u32, context: *anyopaque, band: @FieldType(Pool, "band")) void {
        pool.context = context;
        pool.band = band;
        pool.bands = n;
        pool.next.value.store(0, .monotonic);
        pool.pending.value.store(pool.count - 1, .monotonic);
        _ = pool.generation.value.fetchAdd(1, .release);
        pool.io.futexWake(u32, &pool.generation.value.raw, max_threads);
        pool.work();
        var left = pool.pending.value.load(.acquire);
        var i: u32 = 0;
        while (left != 0) : (left = pool.pending.value.load(.acquire)) {
            if (i < spins) {
                std.atomic.spinLoopHint();
                i += 1;
            } else pool.io.futexWaitUncancelable(u32, &pool.pending.value.raw, left);
        }
        // Every band was claimed: the caller's `work` returned only past the last one.
        std.debug.assert(pool.next.value.load(.monotonic) >= n);
    }

    fn work(pool: *Pool) void {
        // Bound: `pool.bands` claims; `next` only grows, so the loop ends past the last band.
        while (true) {
            const k = pool.next.value.fetchAdd(1, .monotonic);
            if (k >= pool.bands) return;
            pool.band(pool.context, k, pool.bands);
        }
    }

    fn worker(pool: *Pool) void {
        var seen: u32 = 0;
        // Runs until `quit`: a worker thread's event loop, one pass per generation.
        while (true) {
            var now = pool.generation.value.load(.acquire);
            var i: u32 = 0;
            while (now == seen) : (now = pool.generation.value.load(.acquire)) {
                if (i < spins) {
                    std.atomic.spinLoopHint();
                    i += 1;
                } else pool.io.futexWaitUncancelable(u32, &pool.generation.value.raw, seen);
            }
            seen = now;
            if (pool.quit) return;
            pool.work();
            if (pool.pending.value.fetchSub(1, .acq_rel) == 1) pool.io.futexWake(u32, &pool.pending.value.raw, 1);
        }
    }
};

test "every band drawn once" {
    var pool: Pool = undefined;
    try pool.init(std.testing.io, 3);
    defer pool.deinit();
    // A line a band, as `Pool` keeps its own counters.
    var hits: [37]Pool.Line = @splat(.{});
    for (0..50) |_| {
        pool.run(37, &hits, struct {
            fn band(h: *[37]Pool.Line, k: u32, n: u32) void {
                std.debug.assert(n == 37);
                _ = h[k].value.fetchAdd(1, .monotonic);
            }
        }.band);
    }
    for (&hits) |*h| try std.testing.expectEqual(50, h.value.load(.monotonic));
}
