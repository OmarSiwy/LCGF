//! The Wayland shell: a window on a Wayland compositor, speaking the wire protocol over the
//! socket itself (src/shell/wayland/wire.zig), so no libwayland is linked or loaded. It meets
//! the contract of src/shell/iface.zig: `poll` drains the socket without blocking and turns
//! what arrived into `Events`, `present` draws the frame with the software back end into shared
//! memory (`wl_shm`) and commits it, `wait` sleeps in poll(2) on the socket and an eventfd, and
//! `wake` writes that eventfd.
//!
//! Start-up is event-driven, so no call blocks on the compositor: `init` asks for the globals
//! and a `sync`; when the sync is done the needed globals are bound and the toplevel is created
//! and committed without a buffer; the first `xdg_surface.configure` makes the window ready
//! (`configured`) and `present` draws from then on. `connect` is the blocking shortcut for a
//! program: it waits until that first configure.
//!
//! Lessons from Zed's GPUI on Wayland (README, commit af8ea0d): ack every configure before the
//! next commit, never attach a buffer before the first configure, and answer `xdg_wm_base.ping`
//! or the compositor marks the window unresponsive.
//!
//! One connection holds several windows (`windows`, toplevels and popups): the contract's
//! calls act on the main window, slot 0, and `pollWindows`, `applyWindow` and
//! `presentWindow` on any; `presentWith` and `presentWindowWith` draw with the caller's glyphs and
//! images.
//!
//! Linux only (sockets, memfd, eventfd). Built as its own module over `lcgf` (`zig build
//! wayland`), not exported from src/lcgf.zig, like the GL ES back end.

const std = @import("std");
const builtin = @import("builtin");
const lcgf = @import("lcgf");
pub const wire = @import("wire.zig");
const Seat = @import("input.zig").Seat;
const Data = @import("data.zig").Data;
const Ime = @import("ime.zig").Ime;
const linux = std.os.linux;
const iface = lcgf.shell_iface;
const Events = iface.Events;
const context = lcgf.context;
const Platform = context.Platform;
const Output = context.Output;
const Pace = lcgf.scheduler.Pace;
const Input = lcgf.input.Input;
const Quad = lcgf.draw_list.Quad;
const font = lcgf.render_sw_font;
const render_iface = lcgf.render_iface;
const sw = lcgf.render_sw;
const Color = lcgf.types.Color;

/// Object ids the client allocates are below this; the compositor's start at 0xff000000.
pub const max_objects = 256;

/// What each client object id is, so an event can be routed by its target id.
pub const Kind = enum(u8) {
    free,
    /// Destroyed by the client; its id is reusable once the compositor sends `delete_id`.
    dead,
    display,
    registry,
    /// The start-up `wl_display.sync`.
    sync,
    frame,
    compositor,
    shm,
    shm_pool,
    buffer,
    wm_base,
    surface,
    xdg_surface,
    toplevel,
    popup,
    positioner,
    seat,
    pointer,
    keyboard,
    touch,
    viewporter,
    viewport,
    fractional_manager,
    fractional_scale,
    output,
    cursor_manager,
    cursor_device,
    data_manager,
    data_device,
    data_source,
    text_input_manager,
    text_input,
    decoration_manager,
    decoration,
    /// zwp_linux_dmabuf_v1 and its buffer params (`shareDmabuf`).
    dmabuf,
    dmabuf_params,
};

/// Interfaces bound from the registry, with the highest version this client speaks.
const Global = enum { wl_compositor, wl_shm, xdg_wm_base, wl_seat, wp_viewporter, wp_fractional_scale_manager_v1, wp_cursor_shape_manager_v1, wl_data_device_manager, zwp_text_input_manager_v3, zxdg_decoration_manager_v1, zwp_linux_dmabuf_v1 };
const global_versions = std.enums.EnumArray(Global, u32).init(.{
    .wl_compositor = 6,
    .wl_shm = 1,
    .xdg_wm_base = 2,
    .wl_seat = 8,
    .wp_viewporter = 1,
    .wp_fractional_scale_manager_v1 = 1,
    .wp_cursor_shape_manager_v1 = 1,
    .wl_data_device_manager = 3,
    .zwp_text_input_manager_v3 = 1,
    .zxdg_decoration_manager_v1 = 1,
    // Version 3 lists its formats and modifiers as events; later ones as feedback objects.
    .zwp_linux_dmabuf_v1 = 3,
});
const global_kinds = std.enums.EnumArray(Global, Kind).init(.{
    .wl_compositor = .compositor,
    .wl_shm = .shm,
    .xdg_wm_base = .wm_base,
    .wl_seat = .seat,
    .wp_viewporter = .viewporter,
    .wp_fractional_scale_manager_v1 = .fractional_manager,
    .wp_cursor_shape_manager_v1 = .cursor_manager,
    .wl_data_device_manager = .data_manager,
    .zwp_text_input_manager_v3 = .text_input_manager,
    .zxdg_decoration_manager_v1 = .decoration_manager,
    .zwp_linux_dmabuf_v1 = .dmabuf,
});

/// Cursor-shape-v1 enum values; `hidden` uses wl_pointer.set_cursor(null), not shape 0.
const cursor_shapes = std.enums.EnumArray(context.Cursor, u32).init(.{
    .arrow = 1,
    .pointer = 4,
    .text = 9,
    .grab = 16,
    .resize_h = 26,
    .resize_v = 27,
    .crosshair = 8,
    .move = 13,
    .grabbing = 17,
    .resize_nwse = 29,
    .resize_nesw = 28,
    .resize_n = 19,
    .resize_e = 18,
    .resize_s = 22,
    .resize_w = 25,
    .resize_ne = 20,
    .resize_nw = 21,
    .resize_se = 23,
    .resize_sw = 24,
    .not_allowed = 15,
    .no_drop = 14,
    .progress = 5,
    .wait = 6,
    .help = 3,
    .copy = 12,
    .alias = 11,
    .context_menu = 2,
    .cell = 7,
    .vertical_text = 10,
    .zoom_in = 33,
    .zoom_out = 34,
    .all_scroll = 32,
    .col_resize = 30,
    .row_resize = 31,
    .hidden = 0,
});

