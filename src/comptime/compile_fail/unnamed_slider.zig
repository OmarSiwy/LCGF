//! expect: col > row[0] > row[1]: widget 'volume' has no accessible name; give it one with spec.named(..., "Name")
const lcgf = @import("lcgf");
const s = lcgf.spec;
const th = lcgf.widgets_base.Theme.default;
const checkbox = lcgf.widgets_checkbox.ct.checkbox;
const slider = lcgf.widgets_slider.ct.slider;

comptime {
    lcgf.validate.check(struct { volume: f32, muted: bool }, s.col(.{}, .{
        s.row(.{}, .{
            s.named(checkbox(th, .mute, .muted, "Mute"), "Mute"),
            slider(th, .volume, .volume, .{}),
        }),
    }), .{});
}
