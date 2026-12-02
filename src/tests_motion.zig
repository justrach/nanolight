//! The panel's motion (motions.zig) through a Tester: each one runs, then
//! settles, after which nothing is on its way; with Reduce Motion each one
//! lands in the frame that asked for it; and a notice held on screen draws
//! no frames while it is held.
const std = @import("std");
const font = @import("font.zig");
const nanoui = @import("nanoui");
const ui = nanoui.ui;
const Index = @import("apps.zig").Index;
const view = @import("view.zig");
const model = @import("raycast_model.zig");
const Ext = @import("raycast_view.zig").Ext;
const onboard = @import("onboard.zig");
const tests = @import("tests.zig");

const expect = std.testing.expect;

const Panel = struct {
    ix: Index,
    s: view.Nanolight,
    t: ui.Tester = undefined,
    probe: u8 = 0,

    fn init(p: *Panel, reduce: bool) !void {
        const gpa = std.testing.allocator;
        p.ix = .init(gpa);
        try p.ix.add("Safari", "/Applications/Safari.app");
        p.s = .{ .index = &p.ix };
        p.s.host = .{ .ctx = &p.probe, .open = noopOpen, .hide = noop };
        p.s.reveal();
        try p.t.init(gpa, .init(&p.s, view.Nanolight.view), .{ .width = view.width, .height = view.max_height, .theme = font.themed(.dark_theme) });
        p.t.ctx.reduce_motion = reduce;
        p.t.settle(1);
    }

    fn deinit(p: *Panel) void {
        p.t.deinit();
        p.s.query.deinit();
        p.ix.deinit();
    }

    /// Long enough for any of them: then nothing moves or asks to.
    fn settled(p: *Panel) !void {
        p.t.advance(3);
        p.t.frame();
        try expect(!p.t.ctx.animating);
    }
};

fn noop(_: *anyopaque) void {}
fn noopOpen(_: *anyopaque, _: []const u8) void {}
fn unheard(_: *anyopaque, _: []const u8) void {}

test "the panel comes in off the Mac, and lands at once with Reduce Motion" {
    for ([_]bool{ false, true }) |reduce| {
        var p: Panel = undefined;
        try p.init(reduce);
        defer p.deinit();
        p.s.reveal();
        p.t.frame();
        const first = p.t.findText("Search apps, do math, ask Grok…").?;
        try expect(p.t.ctx.animating != reduce);
        try p.settled();
        const rest = p.t.findText("Search apps, do math, ask Grok…").?;
        if (reduce) try std.testing.expectEqual(rest.y, first.y) else try expect(first.y < rest.y);
    }
}

test "Copied fades in and out, and holds without drawing frames" {
    for ([_]bool{ false, true }) |reduce| {
        var p: Panel = undefined;
        try p.init(reduce);
        defer p.deinit();
        tests.press(&p.t, &.{.{ .insert = "2+2" }});
        p.t.textOps(&.{.{ .command = .insert_newline }});
        try expect(p.t.hasText("Copied"));
        // Reduce Motion: there at once, with nothing moving.
        try expect(p.t.ctx.animating != reduce);
        // Held: no frames on its account, only a wake for when it goes.
        p.t.advance(0.4);
        try expect(p.t.hasText("Copied"));
        try expect(!p.t.ctx.animating);
        try expect(p.t.ctx.frame_in != null);
        try p.settled();
        try expect(!p.t.hasText("Copied") and p.t.hasText("Result · 0x4"));
        // New words end it at once.
        p.t.textOps(&.{.{ .command = .insert_newline }});
        try expect(p.t.hasText("Copied"));
        p.t.textOps(&.{.{ .insert = "0" }});
        try expect(!p.t.hasText("Copied"));
    }
}

test "a Settings switch glides, the theme's ring fades, Settings itself opens at once" {
    for ([_]bool{ false, true }) |reduce| {
        var p: Panel = undefined;
        try p.init(reduce);
        defer p.deinit();
        p.s.openSettings();
        p.t.frame();
        try expect(!p.t.ctx.animating);
        _ = p.t.shortcut(.{ .key = ui.Shortcut.down });
        const was = p.s.suggest_on;
        _ = p.t.shortcut(.{ .key = ' ' });
        try expect(p.s.suggest_on != was);
        try expect(p.t.ctx.animating != reduce);
        try p.settled();
        // ↑↑ to the theme, → the next one.
        _ = p.t.shortcut(.{ .key = ui.Shortcut.up });
        _ = p.t.shortcut(.{ .key = ui.Shortcut.up });
        _ = p.t.shortcut(.{ .key = ui.Shortcut.right });
        try expect(p.s.theme != .system);
        try expect(p.t.ctx.animating != reduce);
        try p.settled();
    }
}

