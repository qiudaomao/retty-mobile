import SwiftUI
import UIKit

private final class GlyphImageCache {
    static let shared = GlyphImageCache()
    private let cache = NSCache<NSString, UIImage>()

    func image(for glyph: String) -> UIImage? {
        let clean = glyph.lowercased().replacingOccurrences(of: "-", with: "_")
        let key = (clean.isEmpty ? "terminal" : clean) as NSString
        if let cached = cache.object(forKey: key) { return cached }
        for name in ["rex_glyph_\(key)", "rex_glyph_terminal"] {
            if let path = Bundle.main.path(forResource: name, ofType: "png", inDirectory: "Glyphs"),
               let img = UIImage(contentsOfFile: path) {
                cache.setObject(img, forKey: key)
                return img
            }
            if let path = Bundle.main.path(forResource: name, ofType: "png"),
               let img = UIImage(contentsOfFile: path) {
                cache.setObject(img, forKey: key)
                return img
            }
        }
        return nil
    }
}

private struct GlyphCardStyle {
    let bg: UInt32?
    let fg: UInt32?
    let colored: Bool

    init(_ bg: UInt32?, _ fg: UInt32?, colored: Bool = false) {
        self.bg = bg
        self.fg = fg
        self.colored = colored
    }
}

private func glyphCardStyle(_ glyph: String) -> GlyphCardStyle {
    switch glyph.lowercased() {
    case "amp": return GlyphCardStyle(0xF04838, 0xFFFFFF)
    case "android": return GlyphCardStyle(0x30B866, 0xFFFFFF)
    case "antigravity": return GlyphCardStyle(0x3888F8, 0xFFFFFF)
    case "azure": return GlyphCardStyle(0x0078D4, 0xFFFFFF)
    case "bash", "zsh", "fish", "nushell", "pwsh", "cmd", "terminal", "rex", "minimal":
        return GlyphCardStyle(0x2B2D31, 0xFFFFFF)
    case "bat": return GlyphCardStyle(0x31369E, 0xFFFFFF)
    case "bazel": return GlyphCardStyle(0x43A047, 0xFFFFFF)
    case "brew": return GlyphCardStyle(0xFBB040, 0x000000)
    case "btop": return GlyphCardStyle(0x1E0A08, 0xFFFFFF, colored: true)
    case "buck": return GlyphCardStyle(0xFFFFFF, 0x000000, colored: true)
    case "bun": return GlyphCardStyle(0x000000, 0xFFFFFF)
    case "cargo": return GlyphCardStyle(0xCE422B, 0xFFFFFF)
    case "clang": return GlyphCardStyle(0x262D3A, 0xFFFFFF)
    case "claude": return GlyphCardStyle(0xD97757, 0xFFFFFF)
    case "cloudflare": return GlyphCardStyle(0xF38020, 0xFFFFFF)
    case "codex": return GlyphCardStyle(0x111111, 0xFFFFFF)
    case "copilot": return GlyphCardStyle(0x000000, 0xFFFFFF)
    case "crush": return GlyphCardStyle(0x6B50FF, 0xFFFFFF)
    case "cursor": return GlyphCardStyle(0x000000, 0xFFFFFF)
    case "d2": return GlyphCardStyle(0xFFFFFF, 0xFFFFFF, colored: true)
    case "dart": return GlyphCardStyle(0x0175C2, 0xFFFFFF)
    case "devin": return GlyphCardStyle(0x20C098, 0xFFFFFF)
    case "docker": return GlyphCardStyle(0x2496ED, 0xFFFFFF)
    case "dotnet": return GlyphCardStyle(0x512BD4, 0xFFFFFF)
    case "droid": return GlyphCardStyle(0x000000, 0xFFFFFF)
    case "elixir": return GlyphCardStyle(0x8847B9, 0xFFFFFF)
    case "emacs": return GlyphCardStyle(0x7F5AB6, 0xFFFFFF)
    case "flutter": return GlyphCardStyle(0x02569B, 0xFFFFFF)
    case "gemini": return GlyphCardStyle(0x8E75B2, 0xFFFFFF)
    case "git": return GlyphCardStyle(0xF03C2E, 0xFFFFFF)
    case "github": return GlyphCardStyle(0x181717, 0xFFFFFF)
    case "gitlab": return GlyphCardStyle(0xFC6D26, 0xFFFFFF)
    case "go": return GlyphCardStyle(0x00ADD8, 0xFFFFFF)
    case "grok": return GlyphCardStyle(0x000000, 0xFFFFFF)
    case "herdr": return GlyphCardStyle(0xDF7334, 0xFFFFFF)
    case "hermes": return GlyphCardStyle(0x5B46E8, 0xFFFFFF)
    case "heroku": return GlyphCardStyle(0xFFFFFF, 0x000000, colored: true)
    case "homey": return GlyphCardStyle(0xFFFFFF, 0xFFFFFF, colored: true)
    case "htop": return GlyphCardStyle(0x009020, 0xFFFFFF)
    case "hugging-face": return GlyphCardStyle(0xFFD21E, 0x000000)
    case "hx": return GlyphCardStyle(0x281733, 0xFFFFFF)
    case "jj": return GlyphCardStyle(0xA9BEDD, 0xFFFFFF, colored: true)
    case "jupyter": return GlyphCardStyle(0xF37626, 0xFFFFFF)
    case "k9s": return GlyphCardStyle(0xFFFFFF, 0xFFFFFF, colored: true)
    case "kakoune": return GlyphCardStyle(0x1E1E1E, 0xFFFFFF, colored: true)
    case "kiro": return GlyphCardStyle(0x9040F8, 0xFFFFFF)
    case "kube": return GlyphCardStyle(0x326CE5, 0xFFFFFF)
    case "leaf": return GlyphCardStyle(0x0B1E17, 0xFFFFFF, colored: true)
    case "llama-cpp": return GlyphCardStyle(0x1F1F1F, 0xFFFFFF)
    case "mistral": return GlyphCardStyle(0xFA520F, 0xFFFFFF)
    case "neovim": return GlyphCardStyle(0x57A143, 0xFFFFFF)
    case "nix": return GlyphCardStyle(0x5277C3, 0xFFFFFF)
    case "node": return GlyphCardStyle(0x5FA04E, 0xFFFFFF)
    case "ollama": return GlyphCardStyle(0x000000, 0xFFFFFF)
    case "openclaw": return GlyphCardStyle(0xC83030, 0xFFFFFF)
    case "opencode": return GlyphCardStyle(0x000000, 0xFFFFFF)
    case "php": return GlyphCardStyle(0x777BB4, 0xFFFFFF)
    case "pi": return GlyphCardStyle(0x000000, 0xFFFFFF)
    case "pnpm": return GlyphCardStyle(0xF69220, 0xFFFFFF)
    case "podman": return GlyphCardStyle(0x892CA0, 0xFFFFFF)
    case "postgres": return GlyphCardStyle(0x4169E1, 0xFFFFFF)
    case "python": return GlyphCardStyle(0x3776AB, 0xFFFFFF)
    case "ruby": return GlyphCardStyle(0xCC342D, 0xFFFFFF)
    case "rust": return GlyphCardStyle(0x000000, 0xFFFFFF)
    case "ssh": return GlyphCardStyle(0x0D9488, 0xFFFFFF)
    case "swift": return GlyphCardStyle(0xF05138, 0xFFFFFF)
    case "tailscale": return GlyphCardStyle(0x242424, 0xFFFFFF)
    case "terraform": return GlyphCardStyle(0x844FBA, 0xFFFFFF)
    case "tmux": return GlyphCardStyle(0x1BB91F, 0xFFFFFF)
    case "top": return GlyphCardStyle(0x2B2D31, 0x98E491)
    case "uv": return GlyphCardStyle(0xDE5FE9, 0xFFFFFF)
    case "vercel": return GlyphCardStyle(0x000000, 0xFFFFFF)
    case "vim": return GlyphCardStyle(0x019733, 0xFFFFFF)
    case "vite", "vite-plus": return GlyphCardStyle(0x9135FF, 0xFFFFFF)
    case "waypoint": return GlyphCardStyle(0xFFFFFF, 0x000000, colored: true)
    case "yazi": return GlyphCardStyle(0x1E1E1E, 0xFFFFFF, colored: true)
    case "zellij": return GlyphCardStyle(0x181924, 0xFFFFFF, colored: true)
    case "zig": return GlyphCardStyle(0xF7A41D, 0x000000)
    default: return GlyphCardStyle(nil, nil)
    }
}

