//! Form with validation: two fields (a name and an age) and a Submit button. The name is a
//! `textfield` over a `Text(32)` and the age a `number` field over a `Number`, both the
//! application's state; validation is a plain function of the text, run every frame, and its
//! message is shown under the field once the field has been touched. The age field takes
//! typed text as its value when it loses focus, and gives the old value back for text that is
//! not a number. Submit only takes the values when both are valid.

const std = @import("std");
const lcgf = @import("lcgf");
const lcgf_app = @import("lcgf_app");
const w = lcgf.widgets_base;
const button_zig = lcgf.widgets_button;
const label_zig = lcgf.widgets_label;
const textfield = lcgf.widgets_textfield;
const number = lcgf.widgets_number;
const Frame = lcgf.frame.Frame;
const types = lcgf.types;
const Id = types.Id;
const Color = types.Color;
const Events = lcgf.shell_iface.Events;

pub const id_name = Id.from("name");
pub const id_age = Id.from("age");
pub const id_submit = Id.from("submit");

const error_color: Color = .rgb(240, 90, 90);

/// Why a name is not accepted; null when it is.
pub fn checkName(s: []const u8) ?[]const u8 {
    const t = std.mem.trim(u8, s, " ");
    if (t.len == 0) return "Name is required";
    if (t.len < 2) return "Name needs at least 2 letters";
    return null;
}

/// Why an age is not accepted; null when it is.
pub fn checkAge(s: []const u8) ?[]const u8 {
    if (s.len == 0) return "Age is required";
    const n = std.fmt.parseInt(u8, s, 10) catch return "Age must be a whole number";
    if (n > 150) return "Age must be 150 or less";
    return null;
}

pub const App = struct {
    theme: w.Theme = .default,
    name: textfield.Text(32) = .{},
    age: number.Number = .{},
    /// Edited or submitted once: only then is the field's error shown.
    name_touched: bool = false,
    age_touched: bool = false,
    /// The values taken by the last valid Submit.
    submitted: u32 = 0,
    saved_name: [32]u8 = undefined,
    saved_name_len: usize = 0,
    saved_age: u8 = 0,

    pub fn build(app: *App, f: *Frame, _: *const Events) void {
        const th = &app.theme;
        _ = f.open(.from("form"), .{ .size = .{ .px(320), .fit }, .pad = @splat(16), .gap = 6, .fill = th.panel });
        _ = label_zig.label(f, th, "Name");
        _ = textfield.textfield(f, th, id_name, &app.name, "");
        app.name_touched = app.name_touched or app.name.result.changed;
        const name_err = checkName(app.name.text());
        errorLine(f, th, name_err, app.name_touched);
        _ = label_zig.label(f, th, "Age");
        _ = number.number(f, th, id_age, &app.age, .{ .lo = 0, .hi = 150 });
        app.age_touched = app.age_touched or app.age.text.result.changed;
        const age_err = checkAge(app.age.text.text());
        errorLine(f, th, age_err, app.age_touched);
        if (button_zig.button(f, th, id_submit, "Submit").clicked) {
            app.name_touched = true;
            app.age_touched = true;
            if (name_err == null and age_err == null) app.save();
        }
        var buf: [64]u8 = undefined;
        const status = if (app.submitted == 0) "Not submitted" else std.fmt.bufPrint(&buf, "Saved {s}, {d}", .{ app.saved_name[0..app.saved_name_len], app.saved_age }) catch "?";
        _ = label_zig.label(f, th, status);
        f.close();
    }

    /// Takes the two fields' values: both have passed their checks.
    fn save(app: *App) void {
        const n = std.mem.trim(u8, app.name.text(), " ");
        @memcpy(app.saved_name[0..n.len], n);
        app.saved_name_len = n.len;
        app.saved_age = std.fmt.parseInt(u8, app.age.text.text(), 10) catch unreachable;
        app.submitted += 1;
    }

    /// A field's error line, shown once the field is `touched`. Always one line, empty when
    /// there is nothing to say, so the form does not jump.
    fn errorLine(f: *Frame, th: *const w.Theme, err: ?[]const u8, touched: bool) void {
        const shown = if (touched) err orelse "" else "";
        _ = f.text(shown, .{ .px = th.text_px, .color = error_color });
    }
};

pub fn main(init: std.process.Init) !void {
    var app: App = .{};
    try lcgf_app.run(App, &app, init, .{ .title = "Form" });
}

const testing = std.testing;
const replay = lcgf_app.replay;

test "check: what a name and an age must be" {
    try testing.expectEqualStrings("Name is required", checkName("  ").?);
    try testing.expectEqualStrings("Name needs at least 2 letters", checkName("A").?);
    try testing.expectEqual(null, checkName("Ada"));
    try testing.expectEqualStrings("Age must be a whole number", checkAge("4x").?);
    try testing.expectEqualStrings("Age must be 150 or less", checkAge("200").?);
    try testing.expectEqual(null, checkAge("36"));
}

test "form: an invalid Submit shows errors and saves nothing; fixed fields submit" {
    var app: App = .{};
    var s = try replay.run(&app, "frame\nviewport 800 600\n");
    const name = replay.center(s.rect(id_name));
    const age = replay.center(s.rect(id_age));
    const submit = replay.center(s.rect(id_submit));

    var rec: [1024]u8 = undefined;
    var wr = std.Io.Writer.fixed(&rec);
    try wr.writeAll("frame\nviewport 800 600\n");
    const click = "frame\npointer {d} {d}\nframe\nbuttons left\nframe\nbuttons\n";
    // Type "A" as the name and "abc" as the age, then Submit: the name is invalid, and the
    // number field gives its value back for text that is not a number.
    try wr.print(click ++ "frame\ntext A\n", .{ name[0], name[1] });
    try wr.print(click ++ "frame\ntext abc\n", .{ age[0], age[1] });
    try wr.print(click, .{ submit[0], submit[1] });
    app = .{};
    s = try replay.run(&app, wr.buffered());
    try testing.expectEqual(@as(u32, 0), app.submitted);
    try testing.expectEqualStrings("A", app.name.text());
    try testing.expectEqualStrings("0", app.age.text.text());
    // The name's error message is drawn: the frame has its text run in the error colour.
    var errors: u32 = 0;
    const tx = s.out.?.texts;
    for (0..tx.len) |i| errors += @intFromBool(tx.c.color[i] == @as(u32, @bitCast(error_color)) and tx.c.bytes[i] != 0);
    try testing.expectEqual(@as(u32, 1), errors);

    // A fresh form: type "Ada" in two runs and "36", Submit: saved.
    wr = std.Io.Writer.fixed(&rec);
    try wr.writeAll("frame\nviewport 800 600\n");
    try wr.print(click ++ "frame\ntext A\nframe\ntext da\n", .{ name[0], name[1] });
    try wr.print(click ++ "frame\ntext 36\n", .{ age[0], age[1] });
    try wr.print(click ++ "frame\n", .{ submit[0], submit[1] });
    app = .{};
    s = try replay.run(&app, wr.buffered());
    try testing.expectEqual(@as(u32, 1), app.submitted);
    try testing.expectEqualStrings("Ada", app.saved_name[0..app.saved_name_len]);
    try testing.expectEqual(@as(u8, 36), app.saved_age);
}
