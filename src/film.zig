//! A 26-second walkthrough of Nanolight, rendered offscreen: the panel on
//! a desktop in a Tester, 30 frames a second, each frame's pixels to
//! standard output for ffmpeg. Keys reach it as they would from the
//! keyboard (text operations and shortcuts), through the Tester alone:
//! no window shows, nothing reaches the screen, nothing is opened.
//!
//!     tools/film.sh [out.mp4]          # renders, adds key ticks
//!     zig-out/bin/nanolight-film --still=10.5:/tmp/f.png
//!     zig-out/bin/nanolight-film --cues
//!
//! `--reel=motion` plays the motion reel instead (`reel`, below): each of
//! the panel's motions in turn, named in the caption (REEL=motion
//! tools/film.sh). `--reel=launch` plays the release film's cut (`launch`),
//! made to be shown on a laptop's screen. `--length` prints the chosen
//! script's length.
//!
//! `--stage=WxH` sets the desktop's size in points (1280x720 unless said;
//! 1512x982 is a 14-inch MacBook Pro's own screen); frames are 1.5 pixels
//! a point, and `--size` prints them as ffmpeg's `-s` takes it (2268x1473).
//! `--scale=N` draws N pixels a point instead, and `--view=X,Y,W,H` only
//! that part of the stage (in points): with `--still=`, a sharp close-up of
//! a corner of the screen, for the release film's macro of the display.
const std = @import("std");
const nanoui = @import("nanoui");
const ui = nanoui.ui;
const Index = @import("apps.zig").Index;
const view = @import("view.zig");
const settings_view = @import("settings_view.zig");
const results = @import("results.zig");
const Stage = @import("stage.zig").Stage;
const stage = @import("stage.zig");
const Ext = @import("raycast_view.zig").Ext;
const onboard = @import("onboard.zig");
const font = @import("font.zig");

const fps = 30;
const scale = 1.5;
const length: f32 = 26.5;

pub const Op = union(enum) {
    show,
    hide,
    /// The system's appearance turns light.
    light,
    /// →: the completion taken.
    accept,
    intro_off,
    outro_on,
    caption: []const u8,
    text: []const u8,
    clear,
    enter,
    key: struct { sc: ui.Shortcut, label: []const u8 },
    /// A Raycast command's screen in the panel (a list, as its host would
    /// send it), and gone again.
    command,
    command_off,
    /// A toast the command says, in the footer.
    note: []const u8,
    /// The welcome: started, moved on a step (as Return does), the
    /// shortcut pressed for real (`true`: the panel was showing), over.
    welcome,
    welcome_next,
    welcome_key: bool,
    welcome_off,
    /// The specimen (`type_reel`): this many of its letters typed, and
    /// the line under it.
    typed: u8,
    type_line,
};

pub const Step = struct { at: f32, op: Op };

const S = ui.Shortcut;
const down: Op = .{ .key = .{ .sc = .{ .key = S.down }, .label = "↓" } };
const up: Op = .{ .key = .{ .sc = .{ .key = S.up }, .label = "↑" } };
const esc: Op = .{ .key = .{ .sc = .{ .key = S.escape }, .label = "esc" } };

/// Typed a character at a time, `every` seconds apart.
fn typing(comptime at: f32, comptime str: []const u8, comptime every: f32) [str.len]Step {
    var out: [str.len]Step = undefined;
    for (str, 0..) |_, i| out[i] = .{ .at = at + every * @as(f32, @floatFromInt(i)), .op = .{ .text = str[i .. i + 1] } };
    return out;
}