func isAgentGlyph(_ glyph: String) -> Bool {
    glyphProgramTier(glyph) == 2
}

/// Exact macOS Retty brand accent color resolver for the active-agent Comet/Breathing halo.
func programAccentColor(glyph: String, dark: Bool, fallback: UInt32) -> UInt32 {
    let key = glyph.lowercased()
    let explicit: UInt32? = {
        switch key {
        case "claude": return 0xD97757
        case "antigravity": return 0x3888F8
        case "gemini": return 0x9A7CF6
        case "hermes": return 0x7460FF
        case "amp": return 0xF04838
        case "crush": return 0x7B61FF
        case "devin": return 0x20C098
        case "kiro": return 0x9850FF
        case "mistral": return 0xFA520F
        case "openclaw": return 0xE04444
        case "leaf": return 0x26C485
        case "ssh": return 0x14B8A6
        case "android": return 0x3DDC84
        case "tmux": return 0x1BB91F
        case "herdr": return 0xEA7B3C
        case "zellij": return 0x7DA6C7
        default: return nil
        }
    }()
    if let explicit { return explicit }
    guard let bg = glyphCardStyle(key).bg else { return fallback }
    let r = Double((bg >> 16) & 0xFF)
    let g = Double((bg >> 8) & 0xFF)
    let b = Double(bg & 0xFF)
    let maxC = max(r, max(g, b))
    let minC = min(r, min(g, b))
    if (maxC - minC) < 38.0 || maxC < 60.0 {
        return fallback
    }
    if dark && (0.299 * r + 0.587 * g + 0.114 * b) < 110.0 {
        func lift(_ v: Double) -> UInt32 {
            UInt32(min(max((v + (255.0 - v) * 0.28).rounded(), 0), 255))
        }
        return (lift(r) << 16) | (lift(g) << 8) | lift(b)
    }
    return bg
}

