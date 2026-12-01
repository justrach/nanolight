//! This platform's archive in each release (macos/package.sh, pc/package.sh):
//! the name the updater looks for in a release's manifest.json. From 0.2.16
//! Nanolight is for macOS 26 and later and its Mac archive is named for it;
//! a copy on macOS 14 or 15 goes on asking for the old name, which no
//! release lists again, and stays as it is rather than take a build it
//! couldn't open.
const std = @import("std");
const builtin = @import("builtin");

pub const mac_14 = "nanolight-macos-arm64.zip";
pub const mac_26 = "nanolight-macos26-arm64.zip";

pub fn name() []const u8 {
    return switch (builtin.os.tag) {
        .macos => running(),
        .windows => "nanolight-windows-x86_64.zip",
        else => "nanolight-linux-" ++ @tagName(builtin.cpu.arch) ++ ".tar.gz",
    };
}

/// By the kernel's release, uname's "25.1.0": Darwin 25 is macOS 26. Not
/// the product version, which the system can give a build on an older SDK
/// as a compatibility number. What doesn't parse is the old name.
pub fn mac(release: []const u8) []const u8 {
    const end = std.mem.indexOfNone(u8, release, "0123456789") orelse release.len;
    const major = std.fmt.parseInt(u32, release[0..end], 10) catch return mac_14;
    return if (major >= 25) mac_26 else mac_14;
}

fn running() []const u8 {
    var uts: std.c.utsname = undefined;
    if (std.c.uname(&uts) != 0) return mac_14;
    return mac(std.mem.sliceTo(&uts.release, 0));
}

test "the Mac archive by the kernel's release" {
    try std.testing.expectEqualStrings(mac_14, mac("23.6.0")); // macOS 14
    try std.testing.expectEqualStrings(mac_14, mac("24.6.0")); // macOS 15
    try std.testing.expectEqualStrings(mac_14, mac("24"));
    try std.testing.expectEqualStrings(mac_26, mac("25.0.0")); // macOS 26
    try std.testing.expectEqualStrings(mac_26, mac("25.1.0"));
    try std.testing.expectEqualStrings(mac_26, mac("27.2.0"));
    try std.testing.expectEqualStrings(mac_26, mac("25"));
    // What doesn't parse: the old name, the side nothing breaks on.
    try std.testing.expectEqualStrings(mac_14, mac(""));
    try std.testing.expectEqualStrings(mac_14, mac("garbage"));
    try std.testing.expectEqualStrings(mac_14, mac(".25.0"));
    try std.testing.expectEqualStrings(mac_14, mac(" 25.0.0"));
    try std.testing.expectEqualStrings(mac_14, mac("99999999999999999999.0"));
}

test "this machine's archive" {
    switch (builtin.os.tag) {
        .macos => try std.testing.expect(std.mem.eql(u8, name(), mac_14) or std.mem.eql(u8, name(), mac_26)),
        .windows => try std.testing.expectEqualStrings("nanolight-windows-x86_64.zip", name()),
        else => try std.testing.expect(std.mem.startsWith(u8, name(), "nanolight-linux-")),
    }
}
