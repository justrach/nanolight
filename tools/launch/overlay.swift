// The launch film's type, drawn over Blender's frames: the title on the
// reveal, the comparison card, the end card. Every frame of
// zig-out/launch/render goes through it, so the type is drawn at the
// frame's own size (crisp at any size) and eased exactly as the camera is.
//
//     overlay <render dir> <step> key=value...  > raw RGBA, 16 bits a channel
//     overlay <render dir> <step> key=value... still=<seconds> out=<png>
//
// Keys: start pull hand match comp close total (seconds, from
// tools/launch.sh), apps and slowest (the film tool's measurements),
// version, icon (a PNG), fonts (src/fonts: the type is Nanosans, the app's
// own; the install command is in the system's mono); for the typeface's
// corner: handover (macbook.py's file), n_box (the N on the type reel's
// frames), arc (x,y,radius: where the corner's curve ends up), geist (a
// Geist Bold TTF, the corner Nanosans softens).
// tools/launch.sh compiles it (swiftc -O) and pipes it into ffmpeg.
import AppKit

// ---------------------------------------------------------------------
// The comparison, all of it: every fact on the card is here and nowhere
// else. Sizes are the Apple silicon DMGs on each project's GitHub release.
let env = ProcessInfo.processInfo.environment
let nanoName = "Nanolight"
let nanoBytes = Double(env["NANO_DMG_BYTES"] ?? "") ?? 1_725_790    // nanolight-macos-arm64.dmg, 0.2.15
let otherName = "Tinycast"
let otherVersion = "0.17.0"
let otherBytes = 11_568_689.0                                        // Tinycast-0.17.0.dmg
let runsOn = (nano: "Mac · Windows · Linux", other: "Mac")
let writtenIn = (nano: "Zig", other: "Swift")
let footnote = "Apple silicon DMGs from each project’s GitHub release, 2 Dec 2026."
// ---------------------------------------------------------------------

let args = CommandLine.arguments

// `overlay measure <png>`: the box of the leftmost letter on a type reel
// frame (white on black), "x0,y0,x1,y1" in its pixels, y down.
if args.count > 2 && args[1] == "measure" {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: args[2]) as CFURL, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { exit(1) }
    let w = img.width, h = img.height
    var px = [UInt8](repeating: 0, count: w * h)
    let g = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    g.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
    // Rows run top down in memory for a bitmap context drawn this way.
    func lit(_ x: Int, _ y: Int) -> Bool { px[y * w + x] > 128 }
    var x0 = -1, x1 = -1
    for x in 0..<w {
        var any = false
        for y in 0..<h where lit(x, y) { any = true; break }
        if any && x0 < 0 { x0 = x }
        if !any && x0 >= 0 { x1 = x; break }
    }
    var y0 = h, y1 = 0
    for x in x0..<x1 { for y in 0..<h where lit(x, y) { y0 = min(y0, y); y1 = max(y1, y + 1) } }
    print("\(x0),\(y0),\(x1),\(y1)")
    exit(0)
}
let dir = args[1]
let step = Int(args[2])!
var opt: [String: String] = [:]
for a in args.dropFirst(3) {
    if let eq = a.firstIndex(of: "=") { opt[String(a[..<eq])] = String(a[a.index(after: eq)...]) }
}
func num(_ k: String) -> Double { Double(opt[k]!)! }
let start = num("start"), pull = num("pull"), close = num("close"), total = num("total")
let hand = num("hand"), match = num("match"), comp = num("comp")
let version = opt["version"] ?? "0.2.15"
let apps = opt["apps"] ?? "?"
let slowest = Double(opt["slowest"] ?? "") ?? 0
let fps = 30.0

// The palette (the icon's) and the type.
func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: a)
}
let cream = rgb(0xF0EBE0)
let yellow = rgb(0xF2B705)
let muted = rgb(0xF0EBE0, 0.58)
let faint = rgb(0xF0EBE0, 0.40)

