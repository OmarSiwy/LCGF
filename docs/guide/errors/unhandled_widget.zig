//! expect: switch must handle all possibilities
const lcgf = @import("lcgf");
const s = lcgf.spec;
const th: lcgf.widgets_base.Theme = .default;

const E = lcgf.events.Events(s.row(.{}, .{ lcgf.widgets_checkbox.ct.checkbox(th, .mute, .muted, "Mute"), lcgf.widgets_slider.ct.slider(th, .volume, .volume, .{}) }));

export fn handle(k: u8) u32 {
    const hit: E.Widget = @fromBackingInt(@intCast(k));
    return switch (hit) {
        .mute => 1,
    };
}
