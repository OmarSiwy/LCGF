//! expect: col > row[1] > row[0]: duplicate widget id 'volume', first used at col > row[0]
const lcgf = @import("lcgf");
const s = lcgf.spec;
const th = lcgf.widgets_base.Theme.default;
const checkbox = lcgf.widgets_checkbox.ct.checkbox;
const slider = lcgf.widgets_slider.ct.slider;

comptime {
    lcgf.validate.check(struct { volume: f32, muted: bool }, s.col(.{}, .{ slider(th, .volume, .volume, .{}), s.row(.{}, .{checkbox(th, .volume, .muted, "Mute")}) }), .{ .require_names = false });
}