/// CSS's cubic-bezier, 0..1 to 0..1.
func bezier(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> (Double) -> Double {
    func at(_ t: Double, _ a: Double, _ b: Double) -> Double { 3 * a * t * (1 - t) * (1 - t) + 3 * b * t * t * (1 - t) + t * t * t }
    return { x in
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        var lo = 0.0, hi = 1.0
        for _ in 0..<40 {
            let mid = (lo + hi) / 2
            if at(mid, x1, x2) < x { lo = mid } else { hi = mid }
        }
        return at((lo + hi) / 2, y1, y2)
    }
}
let arrive = bezier(0.23, 1, 0.32, 1)   // docs/promo.md's
let leave = bezier(0.4, 0, 0.7, 0.2)

/// How far into an entrance at `from` lasting `d` seconds, eased.
func ent(_ t: Double, _ from: Double, _ d: Double = 0.9) -> Double { arrive((t - from) / d) }
func exitk(_ t: Double, _ from: Double, _ d: Double = 0.45) -> Double { 1 - leave((t - from) / d) }

// The timeline's moments (macbook.py's, which these follow).
let settle = start + 1.0                 // the lid settles as the panel appears
let titleIn = settle - 1.3, titleOut = settle + 0.45   // the hero; gone before the push in
let lineIn = hand + 1.0, lineOut = comp - 0.55   // "Every corner softened."
let cardIn = comp + 0.6, cardOut = close - 0.15
let endIn = close + 1.25

var ctx: CGContext!

// Nanosans, registered for this process from src/fonts: a weight each.
var nanosans: [NSFont.Weight: NSFontDescriptor] = [:]
let fontDir = opt["fonts"] ?? "src/fonts"
for (w, file) in [(NSFont.Weight.regular, "Regular"), (.medium, "Medium"), (.semibold, "SemiBold"), (.bold, "Bold")] {
    let url = URL(fileURLWithPath: "\(fontDir)/Nanosans-\(file).ttf") as CFURL
    CTFontManagerRegisterFontsForURL(url, .process, nil)
    if let ds = CTFontManagerCreateFontDescriptorsFromURL(url) as? [CTFontDescriptor], let d = ds.first {
        nanosans[w] = d as NSFontDescriptor
    } else {
        FileHandle.standardError.write("overlay: no Nanosans \(file) in \(fontDir); the system font instead\n".data(using: .utf8)!)
    }
}

func font(_ size: CGFloat, _ weight: NSFont.Weight, mono: Bool = false) -> NSFont {
    if mono { return NSFont.monospacedSystemFont(ofSize: size, weight: weight) }
    if let d = nanosans[weight], let f = NSFont(descriptor: d, size: size) { return f }
    return NSFont.systemFont(ofSize: size, weight: weight)
}

// The cards' signs, checked: any Nanosans lacks comes from the system's
// font (Core Text's fallback), and is said here.
if let f = nanosans[.regular].flatMap({ NSFont(descriptor: $0, size: 20) }) {
    for ch in "×·µ→’" {
        var u = Array(String(ch).utf16)
        var g = [CGGlyph](repeating: 0, count: u.count)
        if !CTFontGetGlyphsForCharacters(f as CTFont, &u, &g, u.count) {
            FileHandle.standardError.write("overlay: Nanosans has no \(ch); the system font draws it\n".data(using: .utf8)!)
        }
    }
}

func text(_ s: String, _ f: NSFont, _ c: NSColor, tracking: CGFloat = 0) -> NSAttributedString {
    NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: c, .kern: tracking])
}

/// Draws `a` with its left edge at x and its baseline at y (points from
/// the top of a 1920×1080 frame); or centred on x, or right-aligned to it.
enum Align { case left, centre, right }
@discardableResult
func draw(_ a: NSAttributedString, _ x: CGFloat, _ y: CGFloat, _ align: Align = .left, alpha: Double = 1, dy: Double = 0) -> CGFloat {
    let w = a.size().width
    let font = a.attribute(.font, at: 0, effectiveRange: nil) as! NSFont
    let left = align == .left ? x : align == .centre ? x - w / 2 : x - w
    ctx.saveGState()
    ctx.setAlpha(CGFloat(max(0, min(1, alpha))))
    a.draw(at: NSPoint(x: left, y: y - font.ascender + CGFloat(dy)))
    ctx.restoreGState()
    return w
}

