//! expect: col > col[2] > row[1] > row[3]: slider 'gain' needs a f32 field, not u8
const lcgf = @import("lcgf");
const s = lcgf.spec;
const th = lcgf.widgets_base.Theme.default;
const checkbox = lcgf.widgets_checkbox.ct.checkbox;
const slider = lcgf.widgets_slider.ct.slider;

// The path counts every child, labels included, so it matches `children[i]` at each level.
comptime {
    lcgf.validate.check(struct { gain: u8, x: f32 }, s.col(.{}, .{
        s.label(.x),
        s.label(.x),
        s.col(.{}, .{
            s.row(.{}, .{}),
            s.row(.{}, .{
                s.label(.x),
                s.label(.x),
                slider(th, .a, .x, .{}),
                slider(th, .b, .gain, .{}),
            }),
        }),
    }), .{ .require_names = false });
}