test "the gear's hover fades in and back" {
    for ([_]bool{ false, true }) |reduce| {
        var p: Panel = undefined;
        try p.init(reduce);
        defer p.deinit();
        const gear = p.t.findText("Settings").?;
        p.t.moveTo(gear.x + gear.w / 2, gear.y + gear.h / 2);
        try expect(p.t.ctx.animating != reduce);
        try p.settled();
        p.t.moveTo(1, 1);
        try expect(p.t.ctx.animating != reduce);
        try p.settled();
    }
}

const list_line = "{\"type\":\"render\",\"view\":{\"kind\":\"list\",\"sections\":[{\"title\":\"Front Page\",\"items\":[{\"id\":\"a\",\"title\":\"Show HN: Nanolight\",\"actions\":[{\"id\":\"open\",\"title\":\"Open in Browser\"},{\"id\":\"copy\",\"title\":\"Copy Link\"}]}]}]}}";

fn showLine(ext: *Ext, line: []const u8) !void {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    errdefer arena.deinit();
    const m = try model.parse(arena.allocator(), line);
    ext.show(arena, m.view.?);
}

test "a command's screen, its ⌘K menu, its toast and its loading: in, out, settled" {
    for ([_]bool{ false, true }) |reduce| {
        var p: Panel = undefined;
        try p.init(reduce);
        defer p.deinit();
        var ext: Ext = .{ .gpa = std.testing.allocator, .back = &p.s.query };
        defer ext.deinit();
        p.s.ext = &ext;
        var ctx: u8 = 0;
        ext.start("Hacker News", null, .{ .ctx = &ctx, .func = unheard });
        try showLine(&ext, list_line);
        p.t.frame();
        try expect(p.t.ctx.animating != reduce);
        try p.settled();
        // ⌘K: in as a menu.
        _ = p.t.shortcut(.{ .key = 'k', .cmd = true });
        try expect(p.t.hasText("Copy Link"));
        try expect(p.t.ctx.animating != reduce);
        try p.settled();
        // esc: it goes over the rows it uncovers, unless motion is reduced.
        _ = p.t.shortcut(.{ .key = ui.Shortcut.escape });
        try expect(p.t.hasText("Show HN: Nanolight"));
        try expect(p.t.hasText("Copy Link") != reduce);
        try expect(p.t.ctx.animating != reduce);
        try p.settled();
        try expect(!p.t.hasText("Copy Link"));
        // An action run takes the menu away at once.
        _ = p.t.shortcut(.{ .key = 'k', .cmd = true });
        try p.settled();
        p.t.textOps(&.{.{ .command = .insert_newline }});
        p.t.frame();
        try expect(!p.t.hasText("Copy Link"));
        try p.settled();
        // A toast: in, held without frames, out, the name back.
        ext.note("Copied Link", false);
        p.t.frame();
        p.t.frame();
        try expect(p.t.hasText("Copied Link"));
        p.t.advance(0.4);
        try expect(p.t.hasText("Copied Link") and !p.t.ctx.animating);
        try p.settled();
        try expect(!p.t.hasText("Copied Link") and p.t.hasText("Hacker News"));
        // Loading, from the command's process: a fade each way.
        try showLine(&ext, "{\"type\":\"render\",\"view\":{\"kind\":\"list\",\"loading\":true}}");
        p.t.frame();
        try expect(p.t.hasText("Loading…"));
        try expect(p.t.ctx.animating != reduce);
        try p.settled();
        try showLine(&ext, list_line);
        p.t.frame();
        try expect(p.t.hasText("Loading…") != reduce);
        try p.settled();
        try expect(!p.t.hasText("Loading…"));
    }
}

test "the welcome's steps slide in, its ticks pop, and all of it settles" {
    for ([_]bool{ false, true }) |reduce| {
        var p: Panel = undefined;
        try p.init(reduce);
        defer p.deinit();
        var o: onboard.Onboard = .{};
        o.start(.cmd_space);
        p.s.onboard = &o;
        p.t.frame();
        try expect(p.t.ctx.animating != reduce);
        try p.settled();
        p.t.key(.enter);
        p.t.frame();
        try std.testing.expectEqual(onboard.Step.try_it, o.step);
        try expect(p.t.ctx.animating != reduce);
        try p.settled();
        o.pressed(true);
        p.t.frame();
        try expect(p.t.ctx.animating != reduce);
        try p.settled();
        // Back again: both ticks a moment, then the last step on its own.
        o.pressed(false);
        try p.settled();
        try std.testing.expectEqual(onboard.Step.done, o.step);
        try expect(p.t.hasText("You're set."));
    }
}