func rect(_ r: CGRect, _ c: NSColor, radius: CGFloat = 0, alpha: Double = 1) {
    ctx.saveGState()
    ctx.setAlpha(CGFloat(max(0, min(1, alpha))))
    ctx.setFillColor(c.cgColor)
    ctx.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil))
    ctx.fillPath()
    ctx.restoreGState()
}

func mb(_ bytes: Double) -> String { String(format: "%.1f MB", bytes / 1_000_000) }

let icon: NSImage? = opt["icon"].flatMap { NSImage(contentsOfFile: $0) }

// ---- The title, under the laptop as the lid rises.
func title(_ t: Double) {
    guard t < titleOut + 0.6 else { return }
    let k1 = ent(t, titleIn, 1.1), k2 = ent(t, titleIn + 0.25, 1.1)
    let out = exitk(t, titleOut, 0.45)
    draw(text("Nanolight \(version)", font(58, .semibold), cream, tracking: -1.2), 960, 905, .centre,
         alpha: k1 * out, dy: 18 * (1 - k1))
    draw(text("Faster. And it moves.", font(29, .regular), muted, tracking: -0.2), 960, 958, .centre,
         alpha: k2 * out, dy: 18 * (1 - k2))
}

// ---- The typeface's line, under the word.
func typeLine(_ t: Double) {
    guard t > lineIn - 0.1 && t < lineOut + 0.6 else { return }
    let k = ent(t, lineIn, 1.1), out = exitk(t, lineOut, 0.45)
    draw(text("Every corner softened.", font(36, .medium), cream, tracking: -0.3), 120, 960,
         alpha: k * out, dy: 16 * (1 - k))
}

// ---- The corner: the display's N, taken over as vectors (Nanosans Bold,
// as the type reel drew it), pushed in on its top left corner; Geist's
// sharp corner shown in yellow round it, then gone; then dissolving to
// the display's own corner, its curve where the letter's was.
let tw = 2268.0, th = 1473.0
let nBox = (opt["n_box"] ?? "0,0,1,1").split(separator: ",").map { Double($0)! }
let arc = (opt["arc"] ?? "900,560,240").split(separator: ",").map { Double($0)! }
var handover: [Int: [Double]] = [:]
if let path = opt["handover"], let txt = try? String(contentsOfFile: path, encoding: .utf8) {
    for line in txt.split(separator: "\n") {
        let v = line.split(separator: " ").map { Double($0)! }
        handover[Int(v[0])] = Array(v.dropFirst())
    }
}
func glyphPath(_ f: CTFont) -> CGPath? {
    var ch: [UniChar] = Array("N".utf16)
    var g: CGGlyph = 0
    guard CTFontGetGlyphsForCharacters(f, &ch, &g, 1) else { return nil }
    return CTFontCreatePathForGlyph(f, g, nil)
}
let unit: CGFloat = 1000
let nanoN = nanosans[.bold].flatMap { NSFont(descriptor: $0, size: unit) }.flatMap { glyphPath($0 as CTFont) }
var geistN: CGPath? = nil
if let gp = opt["geist"], let ds = CTFontManagerCreateFontDescriptorsFromURL(URL(fileURLWithPath: gp) as CFURL) as? [CTFontDescriptor], let d = ds.first {
    geistN = glyphPath(CTFontCreateWithFontDescriptor(d, unit, nil))
}
let nBounds = nanoN?.boundingBoxOfPath ?? .zero
let cornerR = 0.0173 * Double(unit)            // Nanosans's top left curve on N
let arcCentre = (Double(nBounds.minX) + cornerR, Double(nBounds.maxY) - cornerR)

