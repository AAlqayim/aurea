import SwiftUI

/// Aurae's own procedural glass flacon, drawn in a single Canvas pass.
/// Shapes are generic (not modelled on any real brand's bottle); the liquid is tinted by the scent's accords.
struct BottleView: View {
    let perfume: Perfume
    var animated: Bool = true
    var interactive: Bool = false

    var body: some View {
        FlaconView(
            seed: perfume.id.stableSeed,
            liquid: Theme.gradient(for: perfume),
            title: perfume.name,
            subtitle: Catalog.shared.brandName(perfume),
            animated: animated,
            interactive: interactive
        )
    }
}

struct FlaconView: View {
    let seed: UInt64
    let liquid: [Color]
    let title: String
    let subtitle: String
    var animated = true
    var interactive = false

    @State private var tilt: CGSize = .zero
    @State private var appeared = false

    private var shape: FlaconShape { FlaconShape(rawValue: Int(seed % UInt64(FlaconShape.allCases.count))) ?? .column }
    private var cap: CapStyle { CapStyle(rawValue: Int((seed >> 7) % UInt64(CapStyle.allCases.count))) ?? .block }
    private var fill: Double { 0.62 + Double((seed >> 13) % 25) / 100 }

    var body: some View {
        Group {
            if animated {
                TimelineView(.animation(minimumInterval: 1 / 30)) { ctx in
                    canvas(time: ctx.date.timeIntervalSinceReferenceDate)
                }
            } else {
                canvas(time: 0)
            }
        }
        .aspectRatio(0.62, contentMode: .fit)
        .rotation3DEffect(.degrees(Double(tilt.width) / 6), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
        .rotation3DEffect(.degrees(Double(-tilt.height) / 10), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
        .scaleEffect(appeared || !animated ? 1 : 0.85)
        .opacity(appeared || !animated ? 1 : 0)
        .gesture(interactive ? dragGesture : nil)
        .onAppear {
            guard animated else { return }
            withAnimation(.spring(response: 0.7, dampingFraction: 0.7)) { appeared = true }
        }
        .sensoryFeedback(.impact(weight: .light, intensity: 0.5), trigger: tilt == .zero)
    }

    private var dragGesture: some Gesture {
        DragGesture()
            .onChanged { v in
                tilt = CGSize(width: max(-140, min(140, v.translation.width)), height: max(-90, min(90, v.translation.height)))
            }
            .onEnded { _ in
                withAnimation(.spring(response: 0.6, dampingFraction: 0.45)) { tilt = .zero }
            }
    }

    private func canvas(time: TimeInterval) -> some View {
        let tiltX = Double(tilt.width) / 140
        return Canvas { ctx, size in
            FlaconPainter(
                size: size, shape: shape, cap: cap, fill: fill, liquid: liquid,
                time: animated ? time : 0, tilt: tiltX
            ).draw(in: &ctx)
        } symbols: {
            label.tag(0)
        }
    }

    private var label: some View {
        VStack(spacing: 1) {
            Text(subtitle.uppercased())
                .font(.system(size: 7, weight: .semibold))
                .tracking(1.6)
                .lineLimit(1)
            Text(title)
                .font(.system(size: 12, weight: .semibold, design: .serif))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)
        }
        .foregroundStyle(Color.white.opacity(0.92))
        .frame(width: 92)
    }
}

enum FlaconShape: Int, CaseIterable { case column, square, round, faceted, tall }
enum CapStyle: Int, CaseIterable { case block, sphere, cylinder, faceted }

private struct FlaconPainter {
    let size: CGSize
    let shape: FlaconShape
    let cap: CapStyle
    let fill: Double
    let liquid: [Color]
    let time: TimeInterval
    let tilt: Double

    // Layout
    var w: CGFloat { size.width }
    var h: CGFloat { size.height }
    var bodyRect: CGRect {
        let bw: CGFloat
        let bh: CGFloat
        switch shape {
        case .column: bw = w * 0.62; bh = h * 0.56
        case .square: bw = w * 0.78; bh = h * 0.52
        case .round: bw = w * 0.80; bh = h * 0.54
        case .faceted: bw = w * 0.74; bh = h * 0.55
        case .tall: bw = w * 0.52; bh = h * 0.62
        }
        return CGRect(x: (w - bw) / 2, y: h * 0.92 - bh, width: bw, height: bh)
    }

