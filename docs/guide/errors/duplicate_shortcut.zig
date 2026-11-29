//! expect: two shortcuts on key 22 with the same modifiers
const lcgf = @import("lcgf");
const s = lcgf.spec;
const th: lcgf.widgets_base.Theme = .default;

const E = lcgf.events.Events(s.row(.{}, .{ lcgf.widgets_checkbox.ct.checkbox(th, .mute, .muted, "Mute"), lcgf.widgets_slider.ct.slider(th, .volume, .volume, .{}) }));

comptime {
    _ = E.Shortcuts(&.{
        .{ .code = 22, .mods = .{ .ctrl = true }, .widget = .mute },
        .{ .code = 22, .mods = .{ .ctrl = true }, .widget = .volume },
    }).slots;
}
