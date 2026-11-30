//! expect: Frame.end: unknown option 'grid'
const lcgf = @import("lcgf");

export fn example(f: *lcgf.frame.Frame) void {
    var gs: lcgf.grid.Grids = undefined;
    _ = f.end(.{ .grid = &gs });
}
