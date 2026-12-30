//! The Vulkan back end. Outside the tiers and not exported from lcgf.zig: it calls a platform
//! API through translated headers (`vk_c`), so it is a module of its own over lcgf
//! (`zig build vk`), never imported by it. The tests run on a real Vulkan implementation
//! (Mesa lavapipe in `nix develop .#golden`, ci/jobs/vk.sh).
//!
//! Why a thin back end: the overhead worth removing is the abstraction and validation layer
//! above the GPU API, not the API. Zed measured an empty window at about 100 MB
//! through a portable layer against about 10 MB native.

const std = @import("std");
pub const loader = @import("loader.zig");
pub const c = loader.c;
pub const icd = @import("icd.zig");
pub const device = @import("device.zig");
pub const swapchain = @import("swapchain.zig");
pub const pass = @import("pass.zig");
pub const frame = @import("frame.zig");
pub const host = @import("host.zig");
pub const renderer = @import("renderer.zig");
pub const Renderer = renderer.Renderer;
pub const CanvasRenderer = renderer.CanvasRenderer;
/// lcgf_render.gpu on Vulkan: WebGPU's object model projected onto this back end (gpu.zig).
pub const gpu = @import("gpu.zig");
pub const setup = @import("setup.zig");
pub const Setup = setup.Setup;
pub const scenes = @import("scenes.zig");
/// The GPU-against-sw text comparison (`zig build text-repro`), shared with lcgf_app's tests.
pub const text_repro = @import("text_repro.zig");

test {
    std.testing.refAllDecls(@This());
    std.testing.refAllDecls(loader);
    std.testing.refAllDecls(icd);
    std.testing.refAllDecls(device);
    std.testing.refAllDecls(swapchain);
    std.testing.refAllDecls(pass);
    std.testing.refAllDecls(frame);
    std.testing.refAllDecls(host);
    std.testing.refAllDecls(renderer);
    std.testing.refAllDecls(gpu);
    std.testing.refAllDecls(scenes);
    std.testing.refAllDecls(text_repro);
    std.testing.refAllDecls(setup);
}
