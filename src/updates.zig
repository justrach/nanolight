//! Per-install update choice. nanoui still owns the timers, downloads,
//! signature and version checks, staging and replacement.
const std = @import("std");
const nanoui = @import("nanoui");

const key = "nanolight.auto_updates";

/// Older releases always updated. Only an install past the welcome may
/// inherit that behavior; a stored answer always wins, including a no.
pub fn load(kv: nanoui.kv.Store, gpa: std.mem.Allocator, returning: bool) ?bool {
    const value = (kv.get(gpa, key) catch return false) orelse return if (returning) true else null;
    defer gpa.free(value);
    return std.mem.eql(u8, value, "1");
}

pub fn save(kv: nanoui.kv.Store, on: bool) !void {
    try kv.set(key, if (on) "1" else "0");
}

/// Only wrap an updater that passed platform detection. Keep it alive for
/// the lifetime of the app: its timer and any worker still reference it.
pub const Updates = struct {
    engine: *nanoui.Updater,
    held: ?[]const u8 = null,

    pub fn ready(u: *const Updates) ?[]const u8 {
        return u.held orelse u.engine.ready();
    }

    /// In nanoui 0.14.15, .off suppresses timer checks, idle restarts and
    /// install-on-quit. Keep verified files available for an explicit restart.
    /// Also called on the main thread if a download finishes after opting out.
    pub fn pause(u: *Updates) void {
        if (u.engine.ready()) |v| u.held = v;
        u.engine.phase.store(.off, .release);
    }

    pub fn unpause(u: *Updates) void {
        u.engine.phase.store(if (u.held != null) .ready else .idle, .release);
        u.held = null;
    }

    pub fn checkNow(u: *Updates) void {
        // Start just this check. Its completion is delivered on the main
        // thread, where Live.updated parks the result again in manual mode.
        const manual = u.engine.phase.load(.acquire) == .off;
        if (manual) u.unpause();
        u.engine.checkNow();
        if (manual) u.pause();
    }

    pub fn restart(u: *Updates) bool {
        const manual = u.held != null;
        if (manual) u.unpause();
        if (u.engine.restart()) return true;
        if (manual) u.pause();
        return false;
    }
};