private func glyphProgramTier(_ glyph: String) -> Int {
    switch glyph.lowercased() {
    case "claude", "codex", "gemini", "opencode", "cursor", "antigravity", "hermes",
         "copilot", "devin", "amp", "crush", "droid", "kiro", "openclaw", "pi",
         "grok", "ollama", "llama-cpp", "mistral", "prime-agent":
        return 2
    case "terminal", "zsh", "bash", "fish", "nushell", "pwsh", "cmd", "rex", "":
        return 0
    default:
        return 1
    }
}

func statusBadgeColor(state: String?, unseen: Bool, theme: ThemePalette) -> Color? {
    switch state {
    case "blocked": return Color(rgb: theme.blocked)
    case "error": return Color(rgb: theme.error)
    case "working": return Color(rgb: theme.working)
    case "done": return Color(rgb: theme.online)
    default: return unseen ? Color(rgb: theme.accent) : nil
    }
}

/// Single rounded-square Rex brand glyph card (pane headers, waiting list, sheets).
struct ProgramGlyphCard: View {
    let glyph: String
    let theme: ThemePalette
    var size: CGFloat = 18
    var statusColor: Color? = nil
    var ringColor: Color? = nil

    var body: some View {
        let style = glyphCardStyle(glyph)
        let bg = style.bg.map { Color(rgb: $0) } ?? Color(rgb: 0x2B2D31)
        let fg = style.fg.map { Color(rgb: $0) } ?? .white
        let corner = max(size * 0.27, 4)

        ZStack(alignment: .topTrailing) {
            ZStack {
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(bg)
                if let uiImg = GlyphImageCache.shared.image(for: glyph) {
                    if style.colored {
                        Image(uiImage: uiImg)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: size * 0.68, height: size * 0.68)
                    } else {
                        Image(uiImage: uiImg)
                            .renderingMode(.template)
                            .resizable()
                            .interpolation(.high)
                            .foregroundStyle(fg)
                            .frame(width: size * 0.68, height: size * 0.68)
                    }
                }
            }
            .frame(width: size, height: size)

            if let statusColor {
                ZStack {
                    Circle()
                        .fill(ringColor ?? Color(rgb: theme.sidebarBg))
                        .frame(width: 8, height: 8)
                    Circle()
                        .fill(statusColor)
                        .frame(width: 5.5, height: 5.5)
                }
                .offset(x: 2, y: -2)
            }
        }
        .frame(width: size, height: size)
    }
}

struct SessionStackEntry: Equatable {
    let glyph: String
    let statusPriority: Int
    let isActive: Bool
    let lastActivityMs: UInt64
}

