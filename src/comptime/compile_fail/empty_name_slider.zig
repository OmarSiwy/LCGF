//! expect: row > row[0]: widget 'volume' has no accessible name; give it one with spec.named(..., "Name")
const lcgf = @import("lcgf");
const s = lcgf.spec;
const th = lcgf.widgets_base.Theme.default;
const slider = lcgf.widgets_slider.ct.slider;

// An empty name is no name.
comptime {
    const unnamed = s.named(slider(th, .volume, .volume, .{}), "");
    lcgf.validate.check(struct { volume: f32 }, s.row(.{}, .{unnamed}), .{});
}
