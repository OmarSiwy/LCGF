//! The Vulkan drivers, opened without the loader. libvulkan is a package of its own that a system
//! may lack, or keep where no program looks (NixOS), beside a GPU driver that works: the loader's
//! part is then done here. Every driver has a manifest, a JSON file that names its library, in one
//! of the loader's directories; the library answers for one driver what libvulkan answers for all
//! of them (the loader and driver interface, LoaderDriverInterface.md of Vulkan-Loader).
//!
//!     var lib = try icd.open(); // `loader.Library.open` calls it when it finds no libvulkan
//!
//! Drivers have no layers of their own, so `InstanceDesc.validation` does nothing here, and
//! VK_DRIVER_FILES is the loader's to read.

const std = @import("std");
const builtin = @import("builtin");
const loader = @import("loader.zig");
const device = @import("device.zig");
const c = loader.c;
const linux = std.os.linux;

/// Whether this target's drivers are listed in files: desktop Linux. Android always has the
/// loader.
pub const listed = builtin.os.tag == .linux and !builtin.abi.isAndroid();

/// Where the manifests are: the loader's own order of the system's directories, after NixOS's.
const dirs = [_][:0]const u8{
    "/run/opengl-driver/share/vulkan/icd.d",
    "/etc/vulkan/icd.d",
    "/usr/local/share/vulkan/icd.d",
    "/usr/share/vulkan/icd.d",
};

/// The version of the loader and driver interface this file speaks: from 5 on a driver takes
/// any `apiVersion`, and the instance functions are all `vk_icdGetInstanceProcAddr`'s.
const interface_version = 5;

/// The driver whose best device ranks highest (`device.pick`'s order), the first listed on a
/// tie. error.NoLoader: none is listed, or none has a device LCGF can draw on.
pub fn open() loader.Error!loader.Library {
    comptime std.debug.assert(listed);
    var best: ?loader.Library = null;
    var best_rank: u32 = 0;
    for (dirs) |dir| {
        const d = std.c.opendir(dir) orelse continue;
        defer _ = std.c.closedir(d);
        // Bound: the directory's entries.
        while (std.c.readdir(d)) |entry| {
            const name = std.mem.sliceTo(&entry.name, 0);
            if (!std.mem.endsWith(u8, name, ".json")) continue;
            var lib = driver(dir, name) orelse continue;
            const r = rank(&lib);
            if (r <= best_rank) {
                lib.close();
                continue;
            }
            if (best) |*old| old.close();
            best = lib;
            best_rank = r;
        }
    }
    return best orelse error.NoLoader;
}

/// The driver that manifest `name` in `dir` names, or null when it is not one for this program
/// (another architecture's, one not installed).
fn driver(dir: []const u8, name: []const u8) ?loader.Library {
    std.debug.assert(dir.len > 0);
    var bytes: [16 * 1024]u8 = undefined;
    var path: [linux.PATH_MAX]u8 = undefined;
    const file = std.fmt.bufPrintSentinel(&path, "{s}/{s}", .{ dir, name }, 0) catch return null;
    const text = read(file, &bytes) orelse return null;
    var out: [linux.PATH_MAX]u8 = undefined;
    const library = libraryPath(text, dir, &out) orelse return null;
    const handle = std.c.dlopen(library, .{ .NOW = true }) orelse return null;
    return bind(handle) orelse {
        _ = std.c.dlclose(handle);
        return null;
    };
}

/// Agrees on the interface with the driver in `handle` and takes its functions.
fn bind(handle: *anyopaque) ?loader.Library {
    const Negotiate = *const fn (*u32) callconv(.c) c.VkResult;
    const ask = "vk_icdNegotiateLoaderICDInterfaceVersion";
    const agree = std.c.dlsym(handle, ask) orelse return null;
    const sym = std.c.dlsym(handle, "vk_icdGetInstanceProcAddr") orelse return null;
    var version: u32 = interface_version;
    const said = @as(Negotiate, @ptrCast(@alignCast(agree)))(&version);
    if (said != c.VK_SUCCESS or version < interface_version) return null;
    return loader.Library.of(handle, sym) catch null;
}

