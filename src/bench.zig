//! `zig build bench`: what one keystroke costs the matchers, in ns per
//! ranking call. Built ReleaseFast whatever -Doptimize says. The names and
//! the browse index are made up here, so the numbers don't depend on what
//! this machine has installed.
const std = @import("std");
const search = @import("search.zig");
const browse = @import("browse.zig");
const apps = @import("apps.zig");

/// A Mac's worth of plausible app names, a few with CJK names and pinyin.
pub const app_names = [_][]const u8{
    "Safari",                   "Mail",                   "Notes",                "Calendar",                "Contacts",
    "Reminders",                "Maps",                   "Photos",               "Messages",                "FaceTime",
    "Music",                    "Podcasts",               "TV",                   "News",                    "Stocks",
    "Weather",                  "Clock",                  "Calculator",           "Preview",                 "TextEdit",
    "Finder",                   "System Settings",        "App Store",            "Books",                   "Home",
    "Freeform",                 "Shortcuts",              "Font Book",            "Chess",                   "Dictionary",
    "Image Capture",            "Mission Control",        "Launchpad",            "Photo Booth",             "QuickTime Player",
    "Stickies",                 "Time Machine",           "Voice Memos",          "Find My",                 "Automator",
    "Activity Monitor",         "AirPort Utility",        "Audio MIDI Setup",     "Bluetooth File Exchange", "Boot Camp Assistant",
    "ColorSync Utility",        "Console",                "Digital Color Meter",  "Disk Utility",            "Grapher",
    "Keychain Access",          "Migration Assistant",    "Screenshot",           "Script Editor",           "System Information",
    "Terminal",                 "VoiceOver Utility",      "Xcode",                "Instruments",             "Simulator",
    "Accessibility Inspector",  "FileMerge",              "Reality Composer",     "Create ML",               "TestFlight",
    "Google Chrome",            "Firefox",                "Microsoft Edge",       "Brave Browser",           "Arc",
    "Opera",                    "Vivaldi",                "Orion",                "Tor Browser",             "DuckDuckGo",
    "Visual Studio Code",       "Cursor",                 "Zed",                  "Sublime Text",            "Nova",
    "BBEdit",                   "CotEditor",              "IntelliJ IDEA",        "PyCharm",                 "WebStorm",
    "GoLand",                   "CLion",                  "RustRover",            "DataGrip",                "Rider",
    "Android Studio",           "Fleet",                  "iTerm",                "Warp",                    "Ghostty",
    "Alacritty",                "kitty",                  "WezTerm",              "Hyper",                   "Tower",
    "GitHub Desktop",           "Fork",                   "Sourcetree",           "Kaleidoscope",            "Postman",
    "Insomnia",                 "Paw",                    "Proxyman",             "Charles",                 "Wireshark",
    "Docker",                   "OrbStack",               "UTM",                  "Parallels Desktop",       "VMware Fusion",
    "VirtualBox",               "TablePlus",              "Sequel Ace",           "Postico",                 "DBeaver",
    "MongoDB Compass",          "Redis Insight",          "Dash",                 "SF Symbols",              "Icon Composer",
    "Slack",                    "Discord",                "Zoom",                 "Microsoft Teams",         "Skype",
    "Telegram",                 "WhatsApp",               "Signal",               "Messenger",               "Element",
    "Webex",                    "Loom",                   "Around",               "Tuple",                   "Pop",
    "Notion",                   "Obsidian",               "Bear",                 "Craft",                   "Evernote",
    "Logseq",                   "Roam Research",          "Ulysses",              "iA Writer",               "Typora",
    "Drafts",                   "Agenda",                 "Things 3",             "OmniFocus",               "Todoist",
    "TickTick",                 "Fantastical",            "BusyCal",              "Cron",                    "Linear",
    "Jira",                     "Trello",                 "Asana",                "ClickUp",                 "Monday",
    "Microsoft Word",           "Microsoft Excel",        "Microsoft PowerPoint", "Microsoft Outlook",       "Microsoft OneNote",
    "OneDrive",                 "Pages",                  "Numbers",              "Keynote",                 "LibreOffice",
    "Google Drive",             "Dropbox",                "Box",                  "pCloud Drive",            "Sync",
    "Adobe Photoshop 2025",     "Adobe Illustrator 2025", "Adobe InDesign 2025",  "Adobe Lightroom Classic", "Adobe Premiere Pro 2025",
    "Adobe After Effects 2025", "Adobe Acrobat Reader",   "Adobe Creative Cloud", "Adobe Bridge 2025",       "Adobe XD",
    "Figma",                    "Sketch",                 "Affinity Designer 2",  "Affinity Photo 2",        "Affinity Publisher 2",
    "Pixelmator Pro",           "Acorn",                  "Procreate Dreams",     "Blender",                 "Cinema 4D",
    "Final Cut Pro",            "Logic Pro",              "GarageBand",           "iMovie",                  "Motion",
    "Compressor",               "MainStage",              "DaVinci Resolve",      "HandBrake",               "OBS",
    "ScreenFlow",               "CleanShot X",            "Kap",                  "Gifox",                   "Audacity",
    "Spotify",                  "Apple Music",            "VLC",                  "IINA",                    "Infuse",
    "Plex",                     "Audio Hijack",           "Loopback",             "SoundSource",             "Fission",
    "1Password",                "Bitwarden",              "KeePassXC",            "Authy",                   "NordVPN",
    "Mullvad VPN",              "Tailscale",              "WireGuard",            "Little Snitch",           "LuLu",
    "Raycast",                  "Alfred 5",               "Bartender 5",          "Ice",                     "Rectangle",
    "Magnet",                   "Moom",                   "BetterTouchTool",      "Karabiner-Elements",      "Hammerspoon",
    "AltTab",                   "Amphetamine",            "Caffeine",             "AppCleaner",              "The Unarchiver",
    "Keka",                     "BetterZip 5",            "DaisyDisk",            "CleanMyMac X",            "Onyx",
    "iStat Menus",              "Stats",                  "Menu Weather",         "Itsycal",                 "Dato",
    "Steam",                    "Epic Games Launcher",    "Battle.net",           "Minecraft",               "League of Legends",
    "CrossOver",                "Whisky",                 "OpenEmu",              "Dolphin",                 "RetroArch",
    "Kindle",                   "Calibre",                "NetNewsWire",          "Reeder",                  "Pocket",
    "Instapaper",               "Feedly",                 "Readwise",             "Zotero",                  "Mendeley Reference Manager",
    "Anki",                     "Duolingo",               "Grammarly Desktop",    "DeepL",                   "Translate",
    "ChatGPT",                  "Claude",                 "Perplexity",           "LM Studio",               "Ollama",
    "Transmit 5",               "Cyberduck",              "FileZilla",            "ForkLift",                "Path Finder",
    "Commander One",            "Hazel",                  "Default Folder X",     "Yoink",                   "Dropover",
    "PDF Expert",               "PDFpen",                 "Skim",                 "Highlights",              "MarginNote 4",
    "Microsoft Remote Desktop", "TeamViewer",             "AnyDesk",              "Screens 5",               "Jump Desktop",
    "Pastebot",                 "Paste",                  "Maccy",                "CopyClip",                "TextExpander",
    "Typinator",                "Espanso",                "PopClip",              "Keyboard Maestro",        "Shottr",
    "Numi",                     "Soulver 3",              "PCalc",                "Calca",                   "Tot",
    "Day One",                  "Journey",                "Streaks",              "Gentler Streak",          "HabitKit",
    "微信",
    "网易云音乐",
    "钉钉",
    "飞书",
    "QQ音乐",
};

