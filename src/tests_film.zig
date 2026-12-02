//! The film's scripts (film.zig): each in time order, as the renderer
//! takes them; the launch reel's bare desktop at either end, for the
//! release film's laptop; and the stage's sizes in pixels.
const std = @import("std");
const film = @import("film.zig");
const stage = @import("stage.zig");
const settings_view = @import("settings_view.zig");

const expect = std.testing.expect;

test "every script runs in time order, within its length" {
    for ([_]film.Script{ film.walkthrough, film.reel, film.launch, film.type_reel }) |sc| {
        var at: f32 = 0;
        for (sc.steps) |st| {
            try expect(st.at >= at);
            at = st.at;
        }
        try expect(at < sc.length);
    }
}

test "the launch reel opens and ends on the bare desktop" {
    const sc = film.launch;
    try expect(sc.length >= 13 and sc.length <= 15);
    var first: ?f32 = null;
    var gone: ?f32 = null;
    var shown = false;
    for (sc.steps) |st| switch (st.op) {
        // The intro's card is gone before the first frame; no outro's.
        .intro_off => try expect(st.at == 0),
        .outro_on => return error.Outro,
        .show => {
            if (first == null) first = st.at;
            shown = true;
        },
        .hide => {
            shown = false;
            gone = st.at;
        },
        else => {},
    };
    // The lid opens on the desktop alone; the panel's gone, and its
    // caption, half a second and more before the end.
    try expect(first.? >= 1);
    try expect(!shown);
    try expect(gone.? + 0.5 <= sc.length);
    const last = sc.steps[sc.steps.len - 1];
    try expect(last.op == .caption and last.op.caption.len == 0);
}

test "a stage's frames are 1.5 pixels a point" {
    try std.testing.expectEqual([2]u32{ 1920, 1080 }, film.frameSize(try film.parseStage("1280x720")));
    try std.testing.expectEqual([2]u32{ 1920, 1248 }, film.frameSize(try film.parseStage("1280x832")));
    try std.testing.expectEqual([2]u32{ 2268, 1473 }, film.frameSize(try film.parseStage("1512x982")));
    try std.testing.expectError(error.BadStage, film.parseStage("1280"));
    // A part of the stage, larger: the film's macro of the screen's corner.
    try std.testing.expectEqual([2]u32{ 2560, 1600 }, film.frameSizeAt(.{ 160, 100 }, 16));
    try std.testing.expectEqual([4]f32{ 0, 0, 160, 100 }, try film.parseView("0,0,160,100"));
    try std.testing.expectError(error.BadView, film.parseView("0,0,160"));
    try std.testing.expectError(error.BadView, film.parseView("0,0,0,100"));
    try std.testing.expectError(error.BadStage, film.parseStage("320x200"));
}

test "the launch reel puts the panel where the app does, and Settings clears the captions" {
    const sc = film.launch;
    // The 14-inch's own screen: a fifth of the way down, as panel_mac.zig's
    // `place` puts it, and Settings, the tallest the panel gets, ends a
    // comfortable gap above the caption's row.
    const top = film.panelTop(sc, 982);
    try std.testing.expectEqual(@as(f32, 196), top);
    try expect(top + settings_view.height + 16 <= stage.captionTop(982, sc.caption_scale));
    try expect(top >= stage.barHeight(982));
    // A shorter stage still fits it: higher, under the menu bar.
    const short = film.panelTop(sc, 832);
    try expect(short + settings_view.height + 16 <= stage.captionTop(832, sc.caption_scale));
    try expect(short >= stage.barHeight(832));
    // The other scripts are where they were.
    try std.testing.expectEqual(@as(f32, 38), film.panelTop(film.reel, 720));
    try std.testing.expectEqual(@as(f32, 118), film.panelTop(film.walkthrough, 720));
    try std.testing.expectEqual(@as(f32, 174), film.panelTop(film.walkthrough, 832));
}

test "the menu bar is 28 points, taller on a notched MacBook Pro's own screen" {
    try std.testing.expectEqual(@as(f32, 28), stage.barHeight(720));
    try std.testing.expectEqual(@as(f32, 28), stage.barHeight(832));
    try std.testing.expectEqual(@as(f32, 37), stage.barHeight(982));
}

test "the type reel types its word a letter a step, then shows its line" {
    const sc = film.type_reel;
    try std.testing.expectEqualStrings(film.type_word, sc.specimen.?);
    var typed: u8 = 0;
    var line = false;
    for (sc.steps) |st| switch (st.op) {
        // Each letter at its time: the film presses that key then.
        .typed => |k| {
            try std.testing.expectEqual(typed + 1, k);
            typed = k;
            try std.testing.expectApproxEqAbs(film.type_first + film.type_every * @as(f32, @floatFromInt(k - 1)), st.at, 1e-4);
            try expect(!line);
        },
        .type_line => line = true,
        else => return error.UnexpectedStep,
    };
    try std.testing.expectEqual(@as(u8, film.type_word.len), typed);
    try expect(line);
}
