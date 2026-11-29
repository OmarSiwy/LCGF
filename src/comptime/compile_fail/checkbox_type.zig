//! expect: row > row[0]: checkbox 'muted' needs a bool field, not f32 (or Check)
const lcgf = @import("lcgf");
const s = lcgf.spec;
const th = lcgf.widgets_base.Theme.default;
const checkbox = lcgf.widgets_checkbox.ct.checkbox;
const slider = lcgf.widgets_slider.ct.slider;

comptime {
    lcgf.validate.check(struct { muted: f32 }, s.row(.{}, .{checkbox(th, .mute, .muted, "Mute")}), .{ .require_names = false });
}