/// Where the glyph's arc centre lands in the frame, and pixels a glyph
/// unit, at frame f (from the handover's mapping of the display).
func onDisplay(_ f: Int) -> (Double, Double, Double)? {
    guard let m = handover[f] ?? handover[f - 1] else { return nil }
    // Glyph units to the type reel's pixels (the N's box), then to (u, v),
    // then to the frame by the display's corners there.
    let k = (nBox[2] - nBox[0]) / Double(nBounds.width)
    let px = nBox[0] + (arcCentre.0 - Double(nBounds.minX)) * k
    let py = nBox[1] + (Double(nBounds.maxY) - arcCentre.1) * k
    let u = px / tw, v = 1 - py / th
    let x = m[0] + u * (m[2] - m[0]) + v * (m[4] - m[0])
    let y = m[1] + u * (m[3] - m[1]) + v * (m[5] - m[1])
    let pxPerTex = hypot(m[2] - m[0], m[3] - m[1]) / tw
    return (x, y, k * pxPerTex)
}

func corner(_ t: Double) {
    guard let n = nanoN, t > hand - 0.3, t < match + 0.8 else { return }
    let fIn = Int((t * fps).rounded()) + 1
    // The display's push goes on `handOn` after `hand`, the vector N on
    // its own (the rest of the word pushed out of frame), black coming up
    // round it; then the overlay's own push.
    let handOn = 0.45
    var place: (Double, Double, Double)
    if t <= hand + handOn {
        guard let p = onDisplay(fIn) else { return }
        place = p
    } else {
        // The last frame the camera still pushes on the display.
        guard let h = onDisplay(Int(((hand + handOn) * fps).rounded(.down)) + 1) else { return }
        // On in: the scale by its log, the centre straight, easing out from
        // the camera's own speed.
        let e = bezier(0.2, 0.55, 0.35, 1)((t - hand - handOn) / 0.9)
        let s = exp(log(h.2) + (log(arc[2] / cornerR) - log(h.2)) * e)
        place = (h.0 + (arc[0] - h.0) * e, h.1 + (arc[1] - h.1) * e, s)
    }
    // Out fast at first, so the white letter doesn't linger as a milky
    // veil over the display's dark desktop.
    let a = min(1, max(0, (t - (hand - 0.25)) / 0.25)) * (1 - bezier(0.25, 0.7, 0.4, 1)((t - match) / 0.7))
    let black = min(1, max(0, (t - hand) / handOn))
    guard a > 0.001 else { return }
    var tr = CGAffineTransform(translationX: CGFloat(place.0), y: CGFloat(place.1))
        .scaledBy(x: CGFloat(place.2), y: -CGFloat(place.2))
        .translatedBy(x: -CGFloat(arcCentre.0), y: -CGFloat(arcCentre.1))
    ctx.saveGState()
    ctx.setAlpha(CGFloat(a))
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    ctx.setFillColor(CGColor(gray: 0, alpha: CGFloat(black)))
    ctx.fill(CGRect(x: -10, y: -10, width: 1940, height: 1100))
    // Geist's sharp corner, the part Nanosans takes off, in yellow.
    let sliver = ent(t, hand + 0.75, 0.5) * (1 - bezier(0.4, 0, 0.6, 1)((t - hand - 1.45) / 0.4))
    if let g = geistN, sliver > 0.001 {
        ctx.saveGState()
        ctx.setAlpha(CGFloat(sliver))
        ctx.addPath(g.copy(using: &tr)!)
        ctx.setFillColor(yellow.cgColor)
        ctx.fillPath()
        ctx.restoreGState()
    }
    ctx.addPath(n.copy(using: &tr)!)
    ctx.setFillColor(CGColor(gray: 1, alpha: 1))
    ctx.fillPath()
    // The guide: the circle the curve is part of, and Geist's edge near it.
    if sliver > 0.001 {
        let c = CGPoint(x: CGFloat(place.0), y: CGFloat(place.1))
        let r = CGFloat(cornerR * place.2)
        ctx.saveGState()
        ctx.setAlpha(CGFloat(sliver))
        ctx.setStrokeColor(yellow.withAlphaComponent(0.85).cgColor)
        ctx.setLineWidth(2)
        ctx.setLineDash(phase: 0, lengths: [10, 8])
        ctx.strokeEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
        ctx.setLineDash(phase: 0, lengths: [])
        ctx.setFillColor(yellow.cgColor)
        ctx.fillEllipse(in: CGRect(x: c.x - 4, y: c.y - 4, width: 8, height: 8))
        ctx.restoreGState()
    }
    ctx.endTransparencyLayer()
    ctx.restoreGState()
}

