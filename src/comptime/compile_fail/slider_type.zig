//! expect: col > row[0]: slider 'volume' needs a f32 field, not bool
const lcgf = @import("lcgf");
const s = lcgf.spec;
const th = lcgf.widgets_base.Theme.default;
const checkbox = lcgf.widgets_checkbox.ct.checkbox;
const slider = lcgf.widgets_slider.ct.slider;

comptime {
    lcgf.validate.check(struct { volume: bool }, s.col(.{}, .{slider(th, .volume, .volume, .{})}), .{ .require_names = false });
}
