import SwiftUI

enum WorkingIconEffect: String, CaseIterable, Identifiable {
    case comet = "comet"
    case breathe = "breathe"
    case off = "off"

    var id: String { rawValue }

    func label(lang: AppLanguage) -> String {
        switch self {
        case .comet: return L10n.tr("settings.glow_comet", lang: lang)
        case .breathe: return L10n.tr("settings.glow_breathe", lang: lang)
        case .off: return L10n.tr("settings.glow_off", lang: lang)
        }
    }
}

/// Exact macOS Retty notched pane geometry (`src/ui/workspace/effects.rs`).
enum PaneCutoutMetrics {
    static let cornerRadius: CGFloat = 12.0
    static let cornerIconSize: CGFloat = 22.0
    static let cornerIconInset: CGFloat = 4.0
    static let headerHeight: CGFloat = 30.0
    static let notchSize: CGFloat = 31.0
    static let notchOuterR: CGFloat = 8.0
    static let notchInnerR: CGFloat = 11.0
}

/// Closed vector shape for a pane card whose top-left corner curves smoothly around
/// the floating 22×22 process/agent icon (`build_notched_pane_path` in macOS Retty).
struct NotchedPaneShape: Shape {
    var cornerRadius: CGFloat = PaneCutoutMetrics.cornerRadius
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let k: CGFloat = 0.552_284_75
        let w = rect.width
        let h = rect.height
        guard w > 2, h > 2 else { return path }

        let s = -inset
        let x0 = rect.minX
        let y0 = rect.minY
        let xl = x0 - s
        let xr = x0 + w + s
        let yt = y0 - s
        let yb = y0 + h + s
        let rOut = min(min(max(cornerRadius + s, 1), (xr - xl) * 0.45), (yb - yt) * 0.45)

        let nx = PaneCutoutMetrics.notchSize
        let ny = PaneCutoutMetrics.notchSize
        let rn = PaneCutoutMetrics.notchOuterR
        let ri = PaneCutoutMetrics.notchInnerR
        let canNotch = w >= nx + rn + cornerRadius + 4 && h >= ny + rn + cornerRadius + 4

        if !canNotch {
            path.addRoundedRect(
                in: CGRect(x: xl, y: yt, width: xr - xl, height: yb - yt),
                cornerSize: CGSize(width: rOut, height: rOut),
                style: .continuous
            )
            return path
        }

        let xN = x0 + nx - s
        let yN = y0 + ny - s
        let rN = max(rn + s, 1)
        let rIn = max(ri - s, 0.75)

        // 1. Start on top edge immediately after the top-left notch entry arc
        path.move(to: CGPoint(x: xN + rN, y: yt))

        // 2. Top edge -> top-right convex corner
        path.addLine(to: CGPoint(x: xr - rOut, y: yt))
        path.addCurve(
            to: CGPoint(x: xr, y: yt + rOut),
            control1: CGPoint(x: xr - rOut + k * rOut, y: yt),
            control2: CGPoint(x: xr, y: yt + rOut - k * rOut)
        )

        // 3. Right edge -> bottom-right convex corner
        path.addLine(to: CGPoint(x: xr, y: yb - rOut))
        path.addCurve(
            to: CGPoint(x: xr - rOut, y: yb),
            control1: CGPoint(x: xr, y: yb - rOut + k * rOut),
            control2: CGPoint(x: xr - rOut + k * rOut, y: yb)
        )

        // 4. Bottom edge -> bottom-left convex corner
        path.addLine(to: CGPoint(x: xl + rOut, y: yb))
        path.addCurve(
            to: CGPoint(x: xl, y: yb - rOut),
            control1: CGPoint(x: xl + rOut - k * rOut, y: yb),
            control2: CGPoint(x: xl, y: yb - rOut + k * rOut)
        )

        // 5. Left edge up -> notch left-exit convex corner
        path.addLine(to: CGPoint(x: xl, y: yN + rN))
        path.addCurve(
            to: CGPoint(x: xl + rN, y: yN),
            control1: CGPoint(x: xl, y: yN + rN - k * rN),
            control2: CGPoint(x: xl + rN - k * rN, y: yN)
        )

        // 6. Notch bottom shelf -> inner CONCAVE fillet hugging the floating icon
        path.addLine(to: CGPoint(x: xN - rIn, y: yN))
        path.addCurve(
            to: CGPoint(x: xN, y: yN - rIn),
            control1: CGPoint(x: xN - rIn + k * rIn, y: yN),
            control2: CGPoint(x: xN, y: yN - rIn + k * rIn)
        )

        // 7. Notch vertical wall up -> top-entry convex corner back onto top edge
        path.addLine(to: CGPoint(x: xN, y: yt + rN))
        path.addCurve(
            to: CGPoint(x: xN + rN, y: yt),
            control1: CGPoint(x: xN, y: yt + rN - k * rN),
            control2: CGPoint(x: xN + rN - k * rN, y: yt)
        )