// ---- The comparison, on the right; the laptop is on the left.
func card(_ t: Double) {
    guard t > cardIn - 0.1 && t < cardOut + 0.6 else { return }
    let out = exitk(t, cardOut, 0.5)
    let x: CGFloat = 1000, names: CGFloat = 1000, bars: CGFloat = 1160
    let barMax: CGFloat = 520
    var y: CGFloat = 236
    var at = cardIn
    func beat(_ d: Double = 0.14) -> (Double, Double) {
        let k = ent(t, at, 1.0)
        at += d
        return (k * out, 16 * (1 - k))
    }
    var (a, dy) = beat(0.22)
    draw(text("\(nanoName) \(version) and \(otherName) \(otherVersion)", font(38, .semibold), cream, tracking: -0.8), x, y, alpha: a, dy: dy)

    // Download: the two sizes to scale, and how many times smaller.
    y += 96
    (a, dy) = beat(0.1)
    draw(text("Download", font(19, .medium), faint, tracking: 1.6), x, y, alpha: a, dy: dy)
    let grow = arrive((t - at - 0.1) / 1.3)
    for (i, row) in [(nanoName, nanoBytes, yellow), (otherName, otherBytes, rgb(0x5A5A5E))].enumerated() {
        let ry = y + 50 + CGFloat(i) * 50
        (a, dy) = beat(0.1)
        draw(text(row.0, font(26, i == 0 ? .semibold : .regular), i == 0 ? cream : muted), names, ry, alpha: a, dy: dy)
        let w = barMax * CGFloat(row.1 / max(nanoBytes, otherBytes)) * CGFloat(grow)
        rect(CGRect(x: bars, y: ry - 22 + CGFloat(dy), width: max(w, 0), height: 26), row.2, radius: 5, alpha: a)
        draw(text(mb(row.1), font(24, i == 0 ? .semibold : .regular).withMonoDigits, i == 0 ? cream : muted),
             bars + w + 16, ry, alpha: a * min(1, grow * 1.5), dy: dy)
    }
    let ratio = String(format: "%.1f× smaller", otherBytes / nanoBytes)
    let kr = ent(t, at + 0.8, 0.9) * out
    draw(text(ratio, font(26, .semibold), yellow), bars + barMax * CGFloat(nanoBytes / otherBytes) + 160, y + 50,
         alpha: kr, dy: 10 * (1 - kr))

    // Runs on, and written in: one line each, Nanolight's first.
    y += 100
    for (label, pair) in [("Runs on", runsOn), ("Written in", writtenIn)] {
        y += 76
        (a, dy) = beat(0.1)
        draw(text(label, font(19, .medium), faint, tracking: 1.6), x, y, alpha: a, dy: dy)
        (a, dy) = beat(0.1)
        draw(text(nanoName, font(26, .semibold), cream), names, y + 50, alpha: a, dy: dy)
        draw(text(pair.nano, font(26, .regular), cream), bars, y + 50, alpha: a, dy: dy)
        (a, dy) = beat(0.1)
        draw(text(otherName, font(26, .regular), muted), names, y + 100, alpha: a, dy: dy)
        draw(text(pair.other, font(26, .regular), muted), bars, y + 100, alpha: a, dy: dy)
        y += 100
    }
    (a, dy) = beat()
    draw(text(footnote, font(17, .regular), faint), x, y + 92, alpha: a * 0.9, dy: dy)
}

extension NSFont {
    var withMonoDigits: NSFont {
        let d = fontDescriptor.addingAttributes([.featureSettings: [[NSFontDescriptor.FeatureKey.typeIdentifier: kNumberSpacingType,
                                                                     NSFontDescriptor.FeatureKey.selectorIdentifier: kMonospacedNumbersSelector]]])
        return NSFont(descriptor: d, size: pointSize) ?? self
    }
}

