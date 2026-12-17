//! The launcher panel: the query, then what it finds in sections, then a
//! footer naming what Return does. Neutral glass, a hairline rim, 40-point
//! rows, matched letters in the theme's accent. Nothing moves
//! while nothing happens: frames come from keys.
const std = @import("std");
const font = @import("font.zig");
const nanoui = @import("nanoui");
const ui = nanoui.ui;
const motion = ui.motion;
const Index = @import("apps.zig").Index;
const results = @import("results.zig");
const files = @import("files.zig");
const files_view = @import("files_view.zig");
const answers = @import("answers.zig");
const row_window = @import("row_window.zig");
const suggest = @import("suggest.zig");
const text = @import("text.zig");
const settings_view = @import("settings_view.zig");
const SettingsHost = @import("settings_host.zig").SettingsHost;
const browse = @import("browse.zig");
const browse_install = @import("browse_install.zig");
const system = @import("system_commands.zig");
const system_view = @import("system_view.zig");
const carry = @import("carry.zig");
const Row = results.Row;
const personal = @import("personal.zig");
const actions = @import("action_menu.zig");

/// What the panel asks of whatever shows it (the window, or the film).
pub const Host = struct {
    ctx: *anyopaque,
    /// Opens an app's path or a URL.
    open: *const fn (ctx: *anyopaque, target: []const u8) void,
    hide: *const fn (ctx: *anyopaque) void,
    app_action: ?*const fn (ctx: *anyopaque, action: @import("app_actions.zig").Action, path: []const u8) bool = null,
    /// The panel's height changed: a window follows it.
    resize: ?*const fn (ctx: *anyopaque, h: f32) void = null,
    /// A draggable window can return to its default position.
    recenter: ?*const fn (ctx: *anyopaque) void = null,
    /// Request completions, returned through `Nanolight.answered`.
    suggest: ?*const fn (ctx: *anyopaque, query: []const u8) void = null,
    /// Request a currency conversion, returned through `Nanolight.ratesAnswered`.
    rates: ?*const fn (ctx: *anyopaque, amount: f64, from: []const u8, to: []const u8) void = null,
    files: ?*const fn (ctx: *anyopaque, query: []const u8) void = null,
    /// Shows a search's page in the panel, over `webArea`; null takes it
    /// away. Without it, searches open in the browser.
    preview: ?*const fn (ctx: *anyopaque, url: ?[]const u8) void = null,
    /// Starts in-app installation of browse when requested.
    install_browse: ?*const fn (ctx: *anyopaque) void = null,
    /// Settings callbacks; without them, changes are not persisted.
    settings: ?*const SettingsHost = null,
    /// The welcome and Settings share the local update preference.
    auto_updates: ?*const fn (ctx: *anyopaque, on: bool) void = null,
    /// Does a command of the computer's own (system_actions.zig).
    system: ?*const fn (ctx: *anyopaque, id: system.Id) void = null,
    /// Starts or cancels the explicitly requested macOS network test.
    speed_test: ?*const fn (ctx: *anyopaque, start: bool) void = null,
};

pub const width: f32 = 680;

/// The app's icon (icon.png, made smaller), for the panel and the film.
pub const icon_png = @embedFile("icon-256.png");

/// The app's icon, `size` points square.
pub fn appIcon(c: *ui.Context, size: f32) void {
    _ = ui.image(c, .{ .key = "nanolight-icon", .bytes = icon_png, .max_width = size, .max_height = size, .radius = 0, .scale = 2 });
}
pub const header_h = 58;
const row_h = 40;
const calc_h = 92;
const section_h = 24;
pub const footer_h = 38;
const list_pad = 6;
/// The room a window leaves round the panel for its shadow (`Nanolight.margin`).
pub const shadow_margin: f32 = 40;
/// Results grow down from the field up to seven rows under four heads,
/// or eight under two. Beyond that, scroll without resizing the panel.
const max_room: f32 = 7 * row_h + 4 * section_h;
pub const rows_height: f32 = header_h + footer_h + 2 + 2 * list_pad + max_room;
/// The search page and the window behind Settings (672 points on the Mac)
/// keep their own height independent of the results list.
pub const max_height: f32 = 674;

/// A section head travels with its first row. Use the same measurements
/// for the footer's position and for deciding which whole rows fit.
const ListLayout = struct {
    heights: [results.max_rows]f32 = undefined,
    room: f32 = 0,

    fn measure(res: *const results.Results) ListLayout {
        var layout: ListLayout = .{};
        for (res.slice(), 0..) |r, i| {
            const row: f32 = if (r.kind == .calc or r.kind == .currency) calc_h else row_h;
            const head: f32 = if (res.section(i) != null) section_h else 0;
            layout.heights[i] = row + head;
            layout.room += layout.heights[i];
        }
        layout.room = @min(layout.room, max_room);
        return layout;
    }

    fn panelHeight(layout: *const ListLayout) f32 {
        // With no suggestions only the footer's divider remains.
        if (layout.room == 0) return header_h + footer_h + 1;
        return header_h + footer_h + 2 + 2 * list_pad + layout.room;
    }
};

/// Where a search's page goes in a panel `h` tall: from `y` down from its
/// top, `h` tall, between the header and the footer, the panel's width.
pub fn webArea(h: f32) struct { y: f32, h: f32 } {
    return .{ .y = header_h + 1, .h = @max(0, h - header_h - footer_h - 2) };
}
/// The film's and the promo's spring (motions.zig names every motion).
pub const spring = motions.film_spring;
const motions = @import("motions.zig");

pub const Palette = @import("palette.zig").Palette;
pub const palette = @import("palette.zig").palette;
pub const Theme = @import("palette.zig").Theme;