private func pickVerticalStackGlyphs(_ entries: [SessionStackEntry], maxCount: Int = 3) -> [String] {
    guard !entries.isEmpty else { return ["terminal"] }
    let ranked = entries.enumerated().sorted { a, b in
        let au = a.element.statusPriority >= 2 ? a.element.statusPriority : 0
        let bu = b.element.statusPriority >= 2 ? b.element.statusPriority : 0
        if au != bu { return au > bu }
        let at = glyphProgramTier(a.element.glyph)
        let bt = glyphProgramTier(b.element.glyph)
        if at != bt { return at > bt }
        if a.element.isActive != b.element.isActive { return a.element.isActive }
        if a.element.lastActivityMs != b.element.lastActivityMs { return a.element.lastActivityMs > b.element.lastActivityMs }
        let ac = a.element.statusPriority == 1 ? 1 : 0
        let bc = b.element.statusPriority == 1 ? 1 : 0
        if ac != bc { return ac > bc }
        return a.offset < b.offset
    }
    var picked: [String] = []
    var seen: Set<String> = []
    var leftovers: [String] = []
    for item in ranked {
        let g = item.element.glyph.isEmpty ? "terminal" : item.element.glyph
        if seen.insert(g).inserted {
            if picked.count < maxCount { picked.append(g) }
        } else {
            leftovers.append(g)
        }
    }
    for g in leftovers where picked.count < maxCount {
        picked.append(g)
    }
    return picked.isEmpty ? ["terminal"] : picked
}

private struct SessionLandscapeCard: View {
    let glyph: String
    let cardW: CGFloat
    let cardH: CGFloat
    let bezelBg: Color
    let bezelBorder: Color

    var body: some View {
        let style = glyphCardStyle(glyph)
        let bg = style.bg.map { Color(rgb: $0) } ?? Color(rgb: 0x2B2D31)
        let fg = style.fg.map { Color(rgb: $0) } ?? .white
        let pad: CGFloat = 0.75
        let border: CGFloat = 0.75
        let outerW = cardW + (pad + border) * 2
        let outerH = cardH + (pad + border) * 2
        let innerR = max(cardH * 0.34, 3.8)
        let outerR = max(innerR + pad + border, 4.8)
        let glyphSz = max(cardH * 0.70, 8)

        ZStack {
            RoundedRectangle(cornerRadius: outerR, style: .continuous)
                .fill(bezelBg)
                .overlay(
                    RoundedRectangle(cornerRadius: outerR, style: .continuous)
                        .stroke(bezelBorder, lineWidth: border)
                )
                .shadow(color: .black.opacity(0.12), radius: 1, x: 0, y: 0.5)

            ZStack {
                RoundedRectangle(cornerRadius: innerR, style: .continuous)
                    .fill(bg)
                if let uiImg = GlyphImageCache.shared.image(for: glyph) {
                    if style.colored {
                        Image(uiImage: uiImg)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: glyphSz, height: glyphSz)
                    } else {
                        Image(uiImage: uiImg)
                            .renderingMode(.template)
                            .resizable()
                            .interpolation(.high)
                            .foregroundStyle(fg)
                            .frame(width: glyphSz, height: glyphSz)
                    }
                }
            }
            .frame(width: cardW, height: cardH)
        }
        .frame(width: outerW, height: outerH)
    }
}

/// Exact macOS Retty Sidebar Vertical Perspective Card-Deck Stack (up to 3 tapered landscape cards).
/// Scales proportionally with `slotWidth` (28pt on iPad sidebar, 40pt on iPhone native list).
struct VerticalStackedSessionGlyphs: View {
    let entries: [SessionStackEntry]
    let theme: ThemePalette
    let statusColor: Color?
    var slotWidth: CGFloat = 28