const script = [_]Step{
    .{ .at = 1.9, .op = .intro_off },
    .{ .at = 2.2, .op = .show },
    .{ .at = 2.2, .op = .{ .caption = "⌘Space, from any app" } },
    .{ .at = 3.5, .op = .{ .caption = "Every app, ranked and completed as you type" } },
} ++ typing(3.7, "saf", 0.16) ++ [_]Step{
    .{ .at = 4.6, .op = .accept },
    .{ .at = 5.3, .op = down },
    .{ .at = 5.8, .op = down },
    .{ .at = 6.3, .op = up },
    .{ .at = 6.9, .op = .clear },
    .{ .at = 6.9, .op = .{ .caption = "Initials work too: ss → System Settings" } },
} ++ typing(7.2, "ss", 0.18) ++ [_]Step{
    .{ .at = 9.1, .op = .clear },
    .{ .at = 9.1, .op = .{ .caption = "Math, answered as you type" } },
} ++ typing(9.4, "2^10 * 3", 0.09) ++ [_]Step{
    .{ .at = 11.0, .op = .enter },
    .{ .at = 11.0, .op = .{ .caption = "↩ copies the answer" } },
    .{ .at = 12.5, .op = .clear },
    .{ .at = 12.5, .op = .{ .caption = "Anything else: ask Grok, or search X" } },
} ++ typing(12.8, "liquid glass", 0.065) ++ [_]Step{
    .{ .at = 14.5, .op = down },
    .{ .at = 15.4, .op = .enter },
    .{ .at = 15.4, .op = .{ .caption = "→ x.com/search?q=liquid+glass" } },
    .{ .at = 16.9, .op = .show },
    .{ .at = 16.9, .op = .{ .caption = "Back with the last query selected" } },
    .{ .at = 18.0, .op = esc },
    .{ .at = 18.0, .op = .{ .caption = "esc clears the query" } },
    .{ .at = 18.6, .op = .hide },
    .{ .at = 18.6, .op = .{ .caption = "Light or dark, as the system is" } },
    .{ .at = 19.1, .op = .light },
    .{ .at = 19.1, .op = .show },
} ++ typing(19.5, "cal", 0.14) ++ [_]Step{
    .{ .at = 20.6, .op = down },
    .{ .at = 21.3, .op = esc },
    .{ .at = 21.3, .op = .{ .caption = "esc, esc: gone" } },
    .{ .at = 21.8, .op = esc },
    .{ .at = 22.5, .op = .{ .caption = "" } },
    .{ .at = 22.6, .op = .outro_on },
};

/// What a script is: its steps, how long it runs, and the cuts the sound
/// gets besides those its steps make.
pub const Script = struct {
    steps: []const Step,
    length: f32,
    cuts: []const f32 = &.{},
    /// It shows a command's screen and the welcome.
    ext: bool = false,
    /// Where the panel's top sits, when Settings (the tallest it gets) has
    /// to fit; else 118 points down, lower by half a taller stage's extra.
    panel_y: ?f32 = null,
    /// Or this far down the stage, as the app puts it on a screen (a fifth
    /// of the way down, panel_mac.zig's `place`): see `panelTop`.
    panel_down: ?f32 = null,
    /// A specimen instead of the desktop: this word typed on black.
    specimen: ?[]const u8 = null,
    caption_scale: f32 = 1,
};

pub const walkthrough: Script = .{ .steps = &script, .length = length, .cuts = &.{15.4} };

const cmd_k: Op = .{ .key = .{ .sc = .{ .key = 'k', .cmd = true }, .label = "⌘K" } };
const settings_key: Op = .{ .key = .{ .sc = .{ .key = ',', .cmd = true }, .label = "⌘," } };
const space: Op = .{ .key = .{ .sc = .{ .key = ' ' }, .label = "space" } };
const right: Op = .{ .key = .{ .sc = .{ .key = S.right }, .label = "→" } };
const left: Op = .{ .key = .{ .sc = .{ .key = S.left }, .label = "←" } };