/// Pinyin keys for the CJK names above, in order.
const pinyin_keys = [_]struct { []const u8, []const u8 }{
    .{ "微信", "weixin" },
    .{ "网易云音乐", "wangyiyunyinle" },
    .{ "钉钉", "dingding" },
    .{ "飞书", "feishu" },
    .{ "QQ音乐", "qqyinle" },
};

/// Vendors that multiply the list toward 5,000 (a big Linux or Windows menu).
const vendors = [_][]const u8{
    "Adobe",  "Microsoft", "Google", "JetBrains", "Apple",  "Mozilla",  "GNOME", "KDE",
    "Corel",  "Autodesk",  "Oracle", "Intel",     "NVIDIA", "Logitech", "HP",    "Canon",
    "Elgato",
};

const app_queries = [_]struct { []const u8, []const u8 }{
    .{ "1 letter", "s" },
    .{ "3-letter prefix", "saf" },
    .{ "word start", "code" },
    .{ "initials", "vsc" },
    .{ "5-letter subseq", "phtsp" },
    .{ "6-letter typo", "chorme" },
    .{ "8-letter typo", "calandar" },
    .{ "no match", "zqxjv" },
    .{ "non-ASCII", "微信" },
    .{ "pinyin", "weixin" },
};

const browse_queries = [_]struct { []const u8, []const u8 }{
    .{ "1 letter", "g" },
    .{ "3-letter prefix", "git" },
    .{ "word start", "pull" },
    .{ "5-letter subseq", "gthbp" },
    .{ "6-letter typo", "gihtub" },
    .{ "8-letter typo", "documnet" },
    .{ "no match", "zqxjv" },
    .{ "non-ASCII", "日本" },
};