// ---- The end card, over the shut laptop as the light falls.
func end(_ t: Double) {
    guard t > endIn - 0.1 else { return }
    var at = endIn
    func beat(_ d: Double) -> (Double, Double) {
        let k = ent(t, at, 1.1)
        at += d
        return (k, 16 * (1 - k))
    }
    var (a, dy) = beat(0.18)
    if let icon {
        ctx.saveGState()
        ctx.setAlpha(CGFloat(a))
        icon.draw(in: NSRect(x: 960 - 56, y: 118 + dy, width: 112, height: 112), from: .zero, operation: .sourceOver,
                  fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
        ctx.restoreGState()
    }
    draw(text("Nanolight", font(64, .bold), cream, tracking: -1.6), 960, 322, .centre, alpha: a, dy: dy)
    (a, dy) = beat(0.3)
    let under = Int(slowest.rounded(.down)) + 1
    let lines = ["\(apps) apps indexed", "every key ranked in under \(under) µs", "no frames drawn while it waits"]
    draw(text(lines.joined(separator: "   ·   "), font(25, .regular), muted, tracking: -0.1), 960, 384, .centre, alpha: a, dy: dy)
    (a, dy) = beat(0.25)
    let cmd = ["brew tap justrach/nanolight https://github.com/justrach/nanolight",
               "brew install --cask justrach/nanolight/nanolight"]
    let mono = font(21, .regular, mono: true)
    let w = cmd.map { text($0, mono, cream).size().width }.max()!
    rect(CGRect(x: 960 - w / 2 - 28, y: 452 + dy, width: w + 56, height: 104), rgb(0xFFFFFF, 0.07), radius: 14, alpha: a)
    for (i, line) in cmd.enumerated() {
        draw(text(line, mono, i == 0 ? muted : cream), 960 - w / 2, 494 + CGFloat(i) * 36, alpha: a, dy: dy)
    }
    (a, dy) = beat(0.2)
    draw(text("github.com/justrach/nanolight", font(27, .medium), yellow, tracking: -0.2), 960, 618, .centre, alpha: a, dy: dy)
}

// ---- Each frame: Blender's, the type over it, out as RGBA (or a PNG).
func frame(_ t: Double, _ path: String) -> Data? {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
    let w = img.width, h = img.height
    // 16 bits a channel (Blender's frames are), RGBA little-endian.
    ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 16, bytesPerRow: w * 8,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder16Little.rawValue)!
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
    // A 1920×1080 frame, y down, at whatever size Blender rendered.
    ctx.translateBy(x: 0, y: CGFloat(h))
    ctx.scaleBy(x: CGFloat(w) / 1920, y: -CGFloat(h) / 1080)
    ctx.setShouldSmoothFonts(false)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
    title(t)
    corner(t)
    typeLine(t)
    card(t)
    end(t)
    // The last half second fades to black.
    let fade = max(0, min(1, (t - (total - 0.6)) / 0.6))
    if fade > 0 { rect(CGRect(x: 0, y: 0, width: 1920, height: 1080), .black, alpha: fade) }
    NSGraphicsContext.current = nil
    return Data(bytes: ctx.data!, count: w * h * 8)
}

func name(_ f: Int) -> String { "\(dir)/\(String(format: "%04d", f)).png" }

if let still = opt["still"].flatMap(Double.init), let out = opt["out"] {
    guard frame(still, opt["frame"] ?? name(1 + Int((still * fps).rounded()))) != nil else {
        FileHandle.standardError.write("overlay: no frame for \(still) s\n".data(using: .utf8)!)
        exit(1)
    }
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
    exit(0)
}

let last = Int((total * fps).rounded())
let stdout = FileHandle.standardOutput
for f in stride(from: 1, through: last, by: step) {
    guard let data = frame(Double(f - 1) / fps, name(f)) else {
        FileHandle.standardError.write("overlay: \(name(f)) is missing\n".data(using: .utf8)!)
        exit(1)
    }
    stdout.write(data)
}