/// The motion reel: each motion the panel has, one after the other, the
/// caption naming it. Typing stays still on purpose; it is shown once so
/// the contrast is seen. Only ops the panel had before its motion was
/// redone, so the same reel renders the old panel for a comparison.
const reel_steps = [_]Step{
    .{ .at = 0.0, .op = .intro_off },
    .{ .at = 0.5, .op = .show },
    .{ .at = 0.5, .op = .{ .caption = "Panel shows · menu_in, 140 ms" } },
    .{ .at = 1.7, .op = .{ .caption = "Typing never moves: rows land with the key" } },
} ++ typing(1.9, "2^10 * 3", 0.07) ++ [_]Step{
    .{ .at = 2.9, .op = .enter },
    .{ .at = 2.9, .op = .{ .caption = "Copied · fade_quick in, held without frames, out" } },
    .{ .at = 4.9, .op = .clear },
    .{ .at = 5.0, .op = settings_key },
    .{ .at = 5.0, .op = .{ .caption = "Settings opens at once: ⌘, is a key" } },
    .{ .at = 5.8, .op = down },
    .{ .at = 6.3, .op = space },
    .{ .at = 6.3, .op = .{ .caption = "A switch flips · hover_fade, 150 ms" } },
    .{ .at = 7.1, .op = space },
    .{ .at = 7.7, .op = up },
    .{ .at = 7.9, .op = up },
    .{ .at = 8.3, .op = right },
    .{ .at = 8.3, .op = .{ .caption = "The theme's ring · hover_fade" } },
    .{ .at = 9.1, .op = left },
    .{ .at = 9.8, .op = esc },
    .{ .at = 10.3, .op = .command },
    .{ .at = 10.3, .op = .{ .caption = "A command's screen · tab_slide, 150 ms" } },
    .{ .at = 11.0, .op = .{ .note = "Copied Link" } },
    .{ .at = 11.0, .op = .{ .caption = "A toast · fade_quick, one wake while held" } },
    .{ .at = 12.0, .op = cmd_k },
    .{ .at = 12.0, .op = .{ .caption = "⌘K actions · menu_in, then menu_out" } },
    .{ .at = 12.9, .op = esc },
    .{ .at = 13.8, .op = .command_off },
    .{ .at = 13.8, .op = .welcome },
    .{ .at = 13.8, .op = .{ .caption = "The welcome · each step tab_slides in" } },
    .{ .at = 14.8, .op = .welcome_next },
    .{ .at = 15.6, .op = .{ .welcome_key = true } },
    .{ .at = 15.6, .op = .{ .caption = "Ticks pop · dialog_in; the keys press on a spring" } },
    .{ .at = 16.2, .op = .{ .welcome_key = false } },
    .{ .at = 17.6, .op = .welcome_off },
    .{ .at = 18.0, .op = .hide },
    .{ .at = 18.0, .op = .{ .caption = "Panel hides · menu_out, 100 ms" } },
    .{ .at = 19.2, .op = .{ .caption = "" } },
};

pub const reel: Script = .{ .steps = &reel_steps, .length = 19.5, .ext = true, .panel_y = 38 };