pub fn buildApps(gpa: std.mem.Allocator, ix: *apps.Index, want: usize) !void {
    const a = ix.arena.allocator();
    var n: usize = 0;
    outer: for (0..vendors.len + 1) |v| {
        for (app_names) |base| {
            if (n == want) break :outer;
            const name = if (v == 0) base else try std.fmt.allocPrint(a, "{s} {s}", .{ vendors[v - 1], base });
            var py: []const u8 = "";
            for (pinyin_keys) |k| if (std.mem.eql(u8, k[0], base)) {
                py = k[1];
            };
            try ix.apps.append(gpa, .{ .name = name, .path = "/Applications/x.app", .folder = "Applications", .pinyin = py });
            try ix.names.append(gpa, name);
            try ix.launches.append(gpa, @intCast((n * 7) % 5));
            n += 1;
        }
    }
}

const words = [_][]const u8{
    "Pull",    "Request",  "Issue",         "Review",    "Release",  "Notes",   "Design",  "System",
    "Guide",   "Docs",     "Documentation", "Reference", "Tutorial", "Getting", "Started", "Blog",
    "Weekly",  "Report",   "Dashboard",     "Settings",  "Billing",  "Account", "Profile", "Search",
    "Results", "Recipe",   "Pasta",         "Travel",    "Tokyo",    "Flights", "Hotel",   "Booking",
    "Zig",     "Rust",     "Swift",         "Kotlin",    "Python",   "Async",   "Memory",  "Allocator",
    "Build",   "Pipeline", "Deploy",        "Preview",   "Staging",  "Metrics", "Grafana", "Alerts",
    "Invoice", "Receipt",  "Calendar",      "Meeting",   "Agenda",   "Roadmap", "Quarter", "Planning",
    "日本",
    "東京",
    "ラーメン",
    "Café",
    "Résumé",
    "Über",
    "Straße",
    "Naïve",
};

const hosts = [_][]const u8{
    "github.com",          "gitlab.com",             "news.ycombinator.com", "developer.apple.com", "docs.rs",
    "ziglang.org",         "stackoverflow.com",      "en.wikipedia.org",     "www.youtube.com",     "mail.google.com",
    "calendar.google.com", "docs.google.com",        "www.figma.com",        "linear.app",          "vercel.com",
    "app.netlify.com",     "console.aws.amazon.com", "www.notion.so",        "www.reddit.com",      "twitter.com",
    "www.amazon.com",      "www.nytimes.com",        "arxiv.org",            "crates.io",           "www.npmjs.com",
    "pkg.go.dev",          "developer.mozilla.org",  "www.booking.com",      "www.airbnb.com",      "maps.google.com",
};