    func bodyPath(_ r: CGRect) -> Path {
        switch shape {
        case .column, .tall:
            return Path(roundedRect: r, cornerSize: CGSize(width: r.width * 0.12, height: r.width * 0.12), style: .continuous)
        case .square:
            return Path(roundedRect: r, cornerSize: CGSize(width: r.width * 0.06, height: r.width * 0.06), style: .continuous)
        case .round:
            var p = Path()
            p.addEllipse(in: r)
            return p
        case .faceted:
            let c = r.width * 0.18
            var p = Path()
            p.move(to: CGPoint(x: r.minX + c, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX - c, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY + c))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - c))
            p.addLine(to: CGPoint(x: r.maxX - c, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX + c, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY - c))
            p.addLine(to: CGPoint(x: r.minX, y: r.minY + c))
            p.closeSubpath()
            return p
        }
    }

    func draw(in ctx: inout GraphicsContext) {
        let r = bodyRect
        let glass = bodyPath(r)
        let base = liquid.first ?? Theme.gold

        // 1. Floor shadow and soft glow
        let shadowRect = CGRect(x: r.minX - r.width * 0.05, y: r.maxY - h * 0.02, width: r.width * 1.1, height: h * 0.06)
        ctx.fill(Path(ellipseIn: shadowRect), with: .radialGradient(
            Gradient(colors: [.black.opacity(0.55), .clear]),
            center: CGPoint(x: shadowRect.midX, y: shadowRect.midY), startRadius: 0, endRadius: shadowRect.width / 2))
        ctx.fill(Path(ellipseIn: r.insetBy(dx: -r.width * 0.25, dy: -r.height * 0.15)), with: .radialGradient(
            Gradient(colors: [base.opacity(0.30), .clear]),
            center: CGPoint(x: r.midX, y: r.midY), startRadius: 0, endRadius: r.width * 0.9))

        // 2. Reflection on the "floor"
        var reflection = ctx
        reflection.translateBy(x: 0, y: r.maxY * 2 + h * 0.01)
        reflection.scaleBy(x: 1, y: -1)
        reflection.opacity = 0.10
        reflection.clip(to: Path(CGRect(x: 0, y: r.maxY, width: w, height: h)))
        reflection.fill(glass, with: .linearGradient(Gradient(colors: liquid), startPoint: CGPoint(x: r.midX, y: r.minY), endPoint: CGPoint(x: r.midX, y: r.maxY)))

        // 3. Glass body (dark tinted back wall)
        ctx.fill(glass, with: .linearGradient(
            Gradient(colors: [Color.white.opacity(0.10), Color.white.opacity(0.04), Color.black.opacity(0.25)]),
            startPoint: CGPoint(x: r.minX, y: r.minY), endPoint: CGPoint(x: r.maxX, y: r.maxY)))

        // 4. Liquid with an animated surface, inset to suggest thick glass walls
        let wall = r.width * 0.07
        let inner = CGRect(x: r.minX + wall, y: r.minY + wall, width: r.width - wall * 2, height: r.height - wall * 2.6)
        let innerPath = bodyPath(inner)
        let level = inner.maxY - inner.height * fill
        var surface = Path()
        let amp = inner.height * 0.012 + CGFloat(abs(tilt)) * inner.height * 0.03
        let slope = CGFloat(tilt) * inner.height * 0.08
        surface.move(to: CGPoint(x: inner.minX - 4, y: inner.maxY + 4))
        surface.addLine(to: CGPoint(x: inner.minX - 4, y: level + slope))
        let steps = 24
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let x = inner.minX - 4 + (inner.width + 8) * t
            let y = level + slope * (1 - 2 * t) + sin(t * .pi * 2 + CGFloat(time * 2.2)) * amp
            surface.addLine(to: CGPoint(x: x, y: y))
        }
        surface.addLine(to: CGPoint(x: inner.maxX + 4, y: inner.maxY + 4))
        surface.closeSubpath()

        var liquidCtx = ctx
        liquidCtx.clip(to: innerPath)
        let liquidColors = liquid.count > 1 ? liquid : [base, base.opacity(0.7)]
        liquidCtx.fill(surface, with: .linearGradient(
            Gradient(colors: liquidColors.map { $0.opacity(0.92) }),
            startPoint: CGPoint(x: inner.midX, y: level), endPoint: CGPoint(x: inner.midX, y: inner.maxY)))
        // Depth: darker edges, lighter core
        liquidCtx.fill(surface, with: .linearGradient(
            Gradient(stops: [.init(color: .black.opacity(0.35), location: 0), .init(color: .clear, location: 0.3),
                             .init(color: .clear, location: 0.7), .init(color: .black.opacity(0.35), location: 1)]),
            startPoint: CGPoint(x: inner.minX, y: 0), endPoint: CGPoint(x: inner.maxX, y: 0)))
        // Meniscus highlight
        var meniscus = Path()
        meniscus.move(to: CGPoint(x: inner.minX, y: level + slope))
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            meniscus.addLine(to: CGPoint(x: inner.minX + inner.width * t,
                                         y: level + slope * (1 - 2 * t) + sin(t * .pi * 2 + CGFloat(time * 2.2)) * amp))
        }
        liquidCtx.stroke(meniscus, with: .color(.white.opacity(0.45)), lineWidth: 1.2)

        // 5. Thick glass base
        let baseRect = CGRect(x: inner.minX, y: inner.maxY + wall * 0.3, width: inner.width, height: r.maxY - inner.maxY - wall * 0.6)
        var baseCtx = ctx
        baseCtx.clip(to: glass)
        baseCtx.fill(Path(roundedRect: baseRect, cornerRadius: 4), with: .linearGradient(
            Gradient(colors: [base.opacity(0.35), .white.opacity(0.12)]),
            startPoint: CGPoint(x: baseRect.midX, y: baseRect.minY), endPoint: CGPoint(x: baseRect.midX, y: baseRect.maxY)))

        // 6. Label (engraved plaque)
        let plaque = CGRect(x: r.midX - min(r.width * 0.62, 100) / 2, y: r.minY + r.height * 0.42, width: min(r.width * 0.62, 100), height: r.height * 0.26)
        let plaquePath = Path(roundedRect: plaque, cornerRadius: 3)
        ctx.fill(plaquePath, with: .color(.black.opacity(0.28)))
        ctx.stroke(plaquePath, with: .color(.white.opacity(0.35)), lineWidth: 0.6)
        if let sym = ctx.resolveSymbol(id: 0) {
            var lc = ctx
            let scale = min(1, plaque.width / 96)
            lc.translateBy(x: plaque.midX, y: plaque.midY)
            lc.scaleBy(x: scale, y: scale)
            lc.draw(sym, at: .zero, anchor: .center)
        }

        // 7. Glass highlights: left streak, right rim, top bevel, moving glint
        var hl = ctx
        hl.clip(to: glass)
        let streakX = r.minX + r.width * (0.16 - CGFloat(tilt) * 0.06)
        hl.fill(Path(roundedRect: CGRect(x: streakX, y: r.minY + r.height * 0.08, width: r.width * 0.07, height: r.height * 0.8), cornerRadius: r.width * 0.035),
                with: .linearGradient(Gradient(colors: [.white.opacity(0.55), .white.opacity(0.05)]),
                                      startPoint: CGPoint(x: 0, y: r.minY), endPoint: CGPoint(x: 0, y: r.maxY)))
        hl.fill(Path(CGRect(x: r.maxX - r.width * 0.07, y: r.minY, width: r.width * 0.03, height: r.height)),
                with: .color(.white.opacity(0.18)))
        let glintPhase = time.truncatingRemainder(dividingBy: 4.5) / 4.5
        if time > 0 && glintPhase < 0.35 {
            let gx = r.minX - r.width * 0.4 + r.width * 1.8 * CGFloat(glintPhase / 0.35)
            var glint = Path()
            glint.move(to: CGPoint(x: gx, y: r.minY))
            glint.addLine(to: CGPoint(x: gx + r.width * 0.18, y: r.minY))
            glint.addLine(to: CGPoint(x: gx - r.width * 0.1, y: r.maxY))
            glint.addLine(to: CGPoint(x: gx - r.width * 0.28, y: r.maxY))
            glint.closeSubpath()
            hl.fill(glint, with: .color(.white.opacity(0.22)))
        }
        ctx.stroke(glass, with: .linearGradient(
            Gradient(colors: [.white.opacity(0.7), .white.opacity(0.15), .white.opacity(0.4)]),
            startPoint: CGPoint(x: r.minX, y: r.minY), endPoint: CGPoint(x: r.maxX, y: r.maxY)), lineWidth: 1.4)

        // 8. Neck collar
        let neckW = r.width * (shape == .tall ? 0.34 : 0.28)
        let neck = CGRect(x: r.midX - neckW / 2, y: r.minY - h * 0.045, width: neckW, height: h * 0.05)
        ctx.fill(Path(roundedRect: neck, cornerRadius: 2), with: .linearGradient(metal, startPoint: CGPoint(x: neck.minX, y: 0), endPoint: CGPoint(x: neck.maxX, y: 0)))

        // 9. Cap
        drawCap(in: &ctx, above: neck)
    }

    var metal: Gradient {
        Gradient(stops: [
            .init(color: Color(red: 0.55, green: 0.40, blue: 0.22), location: 0),
            .init(color: Color(red: 0.98, green: 0.86, blue: 0.62), location: 0.28),
            .init(color: Color(red: 0.75, green: 0.56, blue: 0.32), location: 0.5),
            .init(color: Color(red: 1.0, green: 0.92, blue: 0.75), location: 0.72),
            .init(color: Color(red: 0.50, green: 0.36, blue: 0.20), location: 1),
        ])
    }

    func drawCap(in ctx: inout GraphicsContext, above neck: CGRect) {
        let capH = h * 0.2
        let shift = CGFloat(tilt) * 4
        switch cap {
        case .block:
            let cw = neck.width * 1.9
            let c = CGRect(x: neck.midX - cw / 2 + shift, y: neck.minY - capH, width: cw, height: capH)
            let p = Path(roundedRect: c, cornerRadius: 3)
            ctx.fill(p, with: .linearGradient(metal, startPoint: CGPoint(x: c.minX, y: 0), endPoint: CGPoint(x: c.maxX, y: 0)))
            ctx.fill(Path(CGRect(x: c.minX, y: c.minY, width: c.width, height: c.height * 0.08)), with: .color(.white.opacity(0.35)))
        case .sphere:
            let d = neck.width * 1.9
            let c = CGRect(x: neck.midX - d / 2 + shift, y: neck.minY - d * 0.95, width: d, height: d)
            ctx.fill(Path(ellipseIn: c), with: .radialGradient(
                Gradient(colors: [Color(red: 1, green: 0.95, blue: 0.82), Color(red: 0.80, green: 0.60, blue: 0.34), Color(red: 0.42, green: 0.30, blue: 0.16)]),
                center: CGPoint(x: c.minX + c.width * 0.35, y: c.minY + c.height * 0.3), startRadius: 0, endRadius: d * 0.75))
        case .cylinder:
            let cw = neck.width * 1.35
            let c = CGRect(x: neck.midX - cw / 2 + shift, y: neck.minY - capH * 1.15, width: cw, height: capH * 1.15)
            ctx.fill(Path(roundedRect: c, cornerSize: CGSize(width: cw / 2, height: cw / 5)), with: .linearGradient(metal, startPoint: CGPoint(x: c.minX, y: 0), endPoint: CGPoint(x: c.maxX, y: 0)))
            for i in 1...3 {
                let y = c.minY + c.height * CGFloat(i) / 4
                ctx.fill(Path(CGRect(x: c.minX, y: y, width: c.width, height: 0.8)), with: .color(.black.opacity(0.25)))
            }
        case .faceted:
            let cw = neck.width * 2
            let c = CGRect(x: neck.midX - cw / 2 + shift, y: neck.minY - capH * 0.9, width: cw, height: capH * 0.9)
            var p = Path()
            p.move(to: CGPoint(x: c.midX, y: c.minY))
            p.addLine(to: CGPoint(x: c.maxX, y: c.minY + c.height * 0.4))
            p.addLine(to: CGPoint(x: c.maxX - c.width * 0.12, y: c.maxY))
            p.addLine(to: CGPoint(x: c.minX + c.width * 0.12, y: c.maxY))
            p.addLine(to: CGPoint(x: c.minX, y: c.minY + c.height * 0.4))
            p.closeSubpath()
            ctx.fill(p, with: .linearGradient(
                Gradient(colors: [.white.opacity(0.85), (liquid.first ?? .white).opacity(0.6), .black.opacity(0.4)]),
                startPoint: CGPoint(x: c.minX, y: c.minY), endPoint: CGPoint(x: c.maxX, y: c.maxY)))
            var facet = Path()
            facet.move(to: CGPoint(x: c.midX, y: c.minY))
            facet.addLine(to: CGPoint(x: c.midX, y: c.maxY))
            ctx.stroke(facet, with: .color(.white.opacity(0.45)), lineWidth: 0.8)
            ctx.stroke(p, with: .color(.white.opacity(0.6)), lineWidth: 0.8)
        }
    }
}