        path.closeSubpath()
        return path
    }
}

/// Animated macOS Retty active-agent icon halo (`Comet` orbiting light-tail or `Breathe` cosine ring).
struct WorkingIconGlowView: View {
    let effect: WorkingIconEffect
    let colorRgb: UInt32
    let isDark: Bool
    let size: CGFloat

    var body: some View {
        if effect == .off {
            EmptyView()
        } else {
            let duration: Double = effect == .comet ? 1.45 : 1.90
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let elapsed = timeline.date.timeIntervalSinceReferenceDate
                let progress = CGFloat((elapsed.truncatingRemainder(dividingBy: duration)) / duration)
                Canvas { ctx, canvasSize in
                    let rect = CGRect(origin: .zero, size: canvasSize)
                    switch effect {
                    case .comet:
                        drawComet(ctx: &ctx, rect: rect, progress: progress, colorRgb: colorRgb, isDark: isDark)
                    case .breathe:
                        drawBreathe(ctx: &ctx, rect: rect, progress: progress, colorRgb: colorRgb, isDark: isDark)
                    case .off:
                        break
                    }
                }
            }
            .frame(width: size, height: size)
            .allowsHitTesting(false)
        }
    }

    private func drawComet(
        ctx: inout GraphicsContext,
        rect: CGRect,
        progress: CGFloat,
        colorRgb: UInt32,
        isDark: Bool
    ) {
        let x0 = rect.minX + 1.5
        let y0 = rect.minY + 1.5
        let w = max(rect.width - 3.0, 2.0)
        let h = max(rect.height - 3.0, 2.0)
        let r = min(max(w * 0.30, 5.5), 7.6)

        // 1. Subtle orbital guide ring
        let ringPath = Path(
            roundedRect: CGRect(x: x0, y: y0, width: w, height: h),
            cornerRadius: r,
            style: .continuous
        )
        ctx.stroke(
            ringPath,
            with: .color(Color(rgb: colorRgb, alpha: isDark ? 0.15 : 0.12)),
            lineWidth: 1.0
        )

        // 2. Tapering luminous comet tail (14 segments for smooth mobile 120Hz look)
        let tailLen: CGFloat = 0.44
        let segs = 14
        var pts: [CGPoint] = []
        pts.reserveCapacity(segs + 1)
        for i in 0...segs {
            let u = CGFloat(i) / CGFloat(segs)
            let t = progress - (1.0 - u) * tailLen
            pts.append(sampleRoundedRectPoint(x0: x0, y0: y0, w: w, h: h, r: r, t: t))
        }

        for i in 0..<segs {
            let u = (CGFloat(i) + 0.5) / CGFloat(segs)
            let ease = u * u
            var seg = Path()
            seg.move(to: pts[i])
            seg.addLine(to: pts[i + 1])

            // Outer optical bloom halo
            let glowW = 1.4 + 3.0 * ease
            let glowA = (isDark ? 0.34 : 0.24) * Double(ease)
            if glowA > 0.004 {
                ctx.stroke(
                    seg,
                    with: .color(Color(rgb: colorRgb, alpha: min(glowA, 1.0))),
                    style: StrokeStyle(lineWidth: glowW, lineCap: .round)
                )
            }

            // Core bright light tail (warms toward luminous white near head)
            let coreW = 0.75 + 1.45 * ease
            let coreA = 0.94 * Double(ease)
            if coreA > 0.004 {
                let u4 = u * u * u * u
                let hotRgb = lerpRgb(colorRgb, 0xFFFFFF, t: u4 * (isDark ? 0.72 : 0.55))
                ctx.stroke(
                    seg,
                    with: .color(Color(rgb: hotRgb, alpha: min(coreA, 1.0))),
                    style: StrokeStyle(lineWidth: coreW, lineCap: .round)
                )
            }
        }

        // 3. Hot bright comet head point + soft bloom circle
        if let head = pts.last {
            let bloomR: CGFloat = 3.2
            let bloomRect = CGRect(x: head.x - bloomR, y: head.y - bloomR, width: bloomR * 2, height: bloomR * 2)
            ctx.fill(
                Path(ellipseIn: bloomRect),
                with: .color(Color(rgb: colorRgb, alpha: isDark ? 0.28 : 0.21))
            )

            let coreR: CGFloat = 1.45
            let coreRect = CGRect(x: head.x - coreR, y: head.y - coreR, width: coreR * 2, height: coreR * 2)
            let headRgb = lerpRgb(colorRgb, 0xFFFFFF, t: isDark ? 0.85 : 0.72)
            ctx.fill(
                Path(ellipseIn: coreRect),
                with: .color(Color(rgb: headRgb, alpha: 0.96))
            )
        }
    }

    private func drawBreathe(
        ctx: inout GraphicsContext,
        rect: CGRect,
        progress: CGFloat,
        colorRgb: UInt32,
        isDark: Bool
    ) {
        let x0 = rect.minX + 1.5
        let y0 = rect.minY + 1.5
        let w = max(rect.width - 3.0, 2.0)
        let h = max(rect.height - 3.0, 2.0)
        let r = min(max(w * 0.30, 5.5), 7.6)

        // Smooth cosine breath: 0.0 -> 1.0 -> 0.0
        let breath = 0.5 - 0.5 * cos(progress * .pi * 2.0)
        let ringPath = Path(
            roundedRect: CGRect(x: x0, y: y0, width: w, height: h),
            cornerRadius: r,
            style: .continuous
        )

        // 1. Wide ambient aura
        let auraW = 3.2 + 2.4 * breath
        let auraA = isDark ? (0.10 + 0.24 * Double(breath)) : (0.08 + 0.18 * Double(breath))
        ctx.stroke(ringPath, with: .color(Color(rgb: colorRgb, alpha: min(auraA, 1.0))), lineWidth: auraW)

        // 2. Mid optical bloom ring
        let bloomW = 1.8 + 1.3 * breath
        let bloomA = isDark ? (0.18 + 0.36 * Double(breath)) : (0.14 + 0.28 * Double(breath))
        ctx.stroke(ringPath, with: .color(Color(rgb: colorRgb, alpha: min(bloomA, 1.0))), lineWidth: bloomW)

        // 3. Crisp luminous core rim (warms toward white at peak breath)
        let coreW = 1.0 + 0.65 * breath
        let coreA = 0.34 + 0.62 * Double(breath)
        let coreRgb = lerpRgb(colorRgb, 0xFFFFFF, t: breath * breath * (isDark ? 0.55 : 0.42))
        ctx.stroke(ringPath, with: .color(Color(rgb: coreRgb, alpha: min(coreA, 1.0))), lineWidth: coreW)
    }

    private func sampleRoundedRectPoint(
        x0: CGFloat,
        y0: CGFloat,
        w: CGFloat,
        h: CGFloat,
        r rawR: CGFloat,
        t: CGFloat
    ) -> CGPoint {
        let r = max(min(rawR, min(w * 0.5, h * 0.5)), 0)
        let sx = max(w - 2 * r, 0)
        let sy = max(h - 2 * r, 0)
        let arc = CGFloat.pi * 0.5 * r
        let total = 2 * (sx + sy) + 4 * arc
        guard total > 1e-4 else { return CGPoint(x: x0, y: y0) }

        var fracT = t.truncatingRemainder(dividingBy: 1.0)
        if fracT < 0 { fracT += 1.0 }
        var d = fracT * total

        // 1. Top straight
        if d <= sx { return CGPoint(x: x0 + r + d, y: y0) }
        d -= sx
        // 2. Top-right arc (-π/2 -> 0)
        if d <= arc {
            let a = -CGFloat.pi * 0.5 + (d / arc) * CGFloat.pi * 0.5
            return CGPoint(x: x0 + w - r + r * cos(a), y: y0 + r + r * sin(a))
        }
        d -= arc
        // 3. Right straight
        if d <= sy { return CGPoint(x: x0 + w, y: y0 + r + d) }
        d -= sy
        // 4. Bottom-right arc (0 -> π/2)
        if d <= arc {
            let a = (d / arc) * CGFloat.pi * 0.5
            return CGPoint(x: x0 + w - r + r * cos(a), y: y0 + h - r + r * sin(a))
        }
        d -= arc
        // 5. Bottom straight
        if d <= sx { return CGPoint(x: x0 + w - r - d, y: y0 + h) }
        d -= sx
        // 6. Bottom-left arc (π/2 -> π)
        if d <= arc {
            let a = CGFloat.pi * 0.5 + (d / arc) * CGFloat.pi * 0.5
            return CGPoint(x: x0 + r + r * cos(a), y: y0 + h - r + r * sin(a))
        }
        d -= arc
        // 7. Left straight
        if d <= sy { return CGPoint(x: x0, y: y0 + h - r - d) }
        d -= sy
        // 8. Top-left arc (π -> 3π/2)
        let frac = arc > 1e-4 ? min(max(d / arc, 0), 1) : 0
        let a = CGFloat.pi + frac * CGFloat.pi * 0.5
        return CGPoint(x: x0 + r + r * cos(a), y: y0 + r + r * sin(a))
    }

    private func lerpRgb(_ a: UInt32, _ b: UInt32, t rawT: CGFloat) -> UInt32 {
        let t = min(max(rawT, 0), 1)
        func mix(_ ca: UInt32, _ cb: UInt32) -> UInt32 {
            let val = CGFloat(ca) + (CGFloat(cb) - CGFloat(ca)) * t
            return UInt32(min(max(val.rounded(), 0), 255))
        }
        let r = mix((a >> 16) & 0xFF, (b >> 16) & 0xFF)
        let g = mix((a >> 8) & 0xFF, (b >> 8) & 0xFF)
        let bl = mix(a & 0xFF, b & 0xFF)
        return (r << 16) | (g << 8) | bl
    }
}