const spaces = [_][]const u8{ "", "Work", "Personal", "Engineering", "Research" };
const groups = [_][]const u8{ "", "", "Sprint", "Reading", "Trip" };
const folders = [_][]const u8{ "", "Dev", "Toolbar", "Recipes", "Travel", "Reading List", "Systems" };

fn pick(comptime T: type, list: []const T, r: *std.Random.DefaultPrng) T {
    return list[r.random().uintLessThan(usize, list.len)];
}

fn title(a: std.mem.Allocator, r: *std.Random.DefaultPrng) ![]const u8 {
    const n = 2 + r.random().uintLessThan(usize, 5);
    var buf: std.ArrayList(u8) = .empty;
    for (0..n) |i| {
        if (i > 0) try buf.appendSlice(a, if (i == n - 1 and r.random().boolean()) " - " else " ");
        try buf.appendSlice(a, pick([]const u8, &words, r));
    }
    return buf.items;
}

fn url(a: std.mem.Allocator, r: *std.Random.DefaultPrng, host: []const u8, i: usize) ![]const u8 {
    const w1 = pick([]const u8, words[0..56], r);
    const w2 = pick([]const u8, words[0..56], r);
    return std.fmt.allocPrint(a, "https://{s}/{s}/{s}-{d}?ref=launcher&id={x}", .{ host, w1, w2, i, r.random().int(u32) });
}

pub fn buildBrowse(a: std.mem.Allocator, ix: *browse.Index, n_tabs: usize, n_bookmarks: usize) !void {
    var r: std.Random.DefaultPrng = .init(42);
    const tabs = try a.alloc(browse.Tab, n_tabs);
    for (tabs, 0..) |*t, i| {
        const host = pick([]const u8, &hosts, &r);
        t.* = .{
            .id = try std.fmt.allocPrint(a, "tab-{d}", .{i}),
            .title = try title(a, &r),
            .url = try url(a, &r, host, i),
            .host = host,
            .space_name = pick([]const u8, &spaces, &r),
            .group = pick([]const u8, &groups, &r),
            .pinned = i % 17 == 0,
            .active = i == 3,
        };
    }
    const bms = try a.alloc(browse.Bookmark, n_bookmarks);
    for (bms, 0..) |*b, i| {
        // Every tenth bookmark is open as a tab too (deduplicated).
        if (i % 10 == 0 and i / 10 < tabs.len) {
            const t = tabs[i / 10];
            b.* = .{ .title = t.title, .url = t.url, .host = t.host, .folder = pick([]const u8, &folders, &r) };
            continue;
        }
        const host = pick([]const u8, &hosts, &r);
        b.* = .{ .title = try title(a, &r), .url = try url(a, &r, host, i + n_tabs), .host = host, .folder = pick([]const u8, &folders, &r) };
    }
    ix.tabs = tabs;
    ix.bookmarks = bms;
}

var sink: usize = 0;

/// ns per call: the fastest and the median of several timed batches, each
/// long enough (~25 ms) for the clock not to matter.
fn time(io: std.Io, ctx: anytype, comptime f: fn (@TypeOf(ctx)) usize) [2]f64 {
    var iters: usize = 1;
    while (true) : (iters *= 2) {
        const t0 = std.Io.Timestamp.now(io, .awake);
        for (0..iters) |_| sink +%= f(ctx);
        const ns = t0.untilNow(io, .awake).toNanoseconds();
        if (ns > 25 * std.time.ns_per_ms) break;
    }
    var runs: [9]f64 = undefined;
    for (&runs) |*out| {
        const t0 = std.Io.Timestamp.now(io, .awake);
        for (0..iters) |_| sink +%= f(ctx);
        const ns = t0.untilNow(io, .awake).toNanoseconds();
        out.* = @as(f64, @floatFromInt(ns)) / @as(f64, @floatFromInt(iters));
    }
    std.mem.sort(f64, &runs, {}, std.sort.asc(f64));
    return .{ runs[0], runs[runs.len / 2] };
}

