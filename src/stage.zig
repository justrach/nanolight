//! The film's desktop: a wallpaper, a menu bar, and over them the panel in
//! nanoui's own Liquid Glass, a caption naming what is shown, the keys as
//! they are pressed, and the time the ranking took.
const std = @import("std");
const font = @import("font.zig");
const nanoui = @import("nanoui");
const ui = nanoui.ui;
const motion = ui.motion;
const view = @import("view.zig");
const motions = @import("motions.zig");

/// The stage's size in points unless `--stage=` gives another (a laptop's
/// screen, 1280x832); everything on it is placed from its own size.
pub const width: f32 = 1280;
pub const height: f32 = 720;

/// The menu bar's height on a stage `h` points tall: 28, as on a Mac
/// without a notch; a notched MacBook Pro's own screen (982 points tall on
/// the 14-inch) has a taller bar, the notch inside it, 37 points there.
pub fn barHeight(h: f32) f32 {
    return if (h >= 900) @round(37 * h / 982) else 28;
}

/// Where the caption's row starts on a stage `h` points tall, its pills
/// `k` times their size: 54 points off the bottom; larger, 24, so the
/// panel at its tallest ends well above them.
pub fn captionTop(h: f32, k: f32) f32 {
    return h - @as(f32, if (k > 1) 24 else 54) - 46 * k;
}