    var body: some View {
        let picked = pickVerticalStackGlyphs(entries, maxCount: 3)
        let count = picked.count
        let scale = slotWidth / 28.0
        let bezelBg = theme.dark ? Color(rgb: 0x353840) : Color.white
        let bezelBorder = theme.dark ? Color.white.opacity(0.14) : Color.black.opacity(0.13)
        let padBorder: CGFloat = 1.5
        let dotOuter = 10.0 * min(scale, 1.3)
        let dotInner = 6.5 * min(scale, 1.3)

        if count == 1 {
            let cardW = max(slotWidth - 4.0 * scale, 19)
            let cardH = cardW * 0.72
            let outerW = cardW + padBorder * 2
            let outerH = cardH + padBorder * 2
            let frontLeft = max((slotWidth - outerW) / 2, 0)
            ZStack(alignment: .topLeading) {
                SessionLandscapeCard(glyph: picked[0], cardW: cardW, cardH: cardH, bezelBg: bezelBg, bezelBorder: bezelBorder)
                    .offset(x: frontLeft, y: 0)
                if let statusColor {
                    ZStack {
                        Circle().fill(bezelBg).frame(width: dotOuter, height: dotOuter)
                        Circle().fill(statusColor).frame(width: dotInner, height: dotInner)
                    }
                    .offset(x: frontLeft + outerW - dotOuter * 0.75, y: -2.5)
                }
            }
            .frame(width: slotWidth, height: outerH, alignment: .topLeading)
        } else {
            let stepY: CGFloat = (count == 2 ? 4.2 : 3.8) * scale
            let frontW = max(slotWidth - padBorder * 2 - 0.5, 19)
            let frontH: CGFloat = (count == 2 ? 17.0 : 16.0) * scale
            let taperW: CGFloat = 2.6 * scale
            let taperH: CGFloat = 1.4 * scale
            let frontOuterW = frontW + padBorder * 2
            let frontOuterH = frontH + padBorder * 2
            let frontTop = stepY * CGFloat(count - 1)
            let frontLeft = max((slotWidth - frontOuterW) / 2, 0)
            let totalH = frontOuterH + frontTop

            ZStack(alignment: .topLeading) {
                ForEach((0..<count).reversed(), id: \.self) { idx in
                    let cardW = max(frontW - taperW * CGFloat(idx), 12)
                    let cardH = max(frontH - taperH * CGFloat(idx), 10)
                    let outerW = cardW + padBorder * 2
                    let top = stepY * CGFloat(count - 1 - idx)
                    let left = max((slotWidth - outerW) / 2, 0)
                    SessionLandscapeCard(glyph: picked[idx], cardW: cardW, cardH: cardH, bezelBg: bezelBg, bezelBorder: bezelBorder)
                        .offset(x: left, y: top)
                }
                if let statusColor {
                    ZStack {
                        Circle().fill(bezelBg).frame(width: dotOuter, height: dotOuter)
                        Circle().fill(statusColor).frame(width: dotInner, height: dotInner)
                    }
                    .offset(x: frontLeft + frontOuterW - dotOuter * 0.75, y: max(frontTop - 3.5, 0))
                }
            }
            .frame(width: slotWidth, height: totalH, alignment: .topLeading)
        }
    }
}

extension View {
    @ViewBuilder
    func rettyGlassCapsule() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.interactive(), in: .capsule)
        } else {
            self
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(Color.primary.opacity(0.12), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.12), radius: 10, x: 0, y: 4)
        }
    }

    @ViewBuilder
    func rettyGlassCircle() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.interactive(), in: .circle)
        } else {
            self
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().stroke(Color.primary.opacity(0.12), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.12), radius: 10, x: 0, y: 4)
        }
    }
}

/// Exact macOS Retty Tab Bar Horizontal Overlapping Stack (up to 4 rounded-square brand cards).
struct HorizontalStackedTabGlyphs: View {
    let glyphs: [String]
    let theme: ThemePalette
    let ringColor: Color
    var tileSize: CGFloat = 17
    var statusColor: Color? = nil

    private var picked: [String] {
        let maxStack = 4
        var distinct: [String] = []
        var seen: Set<String> = []
        var leftovers: [String] = []
        for raw in glyphs {
            let g = raw.isEmpty ? "terminal" : raw
            if seen.insert(g).inserted {
                if distinct.count < maxStack { distinct.append(g) }
            } else {
                leftovers.append(g)
            }
        }
        for g in leftovers where distinct.count < maxStack {
            distinct.append(g)
        }
        return distinct.isEmpty ? ["terminal"] : distinct
    }

    var body: some View {
        let items = picked
        if items.count == 1 {
            ProgramGlyphCard(
                glyph: items[0],
                theme: theme,
                size: tileSize,
                statusColor: statusColor,
                ringColor: ringColor
            )
        } else {
            let step = max(tileSize * 0.36, 5.5)
            let ring: CGFloat = 1.0
            let outer = tileSize + ring * 2
            let totalW = outer + step * CGFloat(items.count - 1)
            let outerR = max(tileSize * 0.27 + ring, 4)

            ZStack(alignment: .topLeading) {
                ForEach((0..<items.count).reversed(), id: \.self) { idx in
                    ZStack {
                        RoundedRectangle(cornerRadius: outerR, style: .continuous)
                            .fill(ringColor)
                        ProgramGlyphCard(glyph: items[idx], theme: theme, size: tileSize, statusColor: nil, ringColor: ringColor)
                    }
                    .frame(width: outer, height: outer)
                    .offset(x: step * CGFloat(idx), y: 0)
                }
                if let statusColor {
                    ZStack {
                        Circle().fill(ringColor).frame(width: 8.5, height: 8.5)
                        Circle().fill(statusColor).frame(width: 5.5, height: 5.5)
                    }
                    .offset(x: outer - 6, y: -2)
                }
            }
            .frame(width: totalW, height: outer, alignment: .topLeading)
        }
    }
}
