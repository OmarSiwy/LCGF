//! expect: col > row[0]: state missing_field.State has no field 'volum'
const lcgf = @import("lcgf");
const s = lcgf.spec;
const th = lcgf.widgets_base.Theme.default;
const checkbox = lcgf.widgets_checkbox.ct.checkbox;
const slider = lcgf.widgets_slider.ct.slider;

const State = struct { volume: f32 };

comptime {
    lcgf.validate.check(State, s.col(.{}, .{slider(th, .volume, .volum, .{})}), .{ .require_names = false });
}
