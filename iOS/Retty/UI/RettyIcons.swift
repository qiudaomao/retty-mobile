import SwiftUI
import UIKit

/// Exact 16×16 Lucide-style stroke icons matching macOS Retty (`src/ui/icons.rs`).
enum RettyIcons {
    /// Material `EditNote`-style compose icon (text lines + pencil), matching Android's terminal composer button.
    static func editNote(color: Color, size: CGFloat = 17) -> some View {
        strokeCanvas(size: size, color: color, strokeWidth16: 1.45) { ctx, s, style, c in
            var lines = Path()
            lines.move(to: CGPoint(x: 2.0 * s, y: 4.0 * s))
            lines.addLine(to: CGPoint(x: 11.4 * s, y: 4.0 * s))
            lines.move(to: CGPoint(x: 2.0 * s, y: 7.4 * s))
            lines.addLine(to: CGPoint(x: 11.4 * s, y: 7.4 * s))
            lines.move(to: CGPoint(x: 2.0 * s, y: 10.8 * s))
            lines.addLine(to: CGPoint(x: 6.8 * s, y: 10.8 * s))
            ctx.stroke(lines, with: .color(c), style: style)

            var pencil = Path()
            pencil.move(to: CGPoint(x: 8.8 * s, y: 13.6 * s))
            pencil.addLine(to: CGPoint(x: 9.3 * s, y: 11.4 * s))
            pencil.addLine(to: CGPoint(x: 13.1 * s, y: 7.6 * s))
            pencil.addLine(to: CGPoint(x: 14.6 * s, y: 9.1 * s))
            pencil.addLine(to: CGPoint(x: 10.8 * s, y: 12.9 * s))
            pencil.closeSubpath()
            ctx.stroke(pencil, with: .color(c), style: StrokeStyle(lineWidth: 1.25 * s, lineCap: .round, lineJoin: .round))
        }
    }

