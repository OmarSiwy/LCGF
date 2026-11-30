//! expect: label 'volume' needs a []const u8 field, not f32
const lcgf = @import("lcgf");
const w = lcgf.widgets_base;
const label_zig = lcgf.widgets_label;

const State = struct { volume: f32 = 0 };

comptime {
    _ = w.ComptimeUi(State, lcgf.spec.row(.{}, .{label_zig.ct.label(.default, .volume)}), .default);
}