/// Opcodes used, from wayland.xml and xdg-shell.xml.
const op = struct {
    const display_sync = 0;
    const display_get_registry = 1;
    const registry_bind = 0;
    const compositor_create_surface = 0;
    const shm_create_pool = 0;
    const pool_create_buffer = 0;
    const pool_destroy = 1;
    const buffer_destroy = 0;
    const surface_destroy = 0;
    const surface_attach = 1;
    const surface_frame = 3;
    const surface_commit = 6;
    const surface_set_buffer_scale = 8;
    const surface_damage_buffer = 9;
    const viewporter_get_viewport = 1;
    const viewport_destroy = 0;
    const viewport_set_destination = 2;
    const fractional_destroy = 0;
    const fractional_get_fractional_scale = 1;
    const cursor_manager_get_pointer = 1;
    const cursor_device_set_shape = 1;
    const wm_base_create_positioner = 1;
    const wm_base_get_xdg_surface = 2;
    const wm_base_pong = 3;
    const positioner_destroy = 0;
    const positioner_set_size = 1;
    const positioner_set_anchor_rect = 2;
    const positioner_set_anchor = 3;
    const positioner_set_gravity = 4;
    const positioner_set_constraint_adjustment = 5;
    const xdg_surface_destroy = 0;
    const xdg_surface_get_toplevel = 1;
    const xdg_surface_get_popup = 2;
    const xdg_surface_ack_configure = 4;
    const toplevel_destroy = 0;
    const toplevel_set_title = 2;
    const toplevel_set_app_id = 3;
    const toplevel_move = 5;
    const toplevel_resize = 6;
    const decoration_manager_get_toplevel_decoration = 1;
    const decoration_destroy = 0;
    const decoration_set_mode = 1;
    const popup_destroy = 0;
    const popup_grab = 1;
    const seat_get_pointer = 0;
    const seat_get_keyboard = 1;
    const seat_get_touch = 2;
    const dmabuf_create_params = 1;
    const params_destroy = 0;
    const params_add = 1;
    const params_create_immed = 3;
};

/// DRM_FORMAT_XRGB8888 ('XR24'): the format of a shared GPU buffer (`shareDmabuf`).
pub const drm_xrgb8888: u32 = 0x34325258;

/// `wl_shm` format: 32-bit ARGB, premultiplied, as one little-endian word: `sw`'s `.bgra8`.
const argb8888 = 0;

/// Windows one connection can hold, toplevels and popups together.
pub const max_windows = 8;

/// One surface with an xdg role: a toplevel or a popup. Its fields are the compositor's view
/// of it; the host reads `configured`, `closed`, `size` and `scale`.
pub const Window = struct {
    /// The slot holds a window (until `closeWindow`).
    open: bool = false,
    surface: u32 = 0,
    xdg_surface: u32 = 0,
    /// The xdg_toplevel or xdg_popup.
    role: u32 = 0,
    popup: bool = false,
    /// Set when the compositor scales fractionally (wp_viewporter and wp_fractional_scale_v1).
    viewport: u32 = 0,
    fractional: u32 = 0,
    /// The compositor sends wl_surface.preferred_buffer_scale, so outputs are not consulted.
    preferred: bool = false,
    /// Outputs (`Wayland.outputs` rows) the surface is on, one bit each.
    on: u8 = 0,
    /// The first configure arrived: `present` may attach buffers.
    configured: bool = false,
    /// The compositor closed it (toplevel close, popup_done).
    closed: bool = false,
    title: context.Title = .{},
    /// Size from the last role configure not yet acked; 0 lets the client choose.
    pending: [2]i32 = .{ 0, 0 },
    /// Size in logical pixels.
    size: [2]f32 = .{ 0, 0 },
    /// A popup's position relative to its parent, logical pixels, from its configure.
    at: [2]i32 = .{ 0, 0 },
    /// Physical pixels per logical pixel.
    scale: f32 = 1,
    shm: Shm = .{},
    /// A frame was committed and its frame callback (`frame`) has not come yet.
    frame: u32 = 0,
    /// Held input of this window, carried from poll to poll.
    in: Input = .{},
    /// zxdg_toplevel_decoration_v1, when the compositor has the decoration protocol.
    decoration: u32 = 0,
    /// The compositor draws the title bar and borders. False (no decoration protocol, or the
    /// compositor said client_side, as GNOME does): the application draws its own and calls
    /// `Wayland.move` and `Wayland.resize` from them.
    server_decorations: bool = false,
};

/// How a popup sits next to the rectangle it belongs to (xdg_positioner): below it, growing
/// right, slid or flipped by the compositor to stay on screen.
pub const PopupOptions = struct {
    /// The parent window's slot.
    parent: u32,
    /// What the popup is for (a menu button, a combo box), in the parent's logical pixels.
    anchor: lcgf.types.Rect,
    size: [2]f32,
    /// Take the seat's input until the popup closes (a menu). Needs a recent input event.
    grab: bool = false,
    /// How the compositor may move it to keep it on screen (xdg_positioner
    /// constraint_adjustment): slide along x and y, flip above the anchor.
    adjust: u32 = slide_x | slide_y | flip_y,

    pub const slide_x = 1;
    pub const slide_y = 2;
    pub const flip_x = 4;
    pub const flip_y = 8;
};