pub const Nanolight = struct {
    index: *Index,
    query: ui.TextBuffer = .{},
    res: results.Results = .{},
    sel: usize = 0,
    /// The query the rows were built for.
    built: u64 = 1,
    host: ?Host = null,
    /// Draws its own Liquid Glass (over a desktop nanoui painted, as the
    /// film does); otherwise the window's system glass is under it.
    own_glass: bool = false,
    /// Clear room round the panel in its window, for its shadow.
    margin: f32 = 0,
    /// The window fades in as it shows, the system's glass with it
    /// (panel_mac.zig): the panel has no entrance of its own (issue #9).
    window_fades: bool = false,
    /// Return sends a Google search to the browser and ⌘↩ shows it in
    /// the panel, the other way round from the default (issue #10).
    searches_out: bool = false,
    /// Claude's row is listed, under Grok's (`nanolight.claude`).
    claude_on: bool = false,
    /// The panel's tint, chosen in Settings (`nanolight.theme`).
    theme: Theme = .system,
    /// Each showing gets a new one: the panel comes in again.
    shown: u32 = 0,
    copied_at: f64 = -10,
    kv: ?nanoui.kv.Store = null,
    library: personal.Library = .{},
    actions: actions.Menu = .{},
    spans: [results.max_rows][16]ui.Span = undefined,
    url_buf: [1024]u8 = undefined,
    last_h: f32 = 0,
    /// Counts the lists shown.
    list_gen: u32 = 0,
    /// The rows of a long list in view.
    in_view: row_window.Window = .{},
    /// The query as it was shown: selected, so no completion after it yet.
    revealed: u64 = 0,
    /// Said in the footer in place of the name ("Updated to 0.1.3"), if set.
    note: []const u8 = "",
    /// The first-run welcome, drawn while it is active.
    onboard: ?*@import("onboard.zig").Onboard = null,
    /// Local file search is opt-in on this Mac.
    files_on: bool = false,
    found: files.List = .{},
    auto_updates: bool = false,
    /// Google's completions: whether to ask, those listed, the answers.
    suggest_on: bool = true,
    web: suggest.List = .{},
    cache: suggest.Cache = .{},
    /// Currency: last answer, cache, and whether a fetch is out / failed.
    fx: ?@import("currency.zig").Answer = null,
    fx_cache: @import("currency.zig").Cache = .{},
    fx_pending: bool = false,
    fx_failed: bool = false,
    /// A search's page is in the panel, for the query as it was then.
    previewing: bool = false,
    preview_q: u64 = 0,
    preview_buf: [1024]u8 = undefined,
    preview_url: []const u8 = "",
    /// Settings, drawn in the panel in place of the rows.
    settings_ui: settings_view.Settings = .{},
    ext: ?*@import("raycast_view.zig").Ext = null,
    /// browse companion state: live index, installed flag, toggle, installer progress.
    browse_index: ?*const browse.Index = null,
    browse_installed: bool = false,
    browse_on: bool = true,
    browse_installer: ?*const browse_install.State = null,
    browse_url_buf: [browse.max_url_len]u8 = undefined,
    /// "Restart?", asked in the panel in place of the rows (system_view.zig).
    confirm: system_view.Confirm = .{},
    /// Apple's speed test, started only when its result row is activated.
    speed_status: @import("network_quality.zig").Status = .idle,
    speed_metrics: ?@import("network_quality.zig").Metrics = null,
    speed_failure: @import("network_quality.zig").Failure = .start_failed,
    speed_copied_at: f64 = -10,
    speed_ignore_return: bool = false,
    /// The last answer taken, by Return or Tab, which the next calculation
    /// can go on from (carry.zig). In memory only: it outlives hiding the
    /// panel, not quitting, and is never written or synced.
    last: ?carry.Last = null,
    /// What the query goes on from: `last` as it was when the query was
    /// typed, so taking an answer, or showing the panel again, doesn't
    /// change the one on screen ("* 2" stays 3,072 × 2).
    base: ?carry.Last = null,
    base_for: u64 = 0,
    /// The answer Tab put in the field, as it was put: not asked of Google.
    carried: u64 = 0,
    /// The caret was at the end of the query, nothing selected, last frame.
    at_end: bool = false,

    pub fn useBrowse(s: *const Nanolight) bool {
        return s.browse_installed and s.browse_on;
    }

    pub fn goBrowser(s: *Nanolight, target: []const u8) void {
        if (s.useBrowse()) {
            s.go(browse.openUrl(&s.browse_url_buf, target));
        } else {
            s.go(target);
        }
    }

    fn findBrowseApp(s: *const Nanolight) ?u32 {
        return s.index.findPath("/Applications/browse.app") orelse s.index.find("browse");
    }

    /// Called as it is shown: the query selected, the keys its own.
    pub fn reveal(s: *Nanolight) void {
        s.dismissSpeedTest();
        s.back();
        s.settings_ui.hide();
        s.actions.mode = .closed;
        s.confirm.id = null;
        s.shown +%= 1;
        // Suggestions follow what was opened since, and the lift from use
        // has faded to now (one clock read, not one a key).
        s.index.ageNow();
        s.built = 1;
        s.revealed = std.hash.Wyhash.hash(0, s.query.text());
        s.query.want_selection = .{ 0, s.query.text().len };
        s.query.focus();
    }

    /// The panel's height for what it shows.
    pub fn height(s: *const Nanolight) f32 {
        if (s.settings_ui.open) return settings_view.height;
        if (s.ext) |e| if (e.open) return e.height();
        if (s.confirm.id != null) return system_view.height;
        if (s.actions.mode != .closed) return s.actions.height(s);
        if (s.speed_status != .idle) return @import("network_quality_view.zig").height;
        if (s.previewing) return max_height;
        return ListLayout.measure(&s.res).panelHeight();
    }

    /// The window's view: the panel, `margin` in from the window's edges.
    pub fn view(s: *Nanolight, c: *ui.Context) void {
        ui.key(c, c.print("panel-{d}", .{s.shown}));
        // On the Mac the window fades in instead (panel_mac.zig, issue #9).
        const f = if (s.window_fades) motion.Frame{} else motions.enter(c, motions.panel_show, motions.panel_from);
        const root = ui.div(c).wFull().p(s.margin).motion(f);
        defer root.end();
        s.panel(c);
    }

    pub fn panel(s: *Nanolight, c: *ui.Context) void {
        const p = palette(c.theme.dark, s.theme);
        const shell = ui.div(c).column().w(width).rounded(s.theme.radius()).border(p.hair).clip();
        if (s.own_glass) {
            _ = shell.glass(.{ .tint = @import("palette.zig").tint(c.theme.dark, s.theme) })
                .shadows(&.{ .{ .color = .{ .a = 0.22 }, .blur = 4, .y = 1 }, .{ .color = .{ .a = 0.28 }, .blur = 40, .y = 18 } });
        } else {
            // The system's shadow is off (its outline drew a black ring
            // round the panel): this one is soft, and outside the panel
            // only, so the glass under it stays clear.
            _ = shell.bg(p.fill).shadows(&.{
                .{ .color = .{ .a = 0.16 }, .blur = 3, .y = 1, .knockout = true },
                .{ .color = .{ .a = 0.24 }, .blur = 28, .y = 12, .knockout = true },
            });
        }
        defer shell.end();
        if (s.onboard) |o| if (o.active) {
            const h = s.follow(o.height());
            const body = ui.div(c).column().wFull().h(h).clip();
            defer body.end();
            o.view(c, s, p);
            return;
        };
        if (s.settings_ui.open) return s.settings_ui.inPanel(c, s, p);
        // A Raycast extension's command, while it runs (raycast_view.zig).
        if (s.ext) |e| if (e.open) return e.panel(c, s, p);
        if (s.confirm.id) |id| return system_view.panel(c, s, p, id);
        var dismissed_speed_test = false;
        if (s.speed_status != .idle) {
            @import("network_quality_view.zig").keys(s, c);
            if (s.speed_status == .idle) {
                // Escape belongs to the test: return to the same focused query,
                // without letting it clear the query or hide the launcher.
                dismissed_speed_test = true;
            } else {
                const h = s.follow(s.height());
                const body = ui.div(c).column().wFull().h(h).clip();
                defer body.end();
                return @import("network_quality_view.zig").panel(c, s, p);
            }
        }

        if (!s.previewing and c.shortcut(.{ .key = 'k', .cmd = true })) {
            if (s.actions.mode == .closed) s.actions.show(s) else s.actions.close(s);
        }
        if (s.actions.mode != .closed) return s.actions.panel(s, c, p);
        if (!dismissed_speed_test) s.keys(c);
        const submitted = s.header(c, p);
        s.rebuild();
        // Typing takes the page away: the rows are for the new words.
        if (s.previewing and std.hash.Wyhash.hash(0, s.query.text()) != s.preview_q) s.back();
        if (submitted) s.activate(c);
        // A command opened by Return takes over next frame. Size this one
        // to the rows still being drawn, or the page replacing them now.
        const layout = ListLayout.measure(&s.res);
        const h = s.follow(if (s.previewing) max_height else layout.panelHeight());
        {
            const body = ui.div(c).column().wFull().h(h - header_h).clip();
            defer body.end();
            if (s.previewing) {
                // Under the page, until it draws.
                ui.div(c).wFull().h(1).bg(p.hair).end();
                const wait = ui.div(c).wFull().h(webArea(h).h).center();
                defer wait.end();
                ui.text(c, "Searching Google…", .{ .size = 13, .color = p.sub.alpha(0.8) });
            } else if (s.res.n > 0) {
                ui.div(c).wFull().h(1).bg(p.hair).end();
                s.list(c, p, &layout);
            }
            ui.spacer(c);
            s.footer(c, p);
        }
    }

    /// The panel's height: `target`, at once, as the rows it fits are there
    /// at once (easing to it only made each key wait); a window follows it.
    pub fn follow(s: *Nanolight, target: f32) f32 {
        const h = @min(target, max_height);
        if (s.host) |host| if (host.resize) |f| if (@abs(h - s.last_h) > 0.25) {
            s.last_h = h;
            f(host.ctx, h);
        };
        return h;
    }

    /// Arrows, ^N/^P and Escape, before the field sees them.
    fn keys(s: *Nanolight, c: *ui.Context) void {
        const S = ui.Shortcut;
        if (s.previewing) {
            if (c.shortcut(.{ .key = S.enter, .cmd = true })) s.go(s.preview_url);
            if (c.shortcut(.{ .key = S.escape })) s.back();
            return;
        }
        // ⌘,: Settings, as on the Mac. The comma never reaches the field.
        if (c.shortcut(.{ .key = ',', .cmd = true })) return s.openSettings();
        // ⌘↩: a search in the browser rather than in the panel.
        if (c.shortcut(.{ .key = S.enter, .cmd = true })) s.activateOut(c);
        // Tab takes the faint completion, as → does; on an answer, both put
        // its number in the field to type on from (no completion is drawn
        // there, so neither key meant anything on it before).
        const more = s.completion();
        if (!files_view.takeOnTab(s, c)) {
            if (s.answer()) |a| {
                if (c.shortcut(.{ .key = S.tab })) s.carryOn(a);
                if (s.rightAtEnd(c)) {
                    c.input.ops = &.{};
                    s.carryOn(a);
                }
            } else if (more.len > 0 and c.shortcut(.{ .key = S.tab })) s.take(more);
        }
        const n = s.res.n;
        if (c.shortcut(.{ .key = S.down }) or c.shortcut(.{ .key = 'n', .ctrl = true })) {
            if (n > 0) s.sel = (s.sel + 1) % n;
        }
        if (c.shortcut(.{ .key = S.up }) or c.shortcut(.{ .key = 'p', .ctrl = true })) {
            if (n > 0) s.sel = (s.sel + n - 1) % n;
        }
        // ⌘1…⌘9: the row of that number, at once.
        for (0..@min(n, 9)) |k| if (c.shortcut(.{ .key = @intCast('1' + k), .cmd = true })) {
            s.sel = k;
            s.activate(c);
        };
        if (c.shortcut(.{ .key = S.escape })) {
            if (s.query.text().len > 0) s.query.clear() else if (s.host) |h| h.hide(h.ctx);
        }
    }

    /// Only the bar itself moves the window. Its children (the field and
    /// Settings button) take their own presses, including double-clicks.
    fn dragBar(s: *Nanolight, c: *ui.Context, bar: ui.Div) void {
        const host = s.host orelse return;
        const recenter = host.recenter orelse return;
        const focus = c.focus;
        const hit = bar.windowDrag().interaction();
        c.focus = focus;
        if (c.hot == hit.id) {
            c.cursor = .open_hand;
            c.help(bar.index, "Drag to move · Double-click to reset position");
        }
        if (hit.double_clicked) recenter(host.ctx);
    }

    fn header(s: *Nanolight, c: *ui.Context, p: Palette) bool {
        const bar = ui.div(c).row().wFull().h(header_h).px(18).gap(12).itemsCenter();
        defer bar.end();
        s.dragBar(c, bar);
        // The theme's glyph, in its hue; System's grey lens otherwise.
        ui.icon(c, s.theme.glyph(), .{ .size = 19, .weight = .medium, .color = s.theme.hue(c.theme.dark) orelse p.sub, .frame = 22 });
        s.rebuild();
        const r = ui.textField(c, &s.query, .{
            .suggestion = s.completion(),
            .bare = true,
            .size = s.theme.fieldSize(),
            .width = .fill,
            .placeholder = "Search apps, do math, ask Grok…",
            .placeholder_color = p.sub,
            .color = p.text,
        });
        // As shown the query is all selected (`revealed`): → only collapses it.
        s.at_end = r.caret == s.query.text().len and std.hash.Wyhash.hash(0, s.query.text()) != s.revealed;
        return r.submitted;
    }

    /// The selected row's answer, as it would be carried on: the math row's,
    /// or a currency row's once its rate is in.
    fn answer(s: *const Nanolight) ?carry.Last {
        if (s.res.n == 0) return null;
        return switch (s.res.rows[@min(s.sel, s.res.n - 1)].kind) {
            .calc => s.res.value,
            .currency => if (s.fx) |a| .{ .value = a.value } else null,
            else => null,
        };
    }

    /// → alone this frame, the caret at the end with nothing selected, as
    /// the field takes a completion.
    fn rightAtEnd(s: *const Nanolight, c: *ui.Context) bool {
        const ops = c.input.ops;
        if (!s.at_end or ops.len != 1) return false;
        return switch (ops[0]) {
            .command => |cmd| cmd == .move_right,
            else => false,
        };
    }

    /// The answer's number in the field, as Return copies it, the caret
    /// after it: the next calculation starts from it. It is the last answer now.
    fn carryOn(s: *Nanolight, a: carry.Last) void {
        s.last = a;
        var buf: [64]u8 = undefined;
        const t = carry.plain(&buf, a);
        s.query.set(t);
        s.carried = std.hash.Wyhash.hash(0, t);
    }

    /// `q` goes on from the last answer, or is the answer Tab put there:
    /// math of the user's own, not words for Google or the files.
    pub fn continues(s: *const Nanolight, q: []const u8) bool {
        return std.hash.Wyhash.hash(0, q) == s.carried or carry.continues(q, s.base);
    }

    /// What the query is the start of, drawn faintly after the caret; →
    /// or Tab takes it. The top app's name when one is listed first ("saf"
    /// → "ari"), else Google's first completion that goes on from the
    /// words ("liquid gl" → "ass"), so it is one key away, not a walk
    /// down the rows. Return never takes it: Return is the selected row.
    fn completion(s: *const Nanolight) []const u8 {
        const q = s.query.text();
        if (q.len == 0 or s.res.n == 0 or std.hash.Wyhash.hash(0, q) == s.revealed) return "";
        const r = s.res.rows[0];
        if (r.kind == .app) {
            const name = s.index.apps.items[r.app].name;
            if (name.len <= q.len or !text.utf8StartsWithFold(name, q)) return "";
            return name[q.len..];
        }
        if (r.kind != .search_web) return "";
        for (0..s.web.n) |i| {
            const w = s.web.get(i);
            if (w.len > q.len and text.utf8StartsWithFold(w, q)) return w[q.len..];
        }
        return "";
    }

    fn take(s: *Nanolight, more: []const u8) void {
        var buf: [suggest.max_len * 2]u8 = undefined;
        const q = s.query.text();
        if (q.len + more.len > buf.len) return;
        @memcpy(buf[0..q.len], q);
        @memcpy(buf[q.len..][0..more.len], more);
        const len = q.len + more.len;
        s.query.set(buf[0..len]);
        s.query.want_selection = .{ len, len };
    }

    /// Rebuild changed queries, asking for missing completions.
    pub fn rebuild(s: *Nanolight) void {
        const q = s.query.text();
        const h = std.hash.Wyhash.hash(0, q);
        if (h == s.built) return;
        s.built = h;
        // "Copied" was the last answer's: new words end it at once.
        s.copied_at = -10;
        // New words go on from the newest answer taken; the same words
        // (shown again) from the one they did.
        if (h != s.base_for) {
            s.base = s.last;
            s.base_for = h;
        }
        if (h != s.carried) s.carried = 0;
        const local = s.library.exact(q) != null;
        if (local) s.found.deinit() else files_view.rebuild(s);
        const was = s.web;
        s.web.n = 0;
        const currency = @import("currency.zig");
        s.fx = null;
        s.fx_pending = false;
        s.fx_failed = false;
        // An explicit alias or quicklink never asks a suggestion provider.
        if (local) {
            s.fill();
            s.sel = 0;
            return;
        }
        if (currency.parse(q)) |fxq| {
            if (s.fx_cache.get(fxq)) |a| {
                s.fx = a;
            } else if (s.host) |host| {
                if (host.rates) |ask| {
                    s.fx_pending = true;
                    ask(host.ctx, fxq.amount, fxq.fromSlice(), fxq.toSlice());
                } else s.fx_failed = true;
            } else s.fx_failed = true;
        }
        if (s.host) |host| if (host.suggest) |ask| if (s.suggest_on and suggest.eligible(q) and @import("calc.zig").eval(q) == null and @import("currency.zig").parse(q) == null and @import("units.zig").parse(q) == null and !s.continues(q)) {
            if (!s.cache.lookup(q, &s.web)) {
                answers.hold(&s.web, &was, q);
                ask(host.ctx, q);
            }
        };
        s.fill();
        // The first row: an app, the answer, or the search for what was
        // typed; never a completion nobody picked (they come after it).
        s.sel = 0;
    }

    pub fn fill(s: *Nanolight) void {
        s.list_gen +%= 1;
        var sug: [results.max_apps]u32 = undefined;
        // Only an empty query lists them (results.zig): not worked out per key.
        const ns = if (std.mem.trim(u8, s.query.text(), " ").len == 0) s.index.suggestions(&sug) else 0;
        var web: [suggest.max_rows][]const u8 = undefined;
        s.res.claude = s.claude_on;
        s.res.browse_installed = s.browse_installed;
        s.res.browse_on = s.browse_on;
        s.res.base = s.base;
        s.res.buildWithBrowse(s.query.text(), s.index, sug[0..ns], s.web.slices(&web), &s.found, s.browse_index);
        s.library.apply(&s.res, s.index, s.query.text());
        if (s.res.n > 0 and s.res.rows[0].kind == .currency) {
            if (s.fx) |a| {
                s.res.answer = @import("currency.zig").format(&s.res.answer_buf, a.value, true);
                s.res.hex = @import("currency.zig").note(&s.res.hex_buf, a);
            } else if (s.fx_pending) {
                s.res.answer = "…";
                s.res.hex = "Fetching rates";
            } else {
                s.res.answer = "—";
                s.res.hex = "Rates unavailable";
            }
        }
    }

    pub const answered = answers.answered;
    pub const unanswered = answers.unanswered;
    pub const filesAnswered = files_view.filesAnswered;

    /// A rate for `amount from→to` landed: keep it and redraw if still typed.
    pub fn ratesAnswered(s: *Nanolight, amount: f64, from: []const u8, to: []const u8, a: @import("currency.zig").Answer) void {
        s.fx_cache.put(a);
        const q = @import("currency.zig").parse(s.query.text()) orelse return;
        if (q.amount != amount or !std.mem.eql(u8, q.fromSlice(), from) or !std.mem.eql(u8, q.toSlice(), to)) return;
        s.fx = a;
        s.fx_pending = false;
        s.fx_failed = false;
        s.fill();
    }

    /// The rate ask failed or was empty: keep an honest empty answer.
    pub fn ratesFailed(s: *Nanolight, amount: f64, from: []const u8, to: []const u8) void {
        const q = @import("currency.zig").parse(s.query.text()) orelse return;
        if (q.amount != amount or !std.mem.eql(u8, q.fromSlice(), from) or !std.mem.eql(u8, q.toSlice(), to)) return;
        s.fx = null;
        s.fx_pending = false;
        s.fx_failed = true;
        s.fill();
    }

    fn list(s: *Nanolight, c: *ui.Context, p: Palette, layout: *const ListLayout) void {
        const room = layout.room;
        const box = ui.div(c).column().wFull().h(room + 2 * list_pad).p(list_pad);
        defer box.end();
        const rows = s.res.slice();
        const heights = layout.heights[0..rows.len];
        // Nothing scrolls here, so the wheel comes to the view.
        c.wants_wheel = true;
        s.in_view.update(heights, s.sel, s.list_gen, room, c.input.scroll.y, c.input.precise);
        const first = s.in_view.first;
        const after = row_window.end(heights, first, room);
        for (rows[first..after], first..) |r, i| {
            if (s.res.section(i)) |name| {
                const head = ui.div(c).row().wFull().h(section_h).px(12).itemsCenter();
                defer head.end();
                ui.text(c, name, .{ .size = 11.5, .weight = .semibold, .color = p.sub });
            }
            s.row(c, p, i, r);
        }
        // More than fits: where the rows in view are in the list.
        if (after - first < rows.len) {
            const per = room / @as(f32, @floatFromInt(rows.len));
            ui.div(c).absolute().offset(width - list_pad * 2 + 1, per * @as(f32, @floatFromInt(first))).w(3)
                .h(per * @as(f32, @floatFromInt(after - first))).roundedFull().bg(p.sub.alpha(0.35)).end();
        }
    }

    fn row(s: *Nanolight, c: *ui.Context, p: Palette, i: usize, r: Row) void {
        const big = r.kind == .calc or r.kind == .currency;
        const d = ui.div(c).row().wFull().h(if (big) calc_h else row_h).px(10).gap(12).itemsCenter().control();
        defer d.end();
        if (i == s.sel) _ = d.rounded(10).bg(if (big) p.sel else s.theme.resultSelection(c.theme, p)).border(p.rim);
        if (d.clicked()) {
            s.sel = i;
            s.activate(c);
        }
        if (r.kind == .calc or r.kind == .currency) return s.calcCard(c, p);
        s.tile(c, p, r);
        const q = s.query.text();
        const title: ui.TextStyle = .{ .size = 14, .weight = .medium, .color = p.text, .truncate = .ellipsis };
        const detail: ui.TextStyle = .{ .size = 12, .color = p.sub, .truncate = .ellipsis };
        switch (r.kind) {
            .calc, .currency => unreachable,
            .app => {
                const a = s.index.apps.items[r.app];
                ui.richText(c, a.name, s.highlight(c, i, r, p), title);
                if (s.library.find(.{ .kind = .app, .target = a.path, .name = a.name })) |j| {
                    const alias = s.library.items[j].keyword;
                    if (alias.len > 0) font.kbd(c, alias);
                }
                // Keep locations that distinguish an app (Utilities, a suite),
                // not the generic Mac and Linux labels on every row.
                if (a.folder.len > 0 and !std.mem.eql(u8, a.folder, "Applications") and !std.mem.eql(u8, a.folder, "Application"))
                    ui.text(c, a.folder, detail);
            },
            .pane => ui.richText(c, @import("settings_panes.zig").all[r.app].name, s.highlight(c, i, r, p), title),
            .system => ui.richText(c, system.all[r.app].name, s.highlight(c, i, r, p), title),
            .speed_test => {
                ui.text(c, "Internet Speed Test", title);
                ui.text(c, "Download, upload & latency · uses internet data", detail);
            },
            .file => files_view.row(s, c, p, i, r),
            .saved => {
                const item = s.library.items[r.app];
                const terms = personal.Library.terms(q);
                if (terms.len > 0) ui.textf(c, title, "Search {s} for “{s}”", .{ item.name, terms }) else ui.text(c, item.name, title);
                if (item.kind == .quicklink) font.kbd(c, item.keyword) else ui.text(c, item.target, detail);
            },
            .browse_tab => {
                const hit = s.res.browse_hits[r.hit];
                const tab = s.browse_index.?.tabs[hit.index];
                const sub = if (tab.space_name.len > 0)
                    c.print("{s} · {s}", .{ tab.space_name, if (tab.host.len > 0) tab.host else "browse" })
                else if (tab.host.len > 0)
                    tab.host
                else
                    "browse Tab";
                s.browserTitle(c, p, i, r, tab.title, sub);
            },
            .browse_bookmark => {
                const hit = s.res.browse_hits[r.hit];
                const bm = s.browse_index.?.bookmarks[hit.index];
                s.browserTitle(c, p, i, r, bm.title, if (bm.host.len > 0) bm.host else "browse Bookmark");
            },
            .browse_bang => {
                const m = s.res.browse_bang.?;
                if (m.terms.len > 0) {
                    ui.textf(c, title, "Search {s} for “{s}”", .{ m.shortcut.name, m.terms });
                } else {
                    ui.textf(c, title, "Search {s}", .{m.shortcut.name});
                }
                ui.textf(c, detail, "!{s} · browse", .{m.shortcut.keyword});
            },
            .ask_browse => {
                ui.textf(c, title, "Ask Codegraff “{s}”", .{std.mem.trim(u8, q, " ")});
                ui.text(c, "browse Agent", detail);
            },
            .install_browse => {
                var st_buf: [160]u8 = undefined;
                const status = if (s.browse_installer) |st| switch (st.currentPhase()) {
                    .idle => "Install browse",
                    else => st.statusText(&st_buf),
                } else "Install browse";
                ui.text(c, status, title);
                ui.text(c, "Signed macOS browser · Codegraff built in", detail);
            },
            .settings => {
                ui.text(c, "Nanolight Settings", title);
                ui.text(c, "Shortcut, sync, updates", detail);
            },
            .suggest => {
                const w = s.web.get(r.web);
                ui.richText(c, w, s.added(i, w, p), .{ .size = 14, .color = p.text.alpha(0.82), .truncate = .ellipsis });
            },
            .ask_grok, .ask_claude, .search_x, .search_web => {
                const verb = switch (r.kind) {
                    .ask_grok => "Ask Grok",
                    .ask_claude => "Ask Claude",
                    .search_x => "Search X for",
                    else => "Search Google for",
                };
                ui.textf(c, title, "{s} “{s}”", .{ verb, std.mem.trim(u8, q, " ") });
                switch (r.kind) {
                    .ask_grok => ui.text(c, "grok.com", detail),
                    .ask_claude => ui.text(c, "claude.ai", detail),
                    .search_x => ui.text(c, "x.com · Latest", detail),
                    else => {}, // Google already has its own heading.
                }
            },
        }
        ui.spacer(c);
        // Reserve the action's width even on an unselected row. A long title
        // then ends at the same letter as the selection moves past it.
        const keys_box = ui.div(c).row().minW(72).itemsCenter().justifyEnd().gap(6);
        defer keys_box.end();
        if (i == s.sel) {
            const act = switch (r.kind) {
                .app, .file, .saved, .settings, .pane, .browse_bookmark => "Open",
                .browse_tab => "Switch",
                .install_browse => "Install",
                .speed_test => "Run Speed Test",
                .system => "Run",
                else => "Go",
            };
            const action: ui.TextStyle = .{ .size = 12, .weight = .medium, .color = p.text };
            ui.text(c, act, action);
            font.keys(c, "↩", action);
        } else if (i < 9) font.keysf(c, .{ .size = 12, .weight = .medium, .color = p.sub, .tabular = true }, "{s}{d}", .{ results.mod, i + 1 });
    }

    fn calcCard(s: *Nanolight, c: *ui.Context, p: Palette) void {
        const copied = motions.notice(c, s.copied_at, motions.copied_hold, motions.notice_fade);
        @import("calc_card.zig").draw(c, p, s.query.text(), &s.res, copied);
    }

    /// The row's picture: the app's icon, or a symbol on a quiet tile.
    fn tile(s: *Nanolight, c: *ui.Context, p: Palette, r: Row) void {
        // A pane: System Settings' own icon; Ask Codegraff / bangs: browse's icon when indexed.
        const browse_app = if (r.kind == .ask_browse or r.kind == .browse_bang) s.findBrowseApp() else null;
        const app = if (r.kind == .pane) s.index.find("System Settings") else if (r.kind == .app) r.app else browse_app;
        if (app) |a| if (s.index.icon(a)) |png| {
            const box = ui.div(c).size(26, 26).center();
            defer box.end();
            _ = ui.image(c, .{ .key = s.index.apps.items[a].path, .bytes = png, .max_width = 26, .max_height = 26, .radius = 0, .scale = 1 });
            return;
        };
        if (r.kind == .file) return files_view.tile(s, c, p, r);
        const big = r.kind == .calc or r.kind == .currency;
        const side: f32 = if (big) 34 else 26;
        const box = ui.div(c).size(side, side).rounded(if (big) 9 else 7).bg(p.tile).center();
        defer box.end();
        if (r.kind == .search_x) {
            ui.text(c, "𝕏", .{ .size = 15, .weight = .bold, .color = p.text });
            return;
        }
        if (r.kind == .system) return ui.icon(c, system.all[r.app].icon, .{ .size = 13, .weight = .medium, .color = p.text });
        ui.icon(c, switch (r.kind) {
            .calc => "plus.forwardslash.minus",
            .currency => "plus.forwardslash.minus",
            .saved => if (s.library.items[r.app].kind == .file) "doc" else "globe",
            .browse_tab => "macwindow",
            .browse_bookmark => "bookmark.fill",
            .browse_bang => "magnifyingglass",
            .ask_browse => "sparkles",
            .install_browse => "arrow.down.circle.fill",
            .ask_grok => "sparkles",
            .ask_claude => "sun.max",
            .search_web => "globe",
            .suggest => "magnifyingglass",
            .speed_test => "speedometer",
            .settings => "gearshape",
            else => "app.dashed",
        }, .{ .size = if (big) 16 else 13, .weight = .medium, .color = p.text });
    }

    /// A browser hit can be in the host rather than the title. Give each
    /// its own line so a long page title never crowds out the address.
    fn browserTitle(s: *Nanolight, c: *ui.Context, p: Palette, i: usize, r: Row, name: []const u8, source: []const u8) void {
        const lines = ui.div(c).column().itemsStart();
        defer lines.end();
        ui.richText(c, name, s.highlight(c, i, r, p), .{ .size = 14, .weight = .medium, .color = p.text, .line_height = 17, .truncate = .ellipsis });
        const style: ui.TextStyle = .{ .size = 11.5, .color = p.sub, .line_height = 15, .truncate = .ellipsis };
        const q = std.mem.trim(u8, s.query.text(), " ");
        const at = std.ascii.findIgnoreCase(source, q) orelse return ui.text(c, source, style);
        ui.richText(c, source, &.{.{ .start = @intCast(at), .end = @intCast(at + q.len), .color = s.matchColor(c, p), .weight = .semibold }}, style);
    }

    /// Pull the accent toward the foreground for contrast on glass, in
    /// particular for light hues like Amber.
    fn matchColor(s: *const Nanolight, c: *ui.Context, p: Palette) ui.Color {
        const accent = s.theme.hue(c.theme.dark) orelse c.theme.accent;
        return accent.mix(p.text, if (c.theme.dark) 0.52 else 0.36);
    }

    pub fn highlight(s: *Nanolight, c: *ui.Context, i: usize, r: Row, p: Palette) []const ui.Span {
        const hits = r.match.matched();
        const color = s.matchColor(c, p);
        var n: usize = 0;
        var k: usize = 0;
        while (k < hits.len and n < s.spans[i].len) {
            var end = k + 1;
            while (end < hits.len and hits[end] == hits[end - 1] + 1) end += 1;
            s.spans[i][n] = .{ .start = hits[k], .end = @as(u32, hits[end - 1]) + 1, .color = color, .weight = .bold };
            n += 1;
            k = end;
        }
        return s.spans[i][0..n];
    }

    /// A completion as a search box shows it: the words typed plain, what
    /// it adds stronger.
    fn added(s: *Nanolight, i: usize, w: []const u8, p: Palette) []const ui.Span {
        const q = std.mem.trim(u8, s.query.text(), " ");
        if (q.len == 0 or w.len <= q.len or !text.utf8StartsWithFold(w, q)) return &.{};
        s.spans[i][0] = .{ .start = @intCast(q.len), .end = @intCast(w.len), .color = p.text, .weight = .semibold };
        return s.spans[i][0..1];
    }

    fn footer(s: *Nanolight, c: *ui.Context, p: Palette) void {
        ui.div(c).wFull().h(1).bg(p.hair).end();
        const bar = ui.div(c).row().wFull().h(footer_h).px(16).gap(8).itemsCenter();
        defer bar.end();
        s.dragBar(c, bar);
        appIcon(c, 16);
        const status: ui.TextStyle = .{ .size = 12, .weight = .medium, .color = p.sub, .tabular = true, .truncate = .ellipsis };
        if (s.note.len == 0 and !s.previewing and !s.res.suggested) {
            ui.textf(c, status, "Nanolight · {d} {s}", .{ s.res.n, if (s.res.n == 1) "result" else "results" });
        } else {
            ui.textf(c, status, "{s} · {d} apps", .{ if (s.note.len > 0) s.note else "Nanolight", s.index.apps.items.len });
        }
        ui.spacer(c);
        {
            ui.key(c, "settings-gear");
            const g = ui.div(c).size(26, 26).rounded(7).center().control();
            defer g.end();
            _ = g.bg(motion.hoverBlend(c, "gear", g.hovered(), p.sel.alpha(0), p.sel));
            if (g.clicked()) s.openSettings();
            ui.icon(c, "gearshape", .{ .size = 13, .weight = .medium, .color = p.sub });
            ui.text(c, "Settings", .{ .size = 1, .color = p.sub.alpha(0) });
        }
        if (s.previewing) {
            ui.text(c, if (s.useBrowse()) "Open in browse" else "Open in Browser", .{ .size = 12, .weight = .medium, .color = p.text.alpha(0.85) });
            font.kbd(c, results.mod ++ "↩");
            ui.div(c).w(1).h(14).bg(p.hair).end();
            ui.text(c, "Back", .{ .size = 12, .color = p.sub.alpha(0.8) });
            font.kbd(c, "esc");
            return;
        }
        {
            const button = ui.div(c).row().itemsCenter().h(26).gap(6).px(5).rounded(7).control();
            defer button.end();
            if (button.hovered()) _ = button.bg(p.sel);
            if (button.clicked()) {
                s.actions.show(s);
                c.animationFrame();
            }
            ui.text(c, "Actions", .{ .size = 12, .weight = .medium, .color = p.sub });
            font.kbd(c, results.mod ++ "K");
        }
        ui.div(c).w(1).h(14).bg(p.hair).end();
        if (s.res.n > 0) {
            ui.text(c, s.res.rows[@min(s.sel, s.res.n - 1)].kind.action(), .{ .size = 12, .weight = .medium, .color = p.text });
            font.kbd(c, "↩");
            ui.div(c).w(1).h(14).bg(p.hair).end();
        }
        if (s.answer() != null) {
            ui.text(c, "Use Answer", .{ .size = 12, .color = p.sub });
            font.kbd(c, "⇥");
            ui.div(c).w(1).h(14).bg(p.hair).end();
        }
        ui.text(c, if (s.query.text().len > 0) "Clear" else "Close", .{ .size = 12, .color = p.sub });
        font.kbd(c, "esc");
    }

    /// Return on the selected row.
    pub fn activate(s: *Nanolight, c: *ui.Context) void {
        if (s.res.n == 0) return;
        const r = s.res.rows[@min(s.sel, s.res.n - 1)];
        switch (r.kind) {
            // The panel stays, the calculation on it, and the answer is
            // the last one: the next can go on from it.
            .calc, .currency => {
                const a = s.answer() orelse return;
                var buf: [64]u8 = undefined;
                c.clipboard.write(c.clipboard.ctx, carry.plain(&buf, a));
                s.last = a;
                s.copied_at = c.time;
                return;
            },
            .app => {
                // Only an app's row teaches what its text meant: not the
                // answer, the searches or Google's words.
                s.index.picked(r.app, s.query.text(), s.kv);
                s.go(s.index.apps.items[r.app].path);
            },
            .file => s.go(s.found.entries[r.file].path()),
            .saved => {
                const item = s.library.items[r.app];
                if (item.kind == .file) return s.go(item.target);
                var buf: [browse.max_url_len]u8 = undefined;
                const url = @import("quicklinks.zig").expand(&buf, item.target, personal.Library.terms(s.query.text())) orelse {
                    s.note = "Link too long";
                    return;
                };
                s.goBrowser(url);
            },
            .browse_tab => {
                const bx = s.browse_index orelse return;
                const tab = bx.tabs[s.res.browse_hits[r.hit].index];
                s.go(browse.tabUrl(&s.browse_url_buf, tab.id));
            },
            .browse_bookmark => {
                const bx = s.browse_index orelse return;
                const bm = bx.bookmarks[s.res.browse_hits[r.hit].index];
                s.goBrowser(bm.url);
            },
            .browse_bang => {
                const m = s.res.browse_bang orelse return;
                var tbuf: [browse.max_url_len]u8 = undefined;
                s.goBrowser(browse.bangTargetUrl(&tbuf, m));
            },
            .ask_browse => s.go(browse.askUrl(&s.browse_url_buf, std.mem.trim(u8, s.query.text(), " "))),
            .install_browse => if (s.host) |h| if (h.install_browse) |f| f(h.ctx),
            .ask_grok, .ask_claude, .search_x => s.goBrowser(results.url(&s.url_buf, r.kind, s.query.text())),
            .search_web => s.search(s.query.text(), !s.searches_out),
            .settings => s.openSettings(),
            .pane => s.go(@import("settings_panes.zig").urls[r.app]),
            .system => system_view.activate(s, system.all[r.app].id),
            .speed_test => {
                s.speed_ignore_return = c.input.key == .enter or for (c.input.ops) |op| {
                    if (op == .command and op.command == .insert_newline) break true;
                } else false;
                c.animationFrame();
                s.startSpeedTest();
            },
            .suggest => {
                // Its words fill the field, as a search box's would.
                s.query.set(s.web.get(r.web));
                s.search(s.query.text(), !s.searches_out);
            },
        }
    }

    /// ⌘↩ on the selected row: a search goes where Return doesn't send it.
    pub fn activateOut(s: *Nanolight, c: *ui.Context) void {
        if (s.res.n == 0) return;
        const r = s.res.rows[@min(s.sel, s.res.n - 1)];
        switch (r.kind) {
            .search_web => s.search(s.query.text(), s.searches_out),
            .suggest => s.search(s.web.get(r.web), s.searches_out),
            else => s.activate(c),
        }
    }

    /// Google's page for `words`: in the panel when `in_panel` and the host
    /// can show it there, else in the browser.
    fn search(s: *Nanolight, words: []const u8, in_panel: bool) void {
        const h = s.host orelse return;
        const u = results.url(&s.preview_buf, .search_web, words);
        const show = (if (in_panel) h.preview else null) orelse return s.goBrowser(u);
        s.preview_url = u;
        s.previewing = true;
        s.preview_q = std.hash.Wyhash.hash(0, s.query.text());
        show(h.ctx, u);
    }

    pub fn setAutoUpdates(s: *Nanolight, on: bool) void {
        if (s.kv) |kv| @import("updates.zig").save(kv, on) catch return;
        if (s.auto_updates == on) return;
        s.auto_updates = on;
        if (s.host) |host| if (host.auto_updates) |change| change(host.ctx, on);
    }

    pub fn openSettings(s: *Nanolight) void {
        s.dismissSpeedTest();
        s.back();
        s.actions.mode = .closed;
        s.settings_ui.show();
    }

    /// Start the selected speed-test row, leaving the query unchanged.
    pub fn startSpeedTest(s: *Nanolight) void {
        if (s.speed_status == .running) return;
        s.speed_metrics = null;
        s.speed_failure = .start_failed;
        s.speed_copied_at = -10;
        s.speed_status = .running;
        const host = s.host orelse {
            s.speedTestFailed(.unavailable);
            return;
        };
        const start = host.speed_test orelse {
            s.speedTestFailed(.unavailable);
            return;
        };
        start(host.ctx, true);
    }

    pub fn speedTestCompleted(s: *Nanolight, metrics: @import("network_quality.zig").Metrics) void {
        if (s.speed_status != .running) return;
        s.speed_metrics = metrics;
        s.speed_status = .complete;
    }

    pub fn speedTestFailed(s: *Nanolight, failure: @import("network_quality.zig").Failure) void {
        if (s.speed_status != .running) return;
        s.speed_metrics = null;
        s.speed_failure = failure;
        s.speed_status = .failed;
    }

    pub fn dismissSpeedTest(s: *Nanolight) void {
        if (s.speed_status == .idle) return;
        s.speed_status = .idle;
        s.speed_metrics = null;
        s.speed_copied_at = -10;
        s.speed_ignore_return = false;
        s.query.focus();
        if (s.host) |h| if (h.speed_test) |stop| stop(h.ctx, false);
    }

    /// The rows again, the page gone.
    pub fn back(s: *Nanolight) void {
        if (!s.previewing) return;
        s.previewing = false;
        if (s.host) |h| if (h.preview) |f| f(h.ctx, null);
    }

    fn go(s: *Nanolight, target: []const u8) void {
        const h = s.host orelse return;
        h.open(h.ctx, target);
        h.hide(h.ctx);
    }
};