/// How `device.pick` ranks the driver's best device; 0 when it has none LCGF can draw on.
fn rank(lib: *const loader.Library) u32 {
    var instance = loader.Instance.init(lib, .{}) catch return 0;
    defer instance.deinit();
    const best = device.pick(&instance, null) catch return 0;
    return device.kindRank(best.props.deviceType);
}

fn read(path: [*:0]const u8, buf: []u8) ?[]const u8 {
    const opened = linux.open(path, .{ .CLOEXEC = true }, 0);
    if (linux.errno(opened) != .SUCCESS) return null;
    const fd: i32 = @intCast(opened);
    defer _ = linux.close(fd);
    // One read: a manifest is a few hundred bytes of an ordinary file.
    const n = linux.read(fd, buf.ptr, buf.len);
    return if (linux.errno(n) == .SUCCESS) buf[0..n] else null;
}

/// The library manifest `text` in `dir` names, for `dlopen`: its path, one relative to the
/// manifest made whole, or a bare name the dynamic linker looks for. Null when it names none.
fn libraryPath(text: []const u8, dir: []const u8, out: []u8) ?[:0]const u8 {
    const Manifest = struct { ICD: struct { library_path: []const u8 } };
    var room: [16 * 1024]u8 = undefined;
    var fixed: std.heap.FixedBufferAllocator = .init(&room);
    const m = std.json.parseFromSliceLeaky(Manifest, fixed.allocator(), text, .{
        .ignore_unknown_fields = true,
    }) catch return null;
    const path = m.ICD.library_path;
    if (path.len == 0) return null;
    const relative = path[0] != '/' and std.mem.indexOfScalar(u8, path, '/') != null;
    const from: []const []const u8 = if (relative) &.{ dir, "/" } else &.{ "", "" };
    return std.fmt.bufPrintSentinel(out, "{s}{s}{s}", .{ from[0], from[1], path }, 0) catch null;
}

const testing = std.testing;

test "manifest: an absolute path, one relative to the manifest, a bare name, none" {
    var out: [256]u8 = undefined;
    const cases = [_][2][]const u8{
        .{ "{\"v\":\"1.0.1\",\"ICD\":{\"library_path\":\"/a/b.so\",\"api\":\"1.4\"}}", "/a/b.so" },
        .{ "{\"ICD\":{\"library_path\":\"..\\/lib\\/b.so\"}}", "/etc/d/../lib/b.so" },
        .{ "{\"ICD\":{\"library_path\":\"libGLX_nvidia.so.0\"}}", "libGLX_nvidia.so.0" },
    };
    for (cases) |x| {
        try testing.expectEqualStrings(x[1], libraryPath(x[0], "/etc/d", &out).?);
    }
    for ([_][]const u8{ "", "{", "{\"ICD\":{}}", "{\"ICD\":{\"library_path\":\"\"}}" }) |text| {
        try testing.expectEqual(null, libraryPath(text, "/etc/d", &out));
    }
}

test "driver: opened from its manifest, it makes an instance and has a device, with no loader" {
    // The manifest the test's loader is told to use (ci/run.sh vk: lavapipe's).
    const files = testing.environ.getPosix("VK_ICD_FILENAMES") orelse return error.SkipZigTest;
    const first = std.mem.sliceTo(files, ':');
    const dir = std.fs.path.dirname(first) orelse return error.SkipZigTest;
    var lib = driver(dir, std.fs.path.basename(first)).?;
    defer lib.close();
    try testing.expect(lib.version() >= loader.api_version);
    try testing.expect(rank(&lib) > 0);
    try testing.expectEqual(null, driver(dir, "no-such-driver.json"));
}