pub const Stage = struct {
    s: *view.Nanolight,
    wall: ?[]const u8 = null,
    width: f32 = width,
    height: f32 = height,
    shown: bool = false,
    intro: bool = true,
    outro: bool = false,
    /// The cover still: the icon and the title beside the panel.
    cover: bool = false,
    /// Null: centred across the stage.
    panel_x: ?f32 = null,
    panel_y: f32 = 118,
    /// The stage's point at the frame's top left: a part of it drawn alone.
    view_x: f32 = 0,
    view_y: f32 = 0,
    caption: []const u8 = "",
    /// The caption and the key caps this much larger: the launch reel's,
    /// read off a laptop's screen in a wider shot.
    caption_scale: f32 = 1,
    /// The last key pressed, shown for a moment.
    key: []const u8 = "",
    key_at: f64 = -10,
    stat: []const u8 = "",
    stat_buf: [96]u8 = undefined,
    /// The type reel's specimen: the word, how much of it is typed (and
    /// when the last letter was), and whether its line shows.
    specimen: ?[]const u8 = null,
    typed: usize = 0,
    typed_at: f64 = 0,
    type_line: bool = false,
    outro_lines: [3][]const u8 = .{ "", "", "" },
    outro_buf: [3][96]u8 = undefined,

    /// How much lower the middle of a taller stage is than of the 720-point one.
    pub fn lower(d: *const Stage) f32 {
        return (d.height - height) / 2;
    }

    pub fn draw(d: *Stage, c: *ui.Context) void {
        // The whole stage, moved so that `view_x`, `view_y` is the frame's
        // top left (`--view=`; 0, 0 otherwise).
        const root = ui.div(c).absolute().offset(-d.view_x, -d.view_y).size(d.width, d.height);
        defer root.end();
        if (d.specimen) |word| return d.specimenDraw(c, word);
        d.desktop(c);
        d.menuBar(c);
        const glass_pill: ui.Glass = .{ .tint = ui.Color.black.alpha(0.35) };
        const in: motion.Motion = .{ .initial = .{ .opacity = 0, .y = 10 }, .exit = .{ .opacity = 0, .y = -6 }, .transition = .{ .spring = view.spring } };
        // The caption's row and the key cap, along the bottom.
        const k = d.caption_scale;
        const pill_y = captionTop(d.height, k);
        if (motion.present(c, "intro", d.intro, in)) |f| {
            const t = ui.div(c).absolute().offset(0, 190 + d.lower()).w(d.width).column().itemsCenter().gap(10).motion(f);
            defer t.end();
            view.appIcon(c, 112);
            ui.text(c, "Nanolight", .{ .size = 64, .weight = .bold, .color = .white, .tracking = -1 });
            ui.text(c, "a launcher in Zig, drawn by nanoui", .{ .size = 22, .weight = .medium, .color = ui.Color.white.alpha(0.85) });
        }
        // The app's own showing (motions.panel_show) and going (panel_hide).
        if (motion.present(c, c.print("panel-{d}", .{d.s.shown}), d.shown, panelMotion(d.shown))) |f| {
            const p = ui.div(c).absolute().offset(d.panel_x orelse (d.width - view.width) / 2, d.panel_y).motion(f);
            defer p.end();
            d.s.panel(c);
        }
        if (d.cover) title(c, d.lower());
        if (d.caption.len > 0) {
            ui.key(c, d.caption);
            const f = motion.frame(c, .{ .initial = .{ .opacity = 0, .y = 8 }, .transition = .{ .spring = view.spring } });
            const row = ui.div(c).absolute().offset(0, pill_y).w(d.width).row().justifyCenter().motion(f);
            defer row.end();
            const pill = ui.div(c).row().px(22 * k).h(46 * k).itemsCenter().roundedFull().glass(glass_pill);
            defer pill.end();
            font.keys(c, d.caption, .{ .size = 19 * k, .weight = .semibold, .color = .white });
        }
        if (motion.present(c, c.print("key-{s}-{d}", .{ d.key, @as(i64, @intFromFloat(d.key_at * 100)) }), c.time - d.key_at < 0.9, .{
            .initial = .{ .opacity = 0, .scale = 0.8 },
            .exit = .{ .opacity = 0, .scale = 0.95 },
            .transition = .{ .spring = .{ .stiffness = 500, .damping = 30 } },
        })) |f| {
            if (c.time - d.key_at < 0.9) c.animationFrame();
            const row = ui.div(c).absolute().offset(d.width - 40 - 170 * k, pill_y).w(170 * k).row().justifyEnd().motion(f);
            defer row.end();
            const cap = ui.div(c).row().px(16 * k).h(46 * k).minW(46 * k).justifyCenter().itemsCenter().rounded(12 * k).glass(glass_pill).border(ui.Color.white.alpha(0.25));
            defer cap.end();
            font.keys(c, d.key, .{ .size = 19 * k, .weight = .semibold, .color = .white });
        }
        if (motion.present(c, "stat", d.stat.len > 0 and d.shown, in)) |f| {
            const st = ui.div(c).absolute().offset(40, pill_y + 8 * k).row().gap(8 * k).px(14 * k).h(32 * k).itemsCenter().roundedFull().glass(glass_pill).motion(f);
            defer st.end();
            ui.icon(c, "bolt.fill", .{ .size = 12 * k, .color = .hex(0xffd60a) });
            ui.text(c, d.stat, .{ .size = 13 * k, .weight = .medium, .color = .white, .tabular = true });
        }
        if (motion.present(c, "outro", d.outro, in)) |f| {
            const t = ui.div(c).absolute().offset((d.width - 560) / 2, 190 + d.lower()).w(560).column().itemsCenter().gap(14).p(36).rounded(28)
                .glass(.{ .tint = ui.Color.black.alpha(0.4) }).border(ui.Color.white.alpha(0.14)).motion(f);
            defer t.end();
            view.appIcon(c, 76);
            ui.text(c, "Nanolight", .{ .size = 44, .weight = .bold, .color = .white, .tracking = -0.5 });
            for (d.outro_lines, 0..) |line, i| {
                ui.key(c, c.print("outro-{d}", .{i}));
                const lf = motion.frame(c, .{ .initial = .{ .opacity = 0, .y = 8 }, .delay = 0.25 + motion.stagger(i, 0.18), .transition = .{ .spring = view.spring } });
                const l = ui.div(c).row().gap(8).itemsCenter().motion(lf);
                defer l.end();
                ui.icon(c, "checkmark", .{ .size = 13, .weight = .bold, .color = .hex(0x30d158) });
                ui.text(c, line, .{ .size = 17, .weight = .medium, .color = ui.Color.white.alpha(0.9), .tabular = true });
            }
            ui.div(c).h(4).end();
            const link = ui.div(c).row().gap(10).itemsCenter();
            defer link.end();
            ui.text(c, "github.com/justrach/nanolight", .{ .size = 14, .mono = true, .color = ui.Color.white.alpha(0.7) });
            ui.text(c, "·", .{ .size = 14, .color = ui.Color.white.alpha(0.5) });
            font.keys(c, "⌘Space", .{ .size = 14, .weight = .semibold, .color = ui.Color.white.alpha(0.85) });
        }
    }

    /// The type reel: black, the word in white as far as it is typed (the
    /// rest laid out unseen, so the letters stand where the whole word
    /// does), a text cursor after it, steady while typing and blinking
    /// after, and the line under it. The word spans about 70% of the width.
    fn specimenDraw(d: *Stage, c: *ui.Context, word: []const u8) void {
        const bg = ui.div(c).absolute().offset(0, 0).size(d.width, d.height).bg(.hex(0x000000));
        bg.end();
        const size = @round(d.width * 0.7 / 4.6);
        const n = @min(d.typed, word.len);
        const row = ui.div(c).absolute().offset(0, d.height * 0.5 - size * 0.75).w(d.width).row().justifyCenter().itemsCenter();
        {
            defer row.end();
            const st: ui.TextStyle = .{ .size = size, .weight = .bold, .color = .white, .tracking = -size * 0.02 };
            ui.text(c, word[0..n], st);
            const since = c.time - d.typed_at;
            const on = n < word.len or @mod(since, 1.0) < 0.55;
            if (n < word.len or since < 4) c.animationFrame();
            ui.div(c).w(@round(size * 0.03)).end();
            ui.div(c).w(@round(size * 0.035)).h(@round(size * 0.78)).bg(ui.Color.white.alpha(if (on) 1 else 0)).end();
            var hidden = st;
            hidden.color = ui.Color.white.alpha(0);
            ui.text(c, word[n..], hidden);
        }
        const in: motion.Motion = .{ .initial = .{ .opacity = 0, .y = 12 }, .transition = .{ .spring = view.spring } };
        if (motion.present(c, "type-line", d.type_line, in)) |f| {
            const l = ui.div(c).absolute().offset(0, d.height * 0.5 + size * 0.62).w(d.width).row().justifyCenter().motion(f);
            defer l.end();
            ui.text(c, "The new typeface of Nanolight.", .{ .size = @round(size * 0.17), .weight = .regular, .color = ui.Color.white.alpha(0.72) });
        }
    }

    /// In by `panel_show`; once hidden, out by `panel_hide`.
    fn panelMotion(shown: bool) motion.Motion {
        var m = if (shown) motions.panel_show.animate(motions.panel_from, .{}) else motions.panel_hide.animate(motions.panel_from, .{});
        m.exit = motions.panel_to;
        return m;
    }

    fn desktop(d: *Stage, c: *ui.Context) void {
        const w = ui.div(c).absolute().offset(0, 0).size(d.width, d.height).bg(.hex(0x203a5c));
        defer w.end();
        const bytes = d.wall orelse return;
        const px = ui.imageSize(c, "wallpaper", bytes) orelse return;
        _ = ui.image(c, .{ .key = "wallpaper", .bytes = bytes, .box = .{ .w = d.width, .h = d.height }, .part = fill(px.w / px.h, d.width / d.height), .radius = 0 });
    }

    /// The middle of a picture `pic` wide for its height that fills a box
    /// `box` wide for its height, as a wallpaper does: cut, never stretched.
    fn fill(pic: f32, box: f32) [4]f32 {
        if (pic > box) {
            const f = box / pic;
            return .{ (1 - f) / 2, 0, (1 + f) / 2, 1 };
        }
        const f = pic / box;
        return .{ 0, (1 - f) / 2, 1, (1 + f) / 2 };
    }

    fn menuBar(d: *Stage, c: *ui.Context) void {
        const bar = ui.div(c).absolute().offset(0, 0).size(d.width, barHeight(d.height)).row().px(18).gap(20).itemsCenter().bg(ui.Color.black.alpha(0.12));
        defer bar.end();
        // The Mac's menu bar, in the Mac's font: Nanosans's U+F8FF isn't Apple's logo.
        const st: ui.TextStyle = .{ .size = 13.5, .weight = .medium, .color = .white, .system_font = true };
        ui.text(c, "\u{F8FF}", .{ .size = 15, .color = .white, .system_font = true });
        ui.text(c, "Finder", .{ .size = 13.5, .weight = .bold, .color = .white, .system_font = true });
        for ([_][]const u8{ "File", "Edit", "View", "Go", "Window", "Help" }) |m| ui.text(c, m, st);
        ui.spacer(c);
        {
            const on = ui.div(c).row().px(6).h(22).itemsCenter().rounded(6).bg(ui.Color.white.alpha(if (d.shown) 0.25 else 0));
            defer on.end();
            ui.icon(c, "magnifyingglass", .{ .size = 13, .weight = .semibold, .color = .white });
        }
        ui.icon(c, "wifi", .{ .size = 14, .weight = .medium, .color = .white });
        ui.icon(c, "battery.75percent", .{ .size = 16, .color = .white });
        ui.text(c, "Sun 1 Nov  9:41", st);
    }

    /// The cover's words, left of the panel.
    fn title(c: *ui.Context, down: f32) void {
        const t = ui.div(c).absolute().offset(64, 168 + down).w(420).column().gap(14);
        defer t.end();
        view.appIcon(c, 96);
        ui.text(c, "Nanolight", .{ .size = 66, .weight = .bold, .color = .white, .tracking = -1.2 });
        ui.text(c, "Every app, math, Grok and X — one keystroke away.", .{ .size = 23, .weight = .medium, .color = ui.Color.white.alpha(0.88), .wrap = true, .line_height = 30 });
        const k = ui.div(c).row().gap(10).pt(8).itemsCenter();
        defer k.end();
        {
            const cap = ui.div(c).row().px(12).h(32).itemsCenter().rounded(9).glass(.{ .tint = ui.Color.black.alpha(0.35) }).border(ui.Color.white.alpha(0.22));
            defer cap.end();
            font.keys(c, "⌘ Space", .{ .size = 15, .weight = .semibold, .color = .white });
        }
        ui.text(c, "· written in Zig, drawn by nanoui", .{ .size = 15, .weight = .medium, .color = ui.Color.white.alpha(0.7) });
    }

    pub fn pressed(d: *Stage, now: f64, key: []const u8) void {
        d.key = key;
        d.key_at = now;
    }
};