/// The launch reel, for the release's film, which shows it on a laptop's
/// screen (`--stage=1512x982`, the 14-inch MacBook Pro's): the desktop
/// bare while the lid opens and
/// again at the end, no title cards (the film has its own), the best of
/// the motion reel at a brisker pace, and captions that say what each
/// thing is for, large enough to read across the room.
const launch_steps = [_]Step{
    .{ .at = 0.0, .op = .intro_off },
    .{ .at = 1.0, .op = .show },
    .{ .at = 1.0, .op = .{ .caption = "Opens in 140 ms" } },
    .{ .at = 1.8, .op = .{ .caption = "Typing never waits" } },
} ++ typing(1.9, "saf", 0.13) ++ [_]Step{
    .{ .at = 2.9, .op = .clear },
    .{ .at = 2.9, .op = .{ .caption = "Initials work too" } },
    // Font Book: an app every Mac has, first for its initials on any of them.
} ++ typing(3.1, "fb", 0.15) ++ [_]Step{
    .{ .at = 4.0, .op = .clear },
    .{ .at = 4.0, .op = .{ .caption = "Math as you type" } },
} ++ typing(4.15, "2^10 * 3", 0.055) ++ [_]Step{
    .{ .at = 5.0, .op = .enter },
    .{ .at = 5.0, .op = .{ .caption = "↩ copies the answer" } },
    // Copied goes by itself at about 6.5; Settings waits for it.
    .{ .at = 6.6, .op = .clear },
    .{ .at = 6.7, .op = settings_key },
    .{ .at = 6.7, .op = .{ .caption = "Settings: one key" } },
    .{ .at = 7.2, .op = down },
    .{ .at = 7.5, .op = space },
    .{ .at = 7.5, .op = .{ .caption = "New motion throughout" } },
    .{ .at = 8.1, .op = space },
    .{ .at = 8.5, .op = up },
    .{ .at = 8.65, .op = up },
    .{ .at = 8.9, .op = right },
    .{ .at = 9.5, .op = left },
    .{ .at = 10.0, .op = esc },
    .{ .at = 10.2, .op = .command },
    .{ .at = 10.2, .op = .{ .caption = "Raycast extensions, built in" } },
    .{ .at = 10.8, .op = .{ .note = "Copied Link" } },
    .{ .at = 11.4, .op = cmd_k },
    .{ .at = 11.4, .op = .{ .caption = "⌘K: every action" } },
    .{ .at = 12.2, .op = esc },
    // Gone, and the key cap and the timing with it, by 13.3: the last
    // half second and more is the desktop alone.
    .{ .at = 12.9, .op = .hide },
    .{ .at = 12.9, .op = .{ .caption = "" } },
};

pub const launch: Script = .{ .steps = &launch_steps, .length = 14, .ext = true, .panel_down = 0.2, .caption_scale = 1.5 };

/// Where a script's panel has its top on a stage `h` points tall: a
/// `panel_down` share of the way down, as the app places it, but high
/// enough that Settings (the tallest the panel gets) ends 16 points above
/// the caption's row, and below the menu bar; else `panel_y`, else 118
/// points down, lower by half a taller stage's extra.
pub fn panelTop(sc: Script, h: f32) f32 {
    const share = sc.panel_down orelse return sc.panel_y orelse 118 + (h - stage.height) / 2;
    const room = stage.captionTop(h, sc.caption_scale) - 16 - settings_view.height;
    return @max(stage.barHeight(h) + 10, @min(@round(h * share), room));
}

/// The type reel, for the release film's Nanosans beat: the word typed on
/// a black screen in the app's own typeface, as the film's keys go down,
/// and a line under it once it's whole. The film presses each key at its
/// letter's `typed` step (`--cues` says when, as clicks).
pub const type_word = "Nanosans";
pub const type_first: f32 = 0.4;
pub const type_every: f32 = 0.2;
const type_steps = blk: {
    var st: [type_word.len + 1]Step = undefined;
    for (0..type_word.len) |i| st[i] = .{ .at = type_first + type_every * @as(f32, @floatFromInt(i)), .op = .{ .typed = i + 1 } };
    st[type_word.len] = .{ .at = 2.6, .op = .type_line };
    break :blk st;
};
pub const type_reel: Script = .{ .steps = &type_steps, .length = 7, .specimen = type_word };