// tidy: allow(bool-heavy-struct) one connection a program, its flags read where they are set
pub const Wayland = struct {
    conn: wire.Conn,
    kinds: [max_objects]Kind = @splat(.free),
    /// Bound globals by interface; 0 when the compositor has none.
    globals: std.enums.EnumArray(Global, u32) = .initFill(0),
    registry: u32 = 0,
    sync: u32 = 0,
    /// Slot 0 is the main window, created at start-up; `openWindow` and `openPopup` add more.
    windows: [max_windows]Window = @splat(.{}),
    outputs: [8]struct { id: u32, scale: i32 = 1 } = undefined,
    nout: u32 = 0,
    /// The connection failed (`err`).
    closed: bool = false,
    err: ?Error = null,
    seat: Seat = .{},
    /// Clipboard (data.zig).
    data: Data = .{},
    /// Input method (ime.zig).
    ime: Ime = .{},
    /// The cursor last set, and the pointer enter it was set for.
    cursor: context.Cursor = .arrow,
    cursor_serial: u32 = 0,
    cursor_device: u32 = 0,
    /// A reusable visible arrow for restoring from hidden on compositors without cursor-shape.
    cursor_fallback: Window = .{},
    /// Clock of `Input.time`: `init` is time 0.
    t0: linux.timespec,
    /// Wakes `wait` from another thread (`wake`).
    wake_fd: i32,
    woken: std.atomic.Value(bool) = .init(false),
    options: Options,
    gfx: sw.Setup = .{},
    /// `present`'s glyph quads, in the bundled font. `presentWith` takes the caller's.
    glyphs: Buffers,
    /// What `present` clears to before drawing.
    background: Color = .rgb(0, 0, 0),
    polls: u32 = 0,
    presents: u32 = 0,
    /// Frames `present` could not show because the compositor still held both buffers.
    dropped: u32 = 0,
    /// The host builds another frame at once: `present` draws into the store and shows nothing,
    /// and the next `present` shows both.
    hold: bool = false,
    /// Seconds the last frame took from its `poll` to its last pixel (`ready`).
    took: f64 = 0,
    /// The compositor takes XRGB8888 dma-bufs of the LINEAR modifier (`shareDmabuf`).
    dmabuf_linear: bool = false,
    /// Shared buffers (`shareDmabuf`) the compositor holds: attached and not released.
    held: [8]u32 = @splat(0),

    pub const Error = error{ Disconnected, Protocol, MissingGlobal, OutOfIds, OutOfMemory };

    pub const Options = struct {
        title: []const u8 = "lcgf",
        app_id: []const u8 = "lcgf",
        /// Logical size until the compositor picks one.
        size: [2]f32 = .{ 800, 600 },
    };

    /// Caller-owned storage for drawing text: one quad per byte of text in a frame, and one
    /// `first` and `count` row per text run (as src/shell/headless.zig).
    pub const Buffers = struct {
        glyphs: []Quad,
        first: []u32,
        count: []u32,
    };

    /// A shell on the connected socket `fd` (`wire.connect`), which it then owns. Sends the
    /// start-up requests; the window appears through the events `poll` handles.
    pub fn init(fd: i32, options: Options, buf: Buffers) Wayland {
        var w: Wayland = .{
            .conn = .{ .fd = fd },
            .options = options,
            .glyphs = buf,
            .t0 = monotonic(),
            .wake_fd = @intCast(@as(isize, @bitCast(linux.eventfd(0, linux.EFD.CLOEXEC | linux.EFD.NONBLOCK)))),
        };
        w.kinds[1] = .display;
        w.registry = w.new(.registry);
        w.request(1, op.display_get_registry, .{w.registry});
        w.sync = w.new(.sync);
        w.request(1, op.display_sync, .{w.sync});
        w.flush();
        return w;
    }

    /// `init`, then poll and wait until the window is configured (or fails). For a program
    /// that has nothing else to do meanwhile.
    pub fn connect(fd: i32, options: Options, buf: Buffers) Error!Wayland {
        var w = init(fd, options, buf);
        while (!w.windows[0].configured and !w.closed) {
            w.dispatch();
            if (!w.windows[0].configured and !w.closed) _ = w.sleep(-1);
        }
        if (w.err) |e| return e;
        return w;
    }

    pub fn deinit(w: *Wayland) void {
        for (&w.windows) |*win| win.shm.unmap();
        w.cursor_fallback.shm.unmap();
        w.data.deinit();
        w.conn.close();
        _ = linux.close(w.wake_fd);
    }

    /// The main window (slot 0).
    pub fn main(w: *Wayland) *Window {
        return &w.windows[0];
    }

    /// The contract's poll, for the main window: drains the socket into `ev`. False once the
    /// main window is closed or the connection failed. With more than one window, use
    /// `pollWindows`, which hands every window its share of one round of events.
    pub fn poll(w: *Wayland, ev: *Events) bool {
        return w.pollWindows((ev)[0..1]) and !w.windows[0].closed;
    }

    /// The user's request to close the main window taken back: false when there was none, or the
    /// connection failed.
    pub fn keepOpen(w: *Wayland) bool {
        const asked = w.windows[0].closed and !w.closed;
        w.windows[0].closed = false;
        return asked;
    }

    /// Drains the socket and fills `evs[k]` for window slot `k`. The pointer's events go to the
    /// window it is over, the keyboard's (and typed, pasted and composed text) to the one with
    /// keyboard focus, the fingers to the one the last finger went down on; a device with no
    /// focus reports to the main window. Events that arrived during a `wait` count toward this
    /// poll: per-poll input is cleared after it is handed out. False once the connection
    /// failed or every window is closed.
    pub fn pollWindows(w: *Wayland, evs: []Events) bool {
        w.dispatch();
        w.data.bind(w);
        w.ime.bind(w);
        w.data.readPaste(w);
        w.data.readDrag();
        const t = w.clock();
        w.seat.repeat(t);
        w.flush();
        _ = w.woken.swap(false, .acquire);
        w.drainWake();
        w.polls += 1;
        const s = &w.seat;
        s.step();
        for (evs, w.windows[0..evs.len]) |*ev, *win| {
            const in = &win.in;
            in.viewport = win.size;
            in.scale = win.scale;
            in.dt = @floatCast(t - in.time);
            in.time = t;
            const at = win.surface;
            s.fill(in, .{ .pointer = w.owns(s.pointer_focus, at), .keyboard = w.owns(s.key_focus, at), .touch = w.owns(s.touch_focus, at) });
            ev.in = in.*;
            ev.composition = if (w.owns(w.ime.focus, at)) w.ime.composition() else .{};
            ev.files = w.data.files(at);
        }
        s.begin();
        w.data.endPoll(w);
        w.flush();
        var any = false;
        for (w.windows) |win| any = any or (win.open and !win.closed);
        return !w.closed and any;
    }

    /// Whether events focused on `focus` (a surface, 0 for none) belong to `surface`.
    fn owns(w: *const Wayland, focus: u32, surface: u32) bool {
        return focus == surface or (focus == 0 and surface == w.windows[0].surface);
    }

    /// Seconds since `init`.
    pub fn clock(w: *const Wayland) f64 {
        return elapsed(w.t0, monotonic());
    }

    /// The contract's apply, for the main window.
    pub fn apply(w: *Wayland, p: *const Platform) void {
        w.applyWindow(0, p);
    }

    /// Applies window `k`'s frame effects. The cursor (wp_cursor_shape_v1) is set while the
    /// pointer is over that window, and again after each enter, since a shape only holds until
    /// the pointer leaves; the input method follows the window with its focus.
    pub fn applyWindow(w: *Wayland, k: u32, p: *const Platform) void {
        const s = &w.seat;
        const surface = w.windows[k].surface;
        // A popup has no title of its own.
        const win = &w.windows[k];
        if (!win.popup and win.role != 0) if (win.title.next(p.title)) |title| {
            w.request(win.role, op.toplevel_set_title, .{title});
        };
        if (w.cursor_device == 0 and s.pointer != 0 and w.globals.get(.wp_cursor_shape_manager_v1) != 0) {
            w.cursor_device = w.new(.cursor_device);
            w.request(w.globals.get(.wp_cursor_shape_manager_v1), op.cursor_manager_get_pointer, .{ w.cursor_device, s.pointer });
        }
        if (s.pointer_focus != 0 and s.pointer_focus == surface and (p.cursor != w.cursor or s.enter_serial != w.cursor_serial)) {
            if (p.cursor == .hidden and s.pointer != 0) {
                w.request(s.pointer, 0, .{ s.enter_serial, @as(u32, 0), @as(i32, 0), @as(i32, 0) });
            } else if (w.cursor_device != 0) {
                w.request(w.cursor_device, op.cursor_device_set_shape, .{ s.enter_serial, cursor_shapes.get(p.cursor) });
            } else {
                w.restoreCursor(s.enter_serial) catch |err| return w.fail(err);
            }
            w.cursor = p.cursor;
            w.cursor_serial = s.enter_serial;
        }
        w.data.set(w, p.clipboard);
        // A paste's text arrives as typed text in a later poll; nothing when there is none.
        if (p.paste) _ = w.data.paste(w);
        if (w.ime.focus == surface) w.ime.apply(w, p);
        w.flush();
    }

    /// The contract's present, for the main window.
    pub fn present(w: *Wayland, out: *const Output) void {
        w.presentWindow(0, out);
    }

    /// `presentWindowWith` for the main window.
    pub fn presentWith(
        w: *Wayland,
        out: *const Output,
        glyphs: render_iface.Glyphs,
        images: []const sw.Image,
    ) void {
        w.presentWindowWith(0, out, glyphs, images);
    }

    /// `presentWindowWith`, the text in the bundled font (`render_sw_font`): for a host with no
    /// glyphs or images of its own.
    pub fn presentWindow(w: *Wayland, k: u32, out: *const Output) void {
        const g = w.glyphs;
        w.presentWindowWith(
            k,
            out,
            font.glyphs(out.draw, g.glyphs, g.first, g.count),
            &font.images,
        );
    }

    /// Draws window `k`'s frame into a free shared-memory buffer and commits it. Before the
    /// window's first configure there is nothing to draw into yet, so the frame is skipped.
    /// Text runs draw `glyphs`; quads sample `images`, indexed by `types.Texture`
    /// (`Style.texture`), row 0 the white texture. Both are the caller's and are read only
    /// during the call; every texture the frame names must be a row of `images`.
    pub fn presentWindowWith(
        w: *Wayland,
        k: u32,
        out: *const Output,
        glyphs: render_iface.Glyphs,
        images: []const sw.Image,
    ) void {
        std.debug.assert(images.len > @backingInt(glyphs.texture));
        const win = &w.windows[k];
        if (!win.configured or win.closed or w.closed) return;
        const px = physical(win.size, win.scale);
        if (px[0] != win.shm.width or px[1] != win.shm.height) w.resizeBuffers(win, px) catch |e| return w.fail(e);
        // A frame that redraws only its damage (`Context.trackDamage`) goes over the last frame:
        // the store holds it, whether or not a buffer was free to show it.
        var store = win.shm.framebuffer(Shm.store);
        w.gfx.gfx.images = images;
        w.gfx.draw(&store, out.draw, glyphs, w.background, win.scale);
        const r = lcgf.damage.Region.scissor(out.draw.damage.bounds(), px, win.scale);
        win.shm.drew(.{ r[0], r[1], r[0] + r[2], r[1] + r[3] });
        w.took = w.clock() - win.in.time;
        if (w.hold) return;
        const u = win.shm.unshown;
        if (u[0] >= u[2] or u[1] >= u[3]) return w.tick(k);
        // The compositor holds both buffers: the frame waits in the store for a release.
        win.shm.pending = !w.show(win);
        w.dropped += @intFromBool(win.shm.pending);
    }

    /// Asks when window `k`'s next frame is due and shows nothing new: the frame changed no
    /// pixel. The compositor draws nothing for it, and `ready` still paces the host.
    pub fn tick(w: *Wayland, k: u32) void {
        const win = &w.windows[k];
        if (!win.configured or win.closed or w.closed or win.frame != 0) return;
        win.frame = w.new(.frame);
        w.request(win.surface, op.surface_frame, .{win.frame});
        w.request(win.surface, op.surface_commit, .{});
        w.flush();
    }

    /// Waits until the display has shown the last frame (its frame callback), at most
    /// `display_limit` seconds for a window that is hidden: before `poll`, so that a frame is
    /// built once a refresh, from input as new as the display can show, however fast the
    /// pointer reports. At once while no frame is on its way, and after one that took longer than
    /// a refresh, which is not to wait for the next as well.
    pub fn ready(w: *Wayland) void {
        if (!w.framePending() or w.took > slow_frame) return;
        const until = w.clock() + display_limit;
        w.settle(0);
        while (w.framePending() and !w.closed) {
            const left = until - w.clock();
            if (!(left > 0)) return;
            w.settle(@intFromFloat(@ceil(left * 1000)));
        }
    }

    /// Commits the store's picture in a buffer the compositor does not hold, after copying in
    /// the rows that buffer lacks. False, and nothing sent, when it holds both.
    fn show(w: *Wayland, win: *Window) bool {
        const s = &win.shm;
        std.debug.assert(s.map.len == s.one * 3);
        std.debug.assert(s.width > 0);
        const slot = for (0..2) |b| {
            if (!s.busy[b]) break b;
        } else return false;
        var fb = s.framebuffer(slot);
        const rows = s.stale[slot];
        if (rows[0] < rows[1]) {
            const from = @min(rows[0], fb.height) * fb.stride;
            const to = @min(rows[1], fb.height) * fb.stride;
            @memcpy(fb.pixels[from..to], s.framebuffer(Shm.store).pixels[from..to]);
        }
        s.stale[slot] = Shm.none;
        const d = s.unshown;
        s.unshown = .{ std.math.maxInt(u32), std.math.maxInt(u32), 0, 0 };
        s.busy[slot] = true;
        w.request(win.surface, op.surface_attach, .{ s.buffers[slot], @as(i32, 0), @as(i32, 0) });
        // Fractional scale draws `px` pixels and has the compositor show them at the logical
        // size; the integer fallback (wl_surface.preferred_buffer_scale) tells it the factor.
        if (win.viewport != 0) {
            w.request(win.viewport, op.viewport_set_destination, .{ @as(i32, @intFromFloat(win.size[0])), @as(i32, @intFromFloat(win.size[1])) });
        } else {
            w.request(win.surface, op.surface_set_buffer_scale, .{@as(i32, @intFromFloat(win.scale))});
        }
        const x0 = @min(d[0], s.width);
        const y0 = @min(d[1], s.height);
        const dw = @min(d[2], s.width) -| x0;
        const dh = @min(d[3], s.height) -| y0;
        w.request(win.surface, op.surface_damage_buffer, .{
            @as(i32, @intCast(x0)), @as(i32, @intCast(y0)), @as(i32, @intCast(dw)), @as(i32, @intCast(dh)),
        });
        // Ask when this frame is shown: `wait` paces animations to it.
        if (win.frame == 0) {
            win.frame = w.new(.frame);
            w.request(win.surface, op.surface_frame, .{win.frame});
        }
        w.request(win.surface, op.surface_commit, .{});
        w.flush();
        w.presents += 1;
        return true;
    }

    /// A wl_buffer over plane `p` of a dma-buf of `size` pixels, XRGB8888 and LINEAR: the
    /// compositor reads the GPU's image with no copy. `p.fd` stays the caller's (a duplicate
    /// is sent). Needs `dmabuf_linear`; 0 when the connection failed.
    pub fn shareDmabuf(w: *Wayland, p: Plane, size: [2]u32) u32 {
        std.debug.assert(w.dmabuf_linear);
        std.debug.assert(size[0] > 0);
        std.debug.assert(size[1] > 0);
        const dup = linux.dup(p.fd);
        if (linux.errno(dup) != .SUCCESS) {
            w.fail(error.OutOfMemory);
            return 0;
        }
        const params = w.new(.dmabuf_params);
        w.request(w.globals.get(.zwp_linux_dmabuf_v1), op.dmabuf_create_params, .{params});
        const zero: u32 = 0;
        const plane = wire.Fd{ .fd = @intCast(dup) };
        w.request(params, op.params_add, .{ plane, zero, p.offset, p.stride, zero, zero });
        const buffer = w.new(.buffer);
        const width: i32 = @intCast(size[0]);
        const height: i32 = @intCast(size[1]);
        w.request(params, op.params_create_immed, .{ buffer, width, height, drm_xrgb8888, zero });
        w.destroy(params, op.params_destroy);
        w.flush();
        return buffer;
    }

    /// One plane of a dma-buf: its descriptor, where the pixels start and a row's bytes.
    pub const Plane = struct { fd: i32, offset: u32, stride: u32 };

    /// Whether the compositor still holds shared buffer `buffer` (attached, not released).
    pub fn holds(w: *const Wayland, buffer: u32) bool {
        return std.mem.indexOfScalar(u32, &w.held, buffer) != null;
    }

    /// Destroys a shared buffer (`shareDmabuf`); the compositor keeps showing it until the
    /// next commit.
    pub fn dropBuffer(w: *Wayland, buffer: u32) void {
        for (&w.held) |*h| h.* = if (h.* == buffer) 0 else h.*;
        w.destroy(buffer, op.buffer_destroy);
    }

    /// Attaches shared buffer `buffer` of `px` pixels to window `k`, damages `rects` (buffer
    /// pixels: x, y, width, height), asks for a frame callback and commits. Skipped before the
    /// window's first configure, as `present` is.
    pub fn commitBuffer(w: *Wayland, k: u32, buffer: u32, px: [2]u32, rects: []const [4]u32) void {
        const win = &w.windows[k];
        if (!win.configured or win.closed or w.closed) return;
        std.debug.assert(px[0] > 0);
        for (&w.held) |*h| if (h.* == 0) {
            h.* = buffer;
            break;
        };
        w.request(win.surface, op.surface_attach, .{ buffer, @as(i32, 0), @as(i32, 0) });
        if (win.viewport != 0) {
            const size: [2]i32 = .{ @intFromFloat(win.size[0]), @intFromFloat(win.size[1]) };
            w.request(win.viewport, op.viewport_set_destination, .{ size[0], size[1] });
        } else {
            const scale: i32 = @intFromFloat(win.scale);
            w.request(win.surface, op.surface_set_buffer_scale, .{scale});
        }
        for (rects) |r| {
            const box: [4]i32 = .{ @intCast(r[0]), @intCast(r[1]), @intCast(r[2]), @intCast(r[3]) };
            w.request(win.surface, op.surface_damage_buffer, .{ box[0], box[1], box[2], box[3] });
        }
        if (win.frame == 0) {
            win.frame = w.new(.frame);
            w.request(win.surface, op.surface_frame, .{win.frame});
        }
        w.request(win.surface, op.surface_commit, .{});
        w.flush();
        w.presents += 1;
    }

    /// Sleeps up to `ms` for the compositor to send something, then handles what it sent: for
    /// a host that waits on a frame callback or a release (`framePending`, `holds`) outside
    /// `wait`. Nothing is handled before the sleep (what the host waits for would be slept
    /// past), so call `settle(0)` before the first check. A `wake` does not end the sleep.
    pub fn settle(w: *Wayland, ms: i32) void {
        if (w.closed) return;
        var fd = [1]linux.pollfd{.{ .fd = w.conn.fd, .events = linux.POLL.IN, .revents = 0 }};
        _ = linux.poll(&fd, 1, ms);
        w.dispatch();
    }

    /// Window `k`'s size in physical pixels: what a buffer for it must be.
    pub fn pixels(w: *const Wayland, k: u32) [2]u32 {
        const win = &w.windows[k];
        return physical(win.size, win.scale);
    }

    /// Opens another toplevel window; its slot, or null when all are taken. It is ready once
    /// `windows[k].configured`.
    pub fn openWindow(w: *Wayland, options: Options) ?u32 {
        const k = w.freeSlot() orelse return null;
        w.createToplevel(k, options);
        w.flush();
        return k;
    }

    /// Opens a popup (a menu, a combo box's list, a tooltip) next to `o.anchor` in window
    /// `o.parent`; its slot, or null when all are taken. The compositor places it and may
    /// close it (`closed`, after popup_done); close popups before their parent, the topmost
    /// first.
    pub fn openPopup(w: *Wayland, o: PopupOptions) ?u32 {
        const parent = &w.windows[o.parent];
        if (!parent.open) return null;
        const k = w.freeSlot() orelse return null;
        const win = w.createSurface(k, o.size);
        const pos = w.new(.positioner);
        const wm = w.globals.get(.xdg_wm_base);
        w.request(wm, op.wm_base_create_positioner, .{pos});
        w.request(pos, op.positioner_set_size, .{ @as(i32, @intFromFloat(o.size[0])), @as(i32, @intFromFloat(o.size[1])) });
        const r = o.anchor;
        w.request(pos, op.positioner_set_anchor_rect, .{ @as(i32, @intFromFloat(r.x0)), @as(i32, @intFromFloat(r.y0)), @as(i32, @intFromFloat(@max(r.w(), 1))), @as(i32, @intFromFloat(@max(r.h(), 1))) });
        w.request(pos, op.positioner_set_anchor, .{@as(u32, 6)}); // bottom_left
        w.request(pos, op.positioner_set_gravity, .{@as(u32, 8)}); // bottom_right
        w.request(pos, op.positioner_set_constraint_adjustment, .{o.adjust});
        win.role = w.new(.popup);
        win.popup = true;
        w.request(win.xdg_surface, op.xdg_surface_get_popup, .{ win.role, parent.xdg_surface, pos });
        w.destroy(pos, op.positioner_destroy);
        if (o.grab) w.request(win.role, op.popup_grab, .{ w.globals.get(.wl_seat), w.seat.serial });
        w.request(win.surface, op.surface_commit, .{});
        w.flush();
        return k;
    }

    /// Destroys window `k` and frees its slot.
    pub fn closeWindow(w: *Wayland, k: u32) void {
        const win = &w.windows[k];
        if (!win.open) return;
        // The decoration goes first: destroying its toplevel first is a protocol error.
        if (win.decoration != 0) w.destroy(win.decoration, op.decoration_destroy);
        w.destroy(win.role, if (win.popup) op.popup_destroy else op.toplevel_destroy);
        w.destroy(win.xdg_surface, op.xdg_surface_destroy);
        if (win.viewport != 0) w.destroy(win.viewport, op.viewport_destroy);
        if (win.fractional != 0) w.destroy(win.fractional, op.fractional_destroy);
        for (win.shm.buffers) |b| if (b != 0) w.destroy(b, op.buffer_destroy);
        if (win.shm.pool != 0) w.destroy(win.shm.pool, op.pool_destroy);
        w.destroy(win.surface, op.surface_destroy);
        win.shm.unmap();
        win.* = .{};
        w.flush();
    }

    /// Starts an interactive move of toplevel `k`, for a title bar the application draws:
    /// call it on the press that starts the drag.
    pub fn move(w: *Wayland, k: u32) void {
        const win = &w.windows[k];
        if (!win.open or win.popup) return;
        w.request(win.role, op.toplevel_move, .{ w.globals.get(.wl_seat), w.seat.serial });
        w.flush();
    }

    /// Edges of an interactive resize (xdg_toplevel.resize_edge), combined with `|`.
    pub const Edge = struct {
        pub const top = 1;
        pub const bottom = 2;
        pub const left = 4;
        pub const right = 8;
    };

    /// Starts an interactive resize of toplevel `k` from `edges` (`Edge`), for borders the
    /// application draws: call it on the press that starts the drag.
    pub fn resize(w: *Wayland, k: u32, edges: u32) void {
        const win = &w.windows[k];
        if (!win.open or win.popup) return;
        w.request(win.role, op.toplevel_resize, .{ w.globals.get(.wl_seat), w.seat.serial, edges });
        w.flush();
    }

    fn freeSlot(w: *const Wayland) ?u32 {
        if (w.closed or !w.windows[0].open) return null;
        for (w.windows, 0..) |win, k| if (!win.open) return @intCast(k);
        return null;
    }

    /// Sleeps until the compositor sends something, `wake` is called, `seconds` pass, or the
    /// held key is due to repeat. With `pace == .display` it sleeps until the compositor's frame
    /// callback says the last frame was shown instead (the display's refresh), at most
    /// `display_limit` seconds, in case the window is hidden and no callback comes.
    pub fn wait(w: *Wayland, seconds: f32, pace: Pace) void {
        w.flush();
        if (w.seat.clicks.behind) return;
        const start = w.clock();
        const display = pace == .display and w.framePending();
        const limit: f64 = if (display) @max(seconds, display_limit) else seconds;
        const until = @min(start + limit, w.seat.repeat_at);
        while (!w.closed and !w.woken.load(.acquire)) {
            const left = until - w.clock();
            if (!(left > 0)) return;
            const ms: i32 = if (left > 1e6) -1 else @intFromFloat(@ceil(left * 1000));
            if (!w.sleep(ms)) return; // timed out
            if (!display) return;
            // Pacing: handle what came (input waits for the next poll), stop when the frame is.
            w.dispatch();
            if (!w.framePending()) return;
        }
    }

    /// A refresh at 60 Hz, seconds: what a frame may take (`took`) for `ready` to pace the next.
    const slow_frame = 1.0 / 60.0;

    /// The longest a `.display` wait blocks for a frame callback.
    pub const display_limit = 0.1;

    /// Some window committed a frame that the compositor has not shown yet.
    pub fn framePending(w: *const Wayland) bool {
        for (w.windows) |win| if (win.frame != 0) return true;
        return false;
    }

    /// Thread-safe: ends a `wait` in progress and has the next `poll` report a frame.
    pub fn wake(w: *Wayland) void {
        w.woken.store(true, .release);
        const one: u64 = 1;
        _ = linux.write(w.wake_fd, std.mem.asBytes(&one), 8);
    }

    /// True when something is ready, false on timeout.
    fn sleep(w: *Wayland, ms: i32) bool {
        var fds = [4]linux.pollfd{
            .{ .fd = w.conn.fd, .events = linux.POLL.IN, .revents = 0 },
            .{ .fd = w.wake_fd, .events = linux.POLL.IN, .revents = 0 },
            // A paste in progress (poll ignores -1).
            .{ .fd = w.data.paste_fd, .events = linux.POLL.IN, .revents = 0 },
            // A dragged file list being read.
            .{ .fd = w.data.drag_fd, .events = linux.POLL.IN, .revents = 0 },
        };
        const rc = linux.poll(&fds, fds.len, ms);
        return linux.errno(rc) != .SUCCESS or rc > 0;
    }

    fn drainWake(w: *Wayland) void {
        var v: u64 = 0;
        _ = linux.read(w.wake_fd, std.mem.asBytes(&v), 8);
    }

    /// Reads and handles everything the compositor has sent, then sends what that produced.
    pub fn dispatch(w: *Wayland) void {
        w.seat.now = w.clock();
        while (!w.closed) {
            const more = w.conn.fill() catch |e| return w.fail(if (e == error.Overflow) error.Protocol else error.Disconnected);
            while (w.conn.next()) |m| w.handle(m);
            if (!more) break;
        }
        w.flush();
    }

    /// The window whose `field` is `id`.
    fn windowBy(w: *Wayland, comptime field: []const u8, id: u32) ?*Window {
        for (&w.windows) |*win| if (win.open and @field(win, field) == id) return win;
        return null;
    }

    fn handle(w: *Wayland, m: wire.Msg) void {
        var a = m.args();
        // Objects the compositor created (from 0xff000000) are data offers.
        if (m.id >= max_objects) return w.data.offerEvent(m.id, m.opcode, &a);
        const kind = w.kinds[m.id];
        switch (kind) {
            .display => switch (m.opcode) {
                0 => w.fail(error.Protocol), // error: object, code, message
                1 => { // delete_id
                    const id = a.uint();
                    if (id < max_objects) w.kinds[id] = .free;
                },
                else => {},
            },
            .registry => if (m.opcode == 0) {
                const name = a.uint();
                const interface = a.string();
                const version = a.uint();
                // Every output, for the integer scale of compositors before wl_surface v6.
                if (std.mem.eql(u8, interface, "wl_output") and version >= 2 and w.nout < w.outputs.len) {
                    const id = w.new(.output);
                    w.request(w.registry, op.registry_bind, .{ name, interface, @as(u32, 2), id });
                    w.outputs[w.nout] = .{ .id = id };
                    w.nout += 1;
                    return;
                }
                const g = std.meta.stringToEnum(Global, interface) orelse return;
                const id = w.new(global_kinds.get(g));
                w.request(w.registry, op.registry_bind, .{ name, interface, @min(version, global_versions.get(g)), id });
                w.globals.set(g, id);
            },
            .sync => if (m.opcode == 0) {
                w.kinds[m.id] = .dead;
                inline for (.{ .wl_compositor, .wl_shm, .xdg_wm_base }) |g| {
                    if (w.globals.get(g) == 0) return w.fail(error.MissingGlobal);
                }
                w.createToplevel(0, w.options);
            },
            .wm_base => if (m.opcode == 0) w.request(m.id, op.wm_base_pong, .{a.uint()}),
            .xdg_surface => if (m.opcode == 0) {
                const win = w.windowBy("xdg_surface", m.id) orelse return;
                w.request(m.id, op.xdg_surface_ack_configure, .{a.uint()});
                if (win.pending[0] > 0 and win.pending[1] > 0) win.size = .{ @floatFromInt(win.pending[0]), @floatFromInt(win.pending[1]) };
                win.configured = true;
            },
            .toplevel, .popup => {
                const win = w.windowBy("role", m.id) orelse return;
                switch (m.opcode) {
                    0 => if (kind == .toplevel) { // configure: width, height, states
                        win.pending = .{ a.int(), a.int() };
                    } else { // configure: x, y, width, height
                        win.at = .{ a.int(), a.int() };
                        win.pending = .{ a.int(), a.int() };
                    },
                    1 => win.closed = true, // close, popup_done
                    else => {},
                }
            },
            .buffer => if (m.opcode == 0) { // release
                for (&w.windows) |*win| {
                    for (0..2) |b| win.shm.busy[b] = win.shm.busy[b] and win.shm.buffers[b] != m.id;
                    // A frame drawn while both buffers were held is shown now, not at the next
                    // frame, which may not come (an idle UI).
                    if (win.shm.pending and win.open and !win.closed)
                        win.shm.pending = !w.show(win);
                }
                for (&w.held) |*h| h.* = if (h.* == m.id) 0 else h.*;
            },
            .dmabuf => switch (m.opcode) {
                0 => w.dmabuf_linear = w.dmabuf_linear or a.uint() == drm_xrgb8888, // format
                1 => { // modifier: format, modifier high and low words
                    const format = a.uint();
                    const linear = a.uint() == 0 and a.uint() == 0;
                    w.dmabuf_linear = w.dmabuf_linear or (format == drm_xrgb8888 and linear);
                },
                else => {},
            },
            .seat => if (m.opcode == 0) { // capabilities: pointer 1, keyboard 2, touch 4
                const caps = a.uint();
                const want = [3]struct { u32, *u32, Kind, u16 }{
                    .{ 1, &w.seat.pointer, .pointer, op.seat_get_pointer },
                    .{ 2, &w.seat.keyboard, .keyboard, op.seat_get_keyboard },
                    .{ 4, &w.seat.touch, .touch, op.seat_get_touch },
                };
                // ponytail: a device that goes away keeps its object; release it if a seat
                // that loses and regains devices ever matters.
                for (want) |d| if (caps & d[0] != 0 and d[1].* == 0) {
                    d[1].* = w.new(d[2]);
                    w.request(m.id, d[3], .{d[1].*});
                };
            },
            .pointer => w.seat.pointerEvent(m.opcode, &a),
            .keyboard => w.seat.keyboardEvent(m.opcode, &a, &w.conn),
            .touch => w.seat.touchEvent(m.opcode, &a),
            .surface => {
                const win = w.windowBy("surface", m.id) orelse return;
                switch (m.opcode) {
                    0, 1 => { // enter, leave: output
                        const id = a.uint();
                        for (w.outputs[0..w.nout], 0..) |o, k| {
                            const bit = @as(u8, 1) << @intCast(k);
                            if (o.id == id) win.on = if (m.opcode == 0) win.on | bit else win.on & ~bit;
                        }
                        w.outputScale(win);
                    },
                    2 => { // preferred_buffer_scale: the integer scale, without fractional scaling
                        win.preferred = true;
                        if (win.viewport == 0) win.scale = @floatFromInt(@max(a.int(), 1));
                    },
                    else => {},
                }
            },
            .output => if (m.opcode == 3) { // scale
                const factor = a.int();
                for (w.outputs[0..w.nout]) |*o| o.scale = if (o.id == m.id) @max(factor, 1) else o.scale;
                for (&w.windows) |*win| if (win.open) w.outputScale(win);
            },
            // preferred_scale: the scale times 120.
            .fractional_scale => if (m.opcode == 0) {
                const win = w.windowBy("fractional", m.id) orelse return;
                win.scale = @as(f32, @floatFromInt(@max(a.uint(), 1))) / 120;
            },
            .decoration => if (m.opcode == 0) { // configure: mode
                const mode = a.uint();
                if (w.windowBy("decoration", m.id)) |win| win.server_decorations = mode == 2;
            },
            .data_device => w.data.deviceEvent(w, m.opcode, &a),
            .data_source => w.data.sourceEvent(w, m.opcode, &a),
            .text_input => w.ime.event(w, m.opcode, &a),
            .frame => if (m.opcode == 0) {
                w.kinds[m.id] = .dead;
                if (w.windowBy("frame", m.id)) |win| win.frame = 0;
            },
            else => {},
        }
    }

    /// Without fractional scaling or wl_surface v6: the largest scale of the outputs the
    /// window is on, as before preferred_buffer_scale existed.
    fn outputScale(w: *Wayland, win: *Window) void {
        if (win.viewport != 0 or win.preferred) return;
        var scale: i32 = 1;
        for (w.outputs[0..w.nout], 0..) |o, k| scale = if (win.on & (@as(u8, 1) << @intCast(k)) != 0) @max(scale, o.scale) else scale;
        win.scale = @floatFromInt(scale);
    }

    /// A surface with an xdg_surface in slot `k`, scaled as the compositor prefers.
    fn createSurface(w: *Wayland, k: u32, size: [2]f32) *Window {
        const win = &w.windows[k];
        win.* = .{ .open = true, .size = size };
        win.surface = w.new(.surface);
        w.request(w.globals.get(.wl_compositor), op.compositor_create_surface, .{win.surface});
        win.xdg_surface = w.new(.xdg_surface);
        w.request(w.globals.get(.xdg_wm_base), op.wm_base_get_xdg_surface, .{ win.xdg_surface, win.surface });
        if (w.globals.get(.wp_viewporter) != 0 and w.globals.get(.wp_fractional_scale_manager_v1) != 0) {
            win.viewport = w.new(.viewport);
            w.request(w.globals.get(.wp_viewporter), op.viewporter_get_viewport, .{ win.viewport, win.surface });
            win.fractional = w.new(.fractional_scale);
            w.request(w.globals.get(.wp_fractional_scale_manager_v1), op.fractional_get_fractional_scale, .{ win.fractional, win.surface });
        }
        // A new window on a scaled output starts at that scale, before the compositor says.
        win.scale = if (k > 0) w.windows[0].scale else 1;
        return win;
    }

    /// A toplevel in slot `k`, committed without a buffer: the compositor answers with its
    /// first configure.
    fn createToplevel(w: *Wayland, k: u32, options: Options) void {
        const win = w.createSurface(k, options.size);
        win.role = w.new(.toplevel);
        w.request(win.xdg_surface, op.xdg_surface_get_toplevel, .{win.role});
        w.request(win.role, op.toplevel_set_title, .{options.title});
        w.request(win.role, op.toplevel_set_app_id, .{options.app_id});
        // Ask the compositor to decorate the window; its configure says whether it will.
        if (w.globals.get(.zxdg_decoration_manager_v1) != 0) {
            win.decoration = w.new(.decoration);
            w.request(w.globals.get(.zxdg_decoration_manager_v1), op.decoration_manager_get_toplevel_decoration, .{ win.decoration, win.role });
            w.request(win.decoration, op.decoration_set_mode, .{@as(u32, 2)}); // server_side
        }
        w.request(win.surface, op.surface_commit, .{});
    }

    /// Native named shapes need cursor-shape-v1. Hiding and the visible-arrow fallback
    /// work with the core wl_pointer protocol even when that optional global is absent.
    pub fn supportsCursor(w: *const Wayland, cursor: context.Cursor) bool {
        return cursor == .hidden or cursor == .arrow or w.globals.get(.wp_cursor_shape_manager_v1) != 0;
    }

    fn restoreCursor(w: *Wayland, serial: u32) Error!void {
        const fallback = &w.cursor_fallback;
        if (fallback.surface == 0) {
            fallback.surface = w.new(.surface);
            w.request(w.globals.get(.wl_compositor), op.compositor_create_surface, .{fallback.surface});
            try w.resizeBuffers(fallback, .{ 24, 24 });
            const fb = fallback.shm.framebuffer(0);
            @memset(fb.pixels, 0);
            // A legible black outline/white interior, independent of a theme file service.
            for (0..19) |y| {
                const edge = y / 2;
                for (0..edge + 1) |x| fb.pixels[y * fb.stride + x] = if (x == 0 or x == edge or y == 18) 0xff000000 else 0xffffffff;
            }
            for (12..23) |y| for (5..9) |x| {
                fb.pixels[y * fb.stride + x] = if (x == 5 or x == 8 or y == 22) 0xff000000 else 0xffffffff;
            };
            w.request(fallback.surface, op.surface_attach, .{ fallback.shm.buffers[0], @as(i32, 0), @as(i32, 0) });
            w.request(fallback.surface, op.surface_damage_buffer, .{ @as(i32, 0), @as(i32, 0), @as(i32, 24), @as(i32, 24) });
            w.request(fallback.surface, op.surface_commit, .{});
        }
        w.request(w.seat.pointer, 0, .{ serial, fallback.surface, @as(i32, 0), @as(i32, 0) });
    }

    /// Two buffers of `px` pixels in one new pool, replacing the window's old ones. A buffer
    /// the compositor still holds is destroyed anyway: wl_buffer.destroy is allowed at any
    /// time and the compositor keeps showing its copy until the next commit.
    fn resizeBuffers(w: *Wayland, win: *Window, px: [2]u32) Error!void {
        for (win.shm.buffers) |b| if (b != 0) w.destroy(b, op.buffer_destroy);
        if (win.shm.pool != 0) w.destroy(win.shm.pool, op.pool_destroy);
        win.shm.unmap();
        win.shm = .{};
        const stride: u32 = @intCast(sw.Framebuffer.len(px[0], 1) * 4);
        const one = std.mem.alignForward(usize, @as(usize, stride) * px[1], 64);
        const fd_rc = linux.memfd_create("lcgf-wayland", linux.MFD.CLOEXEC);
        if (linux.errno(fd_rc) != .SUCCESS) return error.OutOfMemory;
        const fd: i32 = @intCast(fd_rc);
        if (linux.errno(linux.ftruncate(fd, @intCast(one * 3))) != .SUCCESS) {
            _ = linux.close(fd);
            return error.OutOfMemory;
        }
        const addr = linux.mmap(null, one * 3, .{ .READ = true, .WRITE = true }, .{ .TYPE = .SHARED }, fd, 0);
        if (linux.errno(addr) != .SUCCESS) {
            _ = linux.close(fd);
            return error.OutOfMemory;
        }
        win.shm = .{ .map = @as([*]align(4096) u8, @ptrFromInt(addr))[0 .. one * 3], .width = px[0], .height = px[1], .stride = stride, .one = one };
        win.shm.pool = w.new(.shm_pool);
        w.request(w.globals.get(.wl_shm), op.shm_create_pool, .{ win.shm.pool, wire.Fd{ .fd = fd }, @as(i32, @intCast(one * 2)) });
        for (0..2) |b| {
            win.shm.buffers[b] = w.new(.buffer);
            w.request(win.shm.pool, op.pool_create_buffer, .{ win.shm.buffers[b], @as(i32, @intCast(one * b)), @as(i32, @intCast(px[0])), @as(i32, @intCast(px[1])), @as(i32, @intCast(stride)), @as(u32, argb8888) });
        }
    }

    /// A new client object id of `kind`: the lowest free one.
    pub fn new(w: *Wayland, kind: Kind) u32 {
        for (w.kinds[2..], 2..) |k, id| if (k == .free) {
            w.kinds[id] = kind;
            return @intCast(id);
        };
        w.fail(error.OutOfIds);
        return 0;
    }

    /// Sends a destructor request; the id is reused after the compositor's `delete_id`.
    pub fn destroy(w: *Wayland, id: u32, opcode: u16) void {
        w.request(id, opcode, .{});
        if (id != 0) w.kinds[id] = .dead;
    }

    pub fn request(w: *Wayland, id: u32, opcode: u16, args: anytype) void {
        if (w.closed or id == 0) return;
        w.conn.send(id, opcode, args) catch w.fail(error.Disconnected);
    }

    fn flush(w: *Wayland) void {
        if (w.closed) return;
        w.conn.flush() catch w.fail(error.Disconnected);
    }

    fn fail(w: *Wayland, e: Error) void {
        if (w.err == null) w.err = e;
        w.closed = true;
    }
};