const AppCase = struct { q: []const u8, ix: *const apps.Index };
fn runApps(c: AppCase) usize {
    var out: [6]search.Ranked = undefined;
    const n = search.rankApps(c.q, c.ix, c.ix.launches.items, &out);
    var h: usize = n;
    for (out[0..n]) |r| h +%= r.index +% @as(usize, @bitCast(@as(isize, r.match.score)));
    return h;
}

const BrowseCase = struct { q: []const u8, ix: *const browse.Index };
fn runBrowse(c: BrowseCase) usize {
    var out: [browse.max_hits]browse.Hit = undefined;
    const n = browse.rank(c.ix, c.q, &out);
    var h: usize = n;
    for (out[0..n]) |r| h +%= r.index +% @as(usize, @bitCast(@as(isize, r.score)));
    return h;
}

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    const io = init.io;
    var arena: std.heap.ArenaAllocator = .init(gpa);
    defer arena.deinit();

    std.debug.print("{s:<34} {s:>12} {s:>12}  top hit\n", .{ "case", "min ns/op", "median" });
    for ([_]usize{ app_names.len, 5000 }) |size| {
        var ix = apps.Index.init(gpa);
        defer ix.deinit();
        try buildApps(gpa, &ix, size);
        for (app_queries) |c| {
            const r = time(io, AppCase{ .q = c[1], .ix = &ix }, runApps);
            var out: [6]search.Ranked = undefined;
            const n = search.rankApps(c[1], &ix, ix.launches.items, &out);
            var label_buf: [64]u8 = undefined;
            const label = try std.fmt.bufPrint(&label_buf, "apps {d}: {s} \"{s}\"", .{ ix.names.items.len, c[0], c[1] });
            std.debug.print("{s:<34} {d:>12.0} {d:>12.0}  {s}\n", .{ label, r[0], r[1], if (n > 0) ix.names.items[out[0].index] else "-" });
        }
    }
    var bix: browse.Index = .init(gpa);
    try buildBrowse(arena.allocator(), &bix, 1000, 2000);
    for (browse_queries) |c| {
        const r = time(io, BrowseCase{ .q = c[1], .ix = &bix }, runBrowse);
        var out: [browse.max_hits]browse.Hit = undefined;
        const n = browse.rank(&bix, c[1], &out);
        var label_buf: [64]u8 = undefined;
        const label = try std.fmt.bufPrint(&label_buf, "browse {d}: {s} \"{s}\"", .{ bix.tabs.len + bix.bookmarks.len, c[0], c[1] });
        const top = if (n == 0) "-" else if (out[0].kind == .tab) bix.tabs[out[0].index].title else bix.bookmarks[out[0].index].title;
        std.debug.print("{s:<34} {d:>12.0} {d:>12.0}  {s}\n", .{ label, r[0], r[1], top });
    }
    // The file rows' 4 KB inline paths, at their worst for one tier: 256
    // paths each better than the last (every one shifts the rows), then the
    // answer handed over (a whole list copied).
    const r = time(io, @as(u8, 0), runFileRows);
    std.debug.print("{s:<34} {d:>12.0} {d:>12.0}\n", .{ "files: 256 adds + replace", r[0], r[1] });
    std.mem.doNotOptimizeAway(sink);
}

const files = @import("files.zig");
var paths: [256][32]u8 = undefined;
var lists: [2]files.List = .{ .{}, .{} };
fn runFileRows(_: u8) usize {
    const found = &lists[0];
    for (0..256) |i| {
        const p = std.fmt.bufPrint(&paths[i], "/Users/me/Documents/readme{d}.md", .{i}) catch unreachable;
        found.add(p, false, .{ .score = @intCast(i) });
    }
    lists[1].replace(found);
    return lists[1].n + lists[1].entries[0].len;
}