/// The list a command's host would send for the reel.
const reel_list = "{\"type\":\"render\",\"view\":{\"kind\":\"list\",\"sections\":[{\"title\":\"Front Page\",\"items\":[" ++
    "{\"id\":\"a\",\"title\":\"Show HN: Nanolight\",\"subtitle\":\"a launcher in Zig\",\"icon\":{\"text\":\"1\"},\"accessories\":[\"128\"],\"actions\":[{\"id\":\"open\",\"title\":\"Open in Browser\"},{\"id\":\"copy\",\"title\":\"Copy Link\"},{\"id\":\"hn\",\"title\":\"Open Comments\"}]}," ++
    "{\"id\":\"b\",\"title\":\"Zig 0.17 released\",\"subtitle\":\"ziglang.org\",\"icon\":{\"text\":\"2\"},\"accessories\":[\"96\"],\"actions\":[{\"id\":\"open2\",\"title\":\"Open in Browser\"}]}," ++
    "{\"id\":\"c\",\"title\":\"Liquid Glass, drawn by hand\",\"subtitle\":\"nanoui\",\"icon\":{\"text\":\"3\"},\"accessories\":[\"64\"],\"actions\":[{\"id\":\"open3\",\"title\":\"Open in Browser\"}]}]}]}}";

/// `--stage=`'s "WxH", in points.
pub fn parseStage(v: []const u8) ![2]f32 {
    const x = std.mem.indexOfScalar(u8, v, 'x') orelse return error.BadStage;
    const w = try std.fmt.parseFloat(f32, v[0..x]);
    const h = try std.fmt.parseFloat(f32, v[x + 1 ..]);
    // Room for the panel, at the least.
    if (w < view.width or h < 400) return error.BadStage;
    return .{ w, h };
}

/// A stage's frames in pixels.
pub fn frameSize(size: [2]f32) [2]u32 {
    return frameSizeAt(size, scale);
}

/// A stage's frames in pixels at `px` pixels a point.
pub fn frameSizeAt(size: [2]f32, px: f32) [2]u32 {
    return .{ @intFromFloat(@round(size[0] * px)), @intFromFloat(@round(size[1] * px)) };
}

/// `--view=`'s "X,Y,W,H": a part of the stage, in points.
pub fn parseView(v: []const u8) ![4]f32 {
    var out: [4]f32 = undefined;
    var it = std.mem.splitScalar(u8, v, ',');
    for (&out) |*x| x.* = try std.fmt.parseFloat(f32, it.next() orelse return error.BadView);
    if (it.next() != null or out[2] <= 0 or out[3] <= 0) return error.BadView;
    return out;
}

/// The command's host, in the film: it hears nothing.
fn unheard(_: *anyopaque, _: []const u8) void {}

/// What the film's panel opens: nothing, it only hides.
const Host = struct {
    fn open(_: *anyopaque, _: []const u8) void {}
    fn hide(ctx: *anyopaque) void {
        const d: *Stage = @ptrCast(@alignCast(ctx));
        d.shown = false;
    }
};

extern "c" fn CACurrentMediaTime() f64;

/// How long building the rows for the query takes, in microseconds: the
/// math, the ranking of every app, the rows, as on each key.
fn measure(ix: *Index, query: []const u8) f64 {
    var r: results.Results = .{};
    var sug: [results.max_apps]u32 = undefined;
    const ns = ix.suggestions(&sug);
    const runs = 2000;
    const none: @import("files.zig").List = .{};
    const t0 = CACurrentMediaTime();
    for (0..runs) |_| {
        r.build(query, ix, sug[0..ns], &.{}, &none);
        std.mem.doNotOptimizeAway(&r);
    }
    return (CACurrentMediaTime() - t0) / runs * 1e6;
}

fn cues(io: std.Io, sc: Script) !void {
    var buf: [4096]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &buf);
    const o = &w.interface;
    for (sc.steps) |st| switch (st.op) {
        .text, .clear, .enter, .key, .accept, .welcome_next, .typed => try o.print("click {d:.3}\n", .{st.at}),
        .show, .outro_on, .command => try o.print("cut {d:.3}\n", .{st.at}),
        else => {},
    };
    for (sc.cuts) |at| try o.print("cut {d:.3}\n", .{at});
    try o.flush();
}