comptime {
    iface.check(Wayland);
}

/// A window's pictures in shared memory, `width` x `height` each, `one` bytes apart: the two
/// buffers the compositor shows, in the pool, and after them the store, which only the client
/// sees. Every frame draws over the store, which holds the last frame as a damage-tracking
/// list needs; a buffer gets the rows it lacks copied from it just before it is shown. A frame
/// drawn while the compositor holds both buffers is so shown at the next release, not lost.
pub const Shm = struct {
    map: []align(4096) u8 = &.{},
    pool: u32 = 0,
    buffers: [2]u32 = .{ 0, 0 },
    /// The compositor has the buffer and has not released it.
    busy: [2]bool = .{ false, false },
    width: u32 = 0,
    height: u32 = 0,
    stride: u32 = 0,
    one: usize = 0,
    /// Rows (first, end) of the store each buffer lacks; `none` for none, all of them at first.
    stale: [2][2]u32 = .{ all, all },
    /// What changed since the last commit (x0, y0, x1, y1): that commit's surface damage.
    unshown: [4]u32 = .{ 0, 0, std.math.maxInt(u32), std.math.maxInt(u32) },
    /// A frame is in the store that no buffer shows yet.
    pending: bool = false,

    pub const store = 2;
    pub const none: [2]u32 = .{ std.math.maxInt(u32), 0 };
    const all: [2]u32 = .{ 0, std.math.maxInt(u32) };

    /// The store changed inside `box` (x0, y0, x1, y1).
    fn drew(s: *Shm, box: [4]u32) void {
        if (box[1] >= box[3]) return;
        for (&s.stale) |*r| r.* = .{ @min(r[0], box[1]), @max(r[1], box[3]) };
        const u = s.unshown;
        s.unshown = .{ @min(u[0], box[0]), @min(u[1], box[1]), @max(u[2], box[2]), @max(u[3], box[3]) };
    }

    pub fn framebuffer(s: *const Shm, slot: usize) sw.Framebuffer {
        const px: [*]u32 = @ptrCast(@alignCast(s.map[s.one * slot ..].ptr));
        return .init(px[0 .. s.one / 4], s.width, s.height, .bgra8);
    }
    fn unmap(s: *Shm) void {
        if (s.map.len > 0) _ = linux.munmap(s.map.ptr, s.map.len);
        s.map = &.{};
    }
};

fn monotonic() linux.timespec {
    var ts: linux.timespec = undefined;
    _ = linux.clock_gettime(.MONOTONIC, &ts);
    return ts;
}

fn elapsed(from: linux.timespec, to: linux.timespec) f64 {
    return @as(f64, @floatFromInt(to.sec - from.sec)) + @as(f64, @floatFromInt(to.nsec - from.nsec)) / std.time.ns_per_s;
}

fn physical(size: [2]f32, scale: f32) [2]u32 {
    return .{ @intFromFloat(@max(@round(size[0] * scale), 1)), @intFromFloat(@max(@round(size[1] * scale), 1)) };
}

test {
    _ = wire;
    _ = @import("xkb.zig");
    _ = @import("data.zig");
    _ = @import("test.zig");
}