    static func editNoteUIImage(size: CGFloat = 18) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        let img = renderer.image { ctx in
            let s = size / 16.0
            let cg = ctx.cgContext
            cg.setStrokeColor(UIColor.black.cgColor)
            cg.setLineCap(.round)
            cg.setLineJoin(.round)

            cg.setLineWidth(1.45 * s)
            cg.move(to: CGPoint(x: 2.0 * s, y: 4.0 * s))
            cg.addLine(to: CGPoint(x: 11.4 * s, y: 4.0 * s))
            cg.move(to: CGPoint(x: 2.0 * s, y: 7.4 * s))
            cg.addLine(to: CGPoint(x: 11.4 * s, y: 7.4 * s))
            cg.move(to: CGPoint(x: 2.0 * s, y: 10.8 * s))
            cg.addLine(to: CGPoint(x: 6.8 * s, y: 10.8 * s))
            cg.strokePath()

            cg.setLineWidth(1.25 * s)
            cg.move(to: CGPoint(x: 8.8 * s, y: 13.6 * s))
            cg.addLine(to: CGPoint(x: 9.3 * s, y: 11.4 * s))
            cg.addLine(to: CGPoint(x: 13.1 * s, y: 7.6 * s))
            cg.addLine(to: CGPoint(x: 14.6 * s, y: 9.1 * s))
            cg.addLine(to: CGPoint(x: 10.8 * s, y: 12.9 * s))
            cg.closePath()
            cg.strokePath()
        }
        return img.withRenderingMode(.alwaysTemplate)
    }
    private static func strokeCanvas(
        size: CGFloat,
        color: Color,
        strokeWidth16: CGFloat = 1.4,
        draw: @escaping (inout GraphicsContext, CGFloat, StrokeStyle, Color) -> Void
    ) -> some View {
        Canvas { ctx, sz in
            let s = min(sz.width, sz.height) / 16.0
            let style = StrokeStyle(
                lineWidth: strokeWidth16 * s,
                lineCap: .round,
                lineJoin: .round
            )
            draw(&ctx, s, style, color)
        }
        .frame(width: size, height: size)
    }

    static func sidebar(color: Color, size: CGFloat = 15.5) -> some View {
        strokeCanvas(size: size, color: color, strokeWidth16: 1.4) { ctx, s, style, c in
            let rect = CGRect(x: 2 * s, y: 2.5 * s, width: 12 * s, height: 11 * s)
            ctx.stroke(Path(roundedRect: rect, cornerRadius: 2 * s), with: .color(c), style: style)
            var line = Path()
            line.move(to: CGPoint(x: 6 * s, y: 2.5 * s))
            line.addLine(to: CGPoint(x: 6 * s, y: 13.5 * s))
            ctx.stroke(line, with: .color(c), style: style)
        }
    }

    static func eye(color: Color, size: CGFloat = 15.5) -> some View {
        strokeCanvas(size: size, color: color, strokeWidth16: 1.4) { ctx, s, style, c in
            var p = Path()
            p.move(to: CGPoint(x: 1.5 * s, y: 8 * s))
            p.addCurve(to: CGPoint(x: 8 * s, y: 3.8 * s), control1: CGPoint(x: 3.9 * s, y: 3.8 * s), control2: CGPoint(x: 6 * s, y: 3.8 * s))
            p.addCurve(to: CGPoint(x: 14.5 * s, y: 8 * s), control1: CGPoint(x: 10 * s, y: 3.8 * s), control2: CGPoint(x: 12.1 * s, y: 3.8 * s))
            p.addCurve(to: CGPoint(x: 8 * s, y: 12.2 * s), control1: CGPoint(x: 12.1 * s, y: 12.2 * s), control2: CGPoint(x: 10 * s, y: 12.2 * s))
            p.addCurve(to: CGPoint(x: 1.5 * s, y: 8 * s), control1: CGPoint(x: 6 * s, y: 12.2 * s), control2: CGPoint(x: 3.9 * s, y: 12.2 * s))
            p.closeSubpath()
            ctx.stroke(p, with: .color(c), style: style)
            let pupil = Path(ellipseIn: CGRect(x: 6.1 * s, y: 6.1 * s, width: 3.8 * s, height: 3.8 * s))
            ctx.stroke(pupil, with: .color(c), style: style)
        }
    }

    static func gitBranch(color: Color, size: CGFloat = 12) -> some View {
        strokeCanvas(size: size, color: color, strokeWidth16: 1.4) { ctx, s, style, c in
            var stem = Path()
            stem.move(to: CGPoint(x: 4.5 * s, y: 3 * s))
            stem.addLine(to: CGPoint(x: 4.5 * s, y: 10.7 * s))
            ctx.stroke(stem, with: .color(c), style: style)
            ctx.stroke(Path(ellipseIn: CGRect(x: 9.7 * s, y: 2.7 * s, width: 3.6 * s, height: 3.6 * s)), with: .color(c), style: style)
            ctx.stroke(Path(ellipseIn: CGRect(x: 2.7 * s, y: 10.7 * s, width: 3.6 * s, height: 3.6 * s)), with: .color(c), style: style)
            var branch = Path()
            branch.move(to: CGPoint(x: 11.5 * s, y: 6.3 * s))
            branch.addCurve(to: CGPoint(x: 4.5 * s, y: 10.7 * s), control1: CGPoint(x: 11.5 * s, y: 9.6 * s), control2: CGPoint(x: 8.2 * s, y: 10.7 * s))
            ctx.stroke(branch, with: .color(c), style: style)
        }
    }

    static func plus(color: Color, size: CGFloat = 14.5) -> some View {
        strokeCanvas(size: size, color: color, strokeWidth16: 1.6) { ctx, s, style, c in
            var p = Path()
            p.move(to: CGPoint(x: 8 * s, y: 3.2 * s))
            p.addLine(to: CGPoint(x: 8 * s, y: 12.8 * s))
            p.move(to: CGPoint(x: 3.2 * s, y: 8 * s))
            p.addLine(to: CGPoint(x: 12.8 * s, y: 8 * s))
            ctx.stroke(p, with: .color(c), style: style)
        }
    }

    static func close(color: Color, size: CGFloat = 12.5) -> some View {
        strokeCanvas(size: size, color: color, strokeWidth16: 1.6) { ctx, s, style, c in
            var p = Path()
            p.move(to: CGPoint(x: 4.2 * s, y: 4.2 * s))
            p.addLine(to: CGPoint(x: 11.8 * s, y: 11.8 * s))
            p.move(to: CGPoint(x: 11.8 * s, y: 4.2 * s))
            p.addLine(to: CGPoint(x: 4.2 * s, y: 11.8 * s))
            ctx.stroke(p, with: .color(c), style: style)
        }
    }

    static func splitRight(color: Color, size: CGFloat = 14) -> some View {
        strokeCanvas(size: size, color: color, strokeWidth16: 1.4) { ctx, s, style, c in
            ctx.stroke(Path(roundedRect: CGRect(x: 2 * s, y: 2.5 * s, width: 12 * s, height: 11 * s), cornerRadius: 2 * s), with: .color(c), style: style)
            var p = Path()
            p.move(to: CGPoint(x: 8 * s, y: 2.5 * s))
            p.addLine(to: CGPoint(x: 8 * s, y: 13.5 * s))
            ctx.stroke(p, with: .color(c), style: style)
        }
    }

    static func splitDown(color: Color, size: CGFloat = 14) -> some View {
        strokeCanvas(size: size, color: color, strokeWidth16: 1.4) { ctx, s, style, c in
            ctx.stroke(Path(roundedRect: CGRect(x: 2 * s, y: 2.5 * s, width: 12 * s, height: 11 * s), cornerRadius: 2 * s), with: .color(c), style: style)
            var p = Path()
            p.move(to: CGPoint(x: 2 * s, y: 8 * s))
            p.addLine(to: CGPoint(x: 14 * s, y: 8 * s))
            ctx.stroke(p, with: .color(c), style: style)
        }
    }

    static func zoom(zoomed: Bool, color: Color, size: CGFloat = 13.5) -> some View {
        strokeCanvas(size: size, color: color, strokeWidth16: 1.45) { ctx, s, style, c in
            var p = Path()
            if !zoomed {
                p.move(to: CGPoint(x: 10 * s, y: 2.5 * s))
                p.addLine(to: CGPoint(x: 13.5 * s, y: 2.5 * s))
                p.addLine(to: CGPoint(x: 13.5 * s, y: 6 * s))
                p.move(to: CGPoint(x: 6 * s, y: 13.5 * s))
                p.addLine(to: CGPoint(x: 2.5 * s, y: 13.5 * s))
                p.addLine(to: CGPoint(x: 2.5 * s, y: 10 * s))
                p.move(to: CGPoint(x: 13.5 * s, y: 2.5 * s))
                p.addLine(to: CGPoint(x: 9.3 * s, y: 6.7 * s))
                p.move(to: CGPoint(x: 2.5 * s, y: 13.5 * s))
                p.addLine(to: CGPoint(x: 6.7 * s, y: 9.3 * s))
            } else {
                p.move(to: CGPoint(x: 9.5 * s, y: 3 * s))
                p.addLine(to: CGPoint(x: 9.5 * s, y: 6.5 * s))
                p.addLine(to: CGPoint(x: 13 * s, y: 6.5 * s))
                p.move(to: CGPoint(x: 6.5 * s, y: 13 * s))
                p.addLine(to: CGPoint(x: 6.5 * s, y: 9.5 * s))
                p.addLine(to: CGPoint(x: 3 * s, y: 9.5 * s))
                p.move(to: CGPoint(x: 13.5 * s, y: 2.5 * s))
                p.addLine(to: CGPoint(x: 9.5 * s, y: 6.5 * s))
                p.move(to: CGPoint(x: 2.5 * s, y: 13.5 * s))
                p.addLine(to: CGPoint(x: 6.5 * s, y: 9.5 * s))
            }
            ctx.stroke(p, with: .color(c), style: style)
        }
    }

    static func floatToggle(isFloating: Bool, color: Color, size: CGFloat = 14) -> some View {
        strokeCanvas(size: size, color: color, strokeWidth16: 1.35) { ctx, s, style, c in
            if !isFloating {
                var outer = Path()
                outer.move(to: CGPoint(x: 5.8 * s, y: 3 * s))
                outer.addLine(to: CGPoint(x: 3.5 * s, y: 3 * s))
                outer.addArc(center: CGPoint(x: 3.5 * s, y: 4.5 * s), radius: 1.5 * s, startAngle: .degrees(270), endAngle: .degrees(180), clockwise: true)
                outer.addLine(to: CGPoint(x: 2 * s, y: 11.5 * s))
                outer.addArc(center: CGPoint(x: 3.5 * s, y: 11.5 * s), radius: 1.5 * s, startAngle: .degrees(180), endAngle: .degrees(90), clockwise: true)
                outer.addLine(to: CGPoint(x: 10.5 * s, y: 13 * s))
                outer.addArc(center: CGPoint(x: 10.5 * s, y: 11.5 * s), radius: 1.5 * s, startAngle: .degrees(90), endAngle: .degrees(0), clockwise: true)
                outer.addLine(to: CGPoint(x: 12 * s, y: 9.8 * s))
                ctx.stroke(outer, with: .color(c), style: style)
                ctx.stroke(Path(roundedRect: CGRect(x: 6.5 * s, y: 2.2 * s, width: 7.3 * s, height: 5.6 * s), cornerRadius: 1.2 * s), with: .color(c), style: style)
            } else {
                ctx.stroke(Path(roundedRect: CGRect(x: 2 * s, y: 2.5 * s, width: 12 * s, height: 11 * s), cornerRadius: 2 * s), with: .color(c), style: style)
                var arr = Path()
                arr.move(to: CGPoint(x: 10.2 * s, y: 6 * s))
                arr.addLine(to: CGPoint(x: 7.5 * s, y: 8.7 * s))
                arr.addLine(to: CGPoint(x: 7.5 * s, y: 6.2 * s))
                ctx.stroke(arr, with: .color(c), style: style)
                ctx.stroke(Path(roundedRect: CGRect(x: 3.5 * s, y: 9.6 * s, width: 9 * s, height: 2.2 * s), cornerRadius: 0.6 * s), with: .color(c), style: style)
            }
        }
    }

    static func newFloat(color: Color, size: CGFloat = 14.5) -> some View {
        strokeCanvas(size: size, color: color, strokeWidth16: 1.35) { ctx, s, style, c in
            var outer = Path()
            outer.move(to: CGPoint(x: 5.8 * s, y: 3 * s))
            outer.addLine(to: CGPoint(x: 3.5 * s, y: 3 * s))
            outer.addArc(center: CGPoint(x: 3.5 * s, y: 4.5 * s), radius: 1.5 * s, startAngle: .degrees(270), endAngle: .degrees(180), clockwise: true)
            outer.addLine(to: CGPoint(x: 2 * s, y: 11.5 * s))
            outer.addArc(center: CGPoint(x: 3.5 * s, y: 11.5 * s), radius: 1.5 * s, startAngle: .degrees(180), endAngle: .degrees(90), clockwise: true)
            outer.addLine(to: CGPoint(x: 10.5 * s, y: 13 * s))
            outer.addArc(center: CGPoint(x: 10.5 * s, y: 11.5 * s), radius: 1.5 * s, startAngle: .degrees(90), endAngle: .degrees(0), clockwise: true)
            outer.addLine(to: CGPoint(x: 12 * s, y: 9.5 * s))
            ctx.stroke(outer, with: .color(c), style: style)
            ctx.stroke(Path(roundedRect: CGRect(x: 6.8 * s, y: 2 * s, width: 7.2 * s, height: 5.8 * s), cornerRadius: 1.2 * s), with: .color(c), style: style)
            var plus = Path()
            plus.move(to: CGPoint(x: 10.4 * s, y: 3.6 * s))
            plus.addLine(to: CGPoint(x: 10.4 * s, y: 6.2 * s))
            plus.move(to: CGPoint(x: 9.1 * s, y: 4.9 * s))
            plus.addLine(to: CGPoint(x: 11.7 * s, y: 4.9 * s))
            ctx.stroke(plus, with: .color(c), style: style)
        }
    }

    static func settings(color: Color, size: CGFloat = 15) -> some View {
        strokeCanvas(size: size, color: color, strokeWidth16: 1.35) { ctx, s, style, c in
            ctx.stroke(Path(ellipseIn: CGRect(x: 5.8 * s, y: 5.8 * s, width: 4.4 * s, height: 4.4 * s)), with: .color(c), style: style)
            let pts: [(CGFloat, CGFloat)] = [
                (13.0, 8.0), (12.92, 7.12), (14.25, 6.09), (13.05, 4.01),
                (11.48, 4.54), (9.96, 3.66), (9.6, 2.0), (6.4, 2.0),
                (6.04, 3.66), (4.52, 4.54), (2.95, 4.01), (1.75, 6.09),
                (3.08, 7.12), (3.08, 8.88), (1.75, 9.91), (2.95, 11.99),
                (4.52, 11.46), (6.04, 12.34), (6.4, 14.0), (9.6, 14.0),
                (9.96, 12.34), (11.48, 11.46), (13.05, 11.99), (14.25, 9.91),
                (12.92, 8.88),
            ]
            var p = Path()
            for (i, pt) in pts.enumerated() {
                let cg = CGPoint(x: pt.0 * s, y: pt.1 * s)
                if i == 0 { p.move(to: cg) } else { p.addLine(to: cg) }
            }
            p.closeSubpath()
            ctx.stroke(p, with: .color(c), style: style)
        }
    }

    static func globe(color: Color, size: CGFloat = 14) -> some View {
        strokeCanvas(size: size, color: color, strokeWidth16: 1.35) { ctx, s, style, c in
            ctx.stroke(Path(ellipseIn: CGRect(x: 2.4 * s, y: 2.4 * s, width: 11.2 * s, height: 11.2 * s)), with: .color(c), style: style)
            var eq = Path()
            eq.move(to: CGPoint(x: 2.5 * s, y: 8 * s))
            eq.addLine(to: CGPoint(x: 13.5 * s, y: 8 * s))
            ctx.stroke(eq, with: .color(c), style: style)
            var mer = Path()
            mer.move(to: CGPoint(x: 8 * s, y: 2.4 * s))
            mer.addCurve(to: CGPoint(x: 8 * s, y: 13.6 * s), control1: CGPoint(x: 10.6 * s, y: 4.4 * s), control2: CGPoint(x: 10.6 * s, y: 11.6 * s))
            mer.addCurve(to: CGPoint(x: 8 * s, y: 2.4 * s), control1: CGPoint(x: 5.4 * s, y: 11.6 * s), control2: CGPoint(x: 5.4 * s, y: 4.4 * s))
            ctx.stroke(mer, with: .color(c), style: style)
        }
    }

    static func refresh(color: Color, size: CGFloat = 13) -> some View {
        strokeCanvas(size: size, color: color, strokeWidth16: 1.45) { ctx, s, style, c in
            var arc = Path()
            arc.addArc(center: CGPoint(x: 8 * s, y: 8 * s), radius: 5.2 * s, startAngle: .degrees(0), endAngle: .degrees(305), clockwise: false)
            ctx.stroke(arc, with: .color(c), style: style)
            var head = Path()
            head.move(to: CGPoint(x: 13.5 * s, y: 2.5 * s))
            head.addLine(to: CGPoint(x: 13.5 * s, y: 5.5 * s))
            head.addLine(to: CGPoint(x: 10.5 * s, y: 5.5 * s))
            ctx.stroke(head, with: .color(c), style: style)
        }
    }

    static func edit(color: Color, size: CGFloat = 13) -> some View {
        strokeCanvas(size: size, color: color, strokeWidth16: 1.4) { ctx, s, style, c in
            var p = Path()
            p.move(to: CGPoint(x: 11.3 * s, y: 2.7 * s))
            p.addLine(to: CGPoint(x: 13.4 * s, y: 4.8 * s))
            p.addLine(to: CGPoint(x: 5.8 * s, y: 12.4 * s))
            p.addLine(to: CGPoint(x: 3.0 * s, y: 13.1 * s))
            p.addLine(to: CGPoint(x: 3.7 * s, y: 10.3 * s))
            p.closeSubpath()
            ctx.stroke(p, with: .color(c), style: style)
        }
    }

    static func search(color: Color, size: CGFloat = 13.5) -> some View {
        strokeCanvas(size: size, color: color, strokeWidth16: 1.45) { ctx, s, style, c in
            ctx.stroke(Path(ellipseIn: CGRect(x: 2.9 * s, y: 2.9 * s, width: 8.6 * s, height: 8.6 * s)), with: .color(c), style: style)
            var h = Path()
            h.move(to: CGPoint(x: 10.5 * s, y: 10.5 * s))
            h.addLine(to: CGPoint(x: 13.5 * s, y: 13.5 * s))
            ctx.stroke(h, with: .color(c), style: style)
        }
    }

    static func arrowUp(color: Color, size: CGFloat = 13.5) -> some View {
        strokeCanvas(size: size, color: color, strokeWidth16: 1.5) { ctx, s, style, c in
            var p = Path()
            p.move(to: CGPoint(x: 4.5 * s, y: 9.8 * s))
            p.addLine(to: CGPoint(x: 8 * s, y: 6.2 * s))
            p.addLine(to: CGPoint(x: 11.5 * s, y: 9.8 * s))
            ctx.stroke(p, with: .color(c), style: style)
        }
    }

    static func arrowDown(color: Color, size: CGFloat = 13.5) -> some View {
        strokeCanvas(size: size, color: color, strokeWidth16: 1.5) { ctx, s, style, c in
            var p = Path()
            p.move(to: CGPoint(x: 4.5 * s, y: 6.2 * s))
            p.addLine(to: CGPoint(x: 8 * s, y: 9.8 * s))
            p.addLine(to: CGPoint(x: 11.5 * s, y: 6.2 * s))
            ctx.stroke(p, with: .color(c), style: style)
        }
    }
}