/// The welcome's three steps as this Mac would show them (its shortcuts
/// and running launchers), `<prefix>-1.png` to `-3.png`; the last also
/// light, `-3-light.png`.
fn onboardStills(t: *ui.Tester, d: *Stage, s: *view.Nanolight, prefix: []const u8) !void {
    const shortcut = @import("shortcut.zig");
    var o: onboard.Onboard = .{};
    o.start(.cmd_space);
    o.system = shortcut.systemKeys(&o.system_buf);
    o.others = shortcut.runningLaunchers();
    s.onboard = &o;
    d.intro = false;
    d.shown = true;
    s.reveal();
    var buf: [512]u8 = undefined;
    t.settle(2);
    try t.screenshot(try std.fmt.bufPrint(&buf, "{s}-1.png", .{prefix}));
    o.step = .try_it;
    o.closed = true;
    t.ctx.input.cmd = true;
    t.settle(2);
    try t.screenshot(try std.fmt.bufPrint(&buf, "{s}-2.png", .{prefix}));
    t.ctx.input.cmd = false;
    o.step = .done;
    t.settle(2);
    try t.screenshot(try std.fmt.bufPrint(&buf, "{s}-3.png", .{prefix}));
    t.theme = font.themed(.light);
    t.settle(2);
    try t.screenshot(try std.fmt.bufPrint(&buf, "{s}-3-light.png", .{prefix}));
}

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    const io = init.io;
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    var wall_path: []const u8 = "zig-out/nanolight/wallpaper.jpg";
    // The version Settings names: the film's build has none of its own.
    var version: ?[]const u8 = null;
    var stills: std.ArrayList(struct { frame: usize, path: []const u8 }) = .empty;
    defer stills.deinit(gpa);
    var dark = true;
    var cover: ?[]const u8 = null;
    var welcome: ?[]const u8 = null;
    // What the cover's panel has found (`--query=`): "saf" for the README.
    var cover_query: []const u8 = "saf";
    var sc = walkthrough;
    var size: [2]f32 = .{ stage.width, stage.height };
    var px_scale: f32 = scale;
    var view_box: ?[4]f32 = null;
    var say: enum { film, cues, length, size } = .film;
    for (args[1..]) |arg| {
        if (std.mem.eql(u8, arg, "--cues")) {
            say = .cues;
        } else if (std.mem.eql(u8, arg, "--length")) {
            say = .length;
        } else if (std.mem.eql(u8, arg, "--size")) {
            say = .size;
        } else if (std.mem.startsWith(u8, arg, "--reel=")) {
            const name = arg["--reel=".len..];
            if (std.mem.eql(u8, name, "motion")) {
                sc = reel;
            } else if (std.mem.eql(u8, name, "launch")) {
                sc = launch;
            } else if (std.mem.eql(u8, name, "type")) {
                sc = type_reel;
            } else return error.UnknownReel;
        } else if (std.mem.startsWith(u8, arg, "--scale=")) {
            px_scale = try std.fmt.parseFloat(f32, arg["--scale=".len..]);
            if (px_scale <= 0 or px_scale > 32) return error.BadScale;
        } else if (std.mem.startsWith(u8, arg, "--view=")) {
            view_box = try parseView(arg["--view=".len..]);
        } else if (std.mem.startsWith(u8, arg, "--stage=")) {
            size = try parseStage(arg["--stage=".len..]);
        } else if (std.mem.eql(u8, arg, "--light")) {
            dark = false;
        } else if (std.mem.startsWith(u8, arg, "--wallpaper=")) {
            wall_path = arg["--wallpaper=".len..];
        } else if (std.mem.startsWith(u8, arg, "--version=")) {
            version = arg["--version=".len..];
        } else if (std.mem.startsWith(u8, arg, "--cover=")) {
            cover = arg["--cover=".len..];
        } else if (std.mem.startsWith(u8, arg, "--query=")) {
            cover_query = arg["--query=".len..];
        } else if (std.mem.startsWith(u8, arg, "--onboard=")) {
            welcome = arg["--onboard=".len..];
        } else if (std.mem.startsWith(u8, arg, "--still=")) {
            const v = arg["--still=".len..];
            const colon = std.mem.indexOfScalar(u8, v, ':') orelse return error.BadStill;
            const secs = try std.fmt.parseFloat(f32, v[0..colon]);
            try stills.append(gpa, .{ .frame = @intFromFloat(@round(secs * fps)), .path = v[colon + 1 ..] });
        } else return error.UnknownArgument;
    }
    switch (say) {
        .film => {},
        .cues => return cues(io, sc),
        .length => {
            var buf: [64]u8 = undefined;
            return std.Io.File.stdout().writeStreamingAll(io, try std.fmt.bufPrint(&buf, "{d}\n", .{sc.length}));
        },
        .size => {
            var buf: [64]u8 = undefined;
            const px = if (view_box) |vb| frameSizeAt(.{ vb[2], vb[3] }, px_scale) else frameSizeAt(size, px_scale);
            return std.Io.File.stdout().writeStreamingAll(io, try std.fmt.bufPrint(&buf, "{d}x{d}\n", .{ px[0], px[1] }));
        },
    }
    const wall =std.Io.Dir.cwd().readFileAlloc(io, wall_path, gpa, .limited(64 << 20)) catch null;
    defer if (wall) |w| gpa.free(w);

    var ix: Index = .init(gpa);
    defer ix.deinit();
    const t0 = CACurrentMediaTime();
    ix.scan(io, init.environ_map.get("HOME"));
    const scan_ms = (CACurrentMediaTime() - t0) * 1000;

    var s: view.Nanolight = .{ .index = &ix, .own_glass = true };
    if (version) |v| s.settings_ui.version = v;
    defer s.query.deinit();
    var d: Stage = .{ .s = &s, .wall = wall, .width = size[0], .height = size[1], .caption_scale = sc.caption_scale, .specimen = sc.specimen };
    if (view_box) |vb| {
        d.view_x = vb[0];
        d.view_y = vb[1];
    }
    d.panel_y = panelTop(sc, d.height);
    s.host = .{ .ctx = &d, .open = Host.open, .hide = Host.hide };
    // The reels' command and welcome; the walkthrough has neither.
    var ext: Ext = .{ .gpa = gpa, .back = &s.query };
    defer ext.deinit();
    if (sc.ext) s.ext = &ext;
    var hello: onboard.Onboard = .{};
    var unheard_ctx: u8 = 0;
    var worst: f64 = 0;
    // A typo, and a query nothing matches: the typo tier then runs on every app.
    for ([_][]const u8{ "s", "saf", "ss", "2^10 * 3", "liquid glass", "chorme", "zqxjkvwy" }) |q| worst = @max(worst, measure(&ix, q));
    std.debug.print("nanolight-film: {d} apps, the slowest key {d:.1} µs\n", .{ ix.apps.items.len, worst });
    d.outro_lines = .{
        try std.fmt.bufPrint(&d.outro_buf[0], "{d} apps indexed in {d:.1} ms", .{ ix.apps.items.len, scan_ms }),
        try std.fmt.bufPrint(&d.outro_buf[1], "every key ranked in under {d:.0} µs", .{@ceil(worst)}),
        "no frames drawn while it waits",
    };

    var t: ui.Tester = undefined;
    const shown: [2]f32 = if (view_box) |vb| .{ vb[2], vb[3] } else .{ d.width, d.height };
    try t.init(gpa, .init(&d, Stage.draw), .{ .width = shown[0], .height = shown[1], .scale = px_scale, .theme = font.themed(if (dark) .dark_theme else .light) });
    defer t.deinit();
    t.dt = 1.0 / @as(f32, fps);
    t.time = 0;
    // The cover (README, the video's thumbnail): the title beside the
    // panel, which has found Safari from "saf".
    if (cover) |path| {
        d.intro = false;
        d.cover = true;
        d.shown = true;
        d.panel_x = d.width - view.width - 56;
        d.panel_y = 150 + d.lower();
        s.reveal();
        t.settle(2);
        t.textOps(&.{.{ .insert = cover_query }});
        t.settle(3);
        return t.screenshot(path);
    }
    if (welcome) |prefix| return onboardStills(&t, &d, &s, prefix);
    const clear_ops = [_]ui.TextOp{ .{ .command = .select_all }, .{ .command = .delete_backward } };
    const enter_ops = [_]ui.TextOp{.{ .command = .insert_newline }};
    const accept_ops = [_]ui.TextOp{.{ .command = .move_right }};
    var last: usize = @intFromFloat(sc.length * fps);
    if (stills.items.len > 0) {
        last = 0;
        for (stills.items) |st| last = @max(last, st.frame + 1);
    }
    var next: usize = 0;
    var ops: [1]ui.TextOp = undefined;
    const out = std.Io.File.stdout();
    for (0..last) |i| {
        const now = @as(f32, @floatFromInt(i)) / fps;
        var measured: ?[]const u8 = null;
        while (next < sc.steps.len and sc.steps[next].at <= now) : (next += 1) switch (sc.steps[next].op) {
            .show => {
                d.shown = true;
                s.reveal();
                d.pressed(t.time, "⌘ Space");
            },
            .hide => d.shown = false,
            .light => t.theme = font.themed(.light),
            .accept => {
                t.ctx.input.ops = &accept_ops;
                d.pressed(t.time, "→");
            },
            .intro_off => d.intro = false,
            .outro_on => d.outro = true,
            .caption => |cap| d.caption = cap,
            .text => |ch| {
                ops[0] = .{ .insert = ch };
                t.ctx.input.ops = &ops;
                measured = ch;
            },
            .clear => {
                t.ctx.input.ops = &clear_ops;
                d.pressed(t.time, "⌘A ⌫");
            },
            .enter => {
                t.ctx.input.ops = &enter_ops;
                d.pressed(t.time, "↩");
            },
            .key => |k| {
                t.ctx.shortcut_taken = false;
                t.ctx.input.shortcut = k.sc;
                d.pressed(t.time, k.label);
            },
            .command => {
                ext.start("Hacker News", null, .{ .ctx = &unheard_ctx, .func = unheard });
                var arena: std.heap.ArenaAllocator = .init(gpa);
                const m = try @import("raycast_model.zig").parse(arena.allocator(), reel_list);
                ext.show(arena, m.view.?);
                d.pressed(t.time, "↩");
            },
            .command_off => ext.stop(),
            .note => |words| ext.note(words, false),
            .welcome => {
                hello.start(.cmd_space);
                hello.system = &.{};
                hello.others = .{};
                s.onboard = &hello;
            },
            .welcome_next => {
                hello.step = .try_it;
                d.pressed(t.time, "↩");
            },
            .welcome_key => |visible| {
                hello.pressed(visible);
                d.pressed(t.time, "⌘ Space");
            },
            .welcome_off => hello.finish(&s, ""),
            .typed => |k| {
                d.typed = k;
                d.typed_at = t.time;
            },
            .type_line => d.type_line = true,
        };
        t.frame();
        t.ctx.input.ops = &.{};
        t.ctx.input.shortcut = null;
        if (measured != null) {
            const us = measure(&ix, s.query.text());
            d.stat = std.fmt.bufPrint(&d.stat_buf, "{d} apps ranked in {d:.1} µs", .{ ix.apps.items.len, us }) catch "";
        }
        if (stills.items.len > 0) {
            for (stills.items) |st| if (st.frame == i) try t.screenshot(st.path);
            continue;
        }
        const pixels = try t.render(gpa);
        defer pixels.deinit(gpa);
        try out.writeStreamingAll(io, pixels.bytes);
    }
}
