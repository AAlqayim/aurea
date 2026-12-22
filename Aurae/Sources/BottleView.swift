import SwiftUI
import CoreMotion

/// Aurae's own procedural glass flacon, drawn in a single Canvas pass.
/// Shapes are generic (not modelled on any real brand's bottle); the liquid is tinted by the scent's accords.
struct BottleView: View {
    let perfume: Perfume
    var animated: Bool = true
    var interactive: Bool = false

    var body: some View {
        let house = Catalog.shared.brandName(perfume)
        let pal = PaletteStore.get(perfume.name, house)
        FlaconView(
            liquid: pal.map(\.liquid) ?? Theme.gradient(for: perfume),
            title: perfume.name,
            subtitle: house,
            animated: animated,
            interactive: interactive,
            cap: pal?.cap
        )
    }
}

/// Device tilt, so the liquid stays level when you tilt the phone (only used on full perfume pages).
@MainActor
final class TiltMotion: ObservableObject {
    static let shared = TiltMotion()
    @Published private(set) var roll: Double = 0
    private let manager = CMMotionManager()
    private var users = 0

    func start() {
        users += 1
        guard users == 1, manager.isDeviceMotionAvailable else { return }
        manager.deviceMotionUpdateInterval = 1 / 30
        manager.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let self, let m else { return }
            let target = max(-0.6, min(0.6, m.attitude.roll))
            self.roll += (target - self.roll) * 0.18
        }
    }

    func stop() {
        users = max(0, users - 1)
        if users == 0 {
            manager.stopDeviceMotionUpdates()
            roll = 0
        }
    }
}

struct FlaconView: View {
    let liquid: [Color]
    let title: String
    let subtitle: String
    var animated = true
    var interactive = false
    var cap: CapTone? = nil
    /// Off where the drawing itself is wanted, such as share cards.
    var allowPhoto = true
    @AppStorage(BottlePhotos.preference) private var photos = true

    /// Same perfume, same bottle, on every screen.
    private var seed: UInt64 { BottleKey.seed(title, subtitle) }

    @State private var drag: CGSize = .zero
    @State private var appeared = false
    @ObservedObject private var motion = TiltMotion.shared

    private var shape: FlaconShape { FlaconShape(rawValue: Int(seed % UInt64(FlaconShape.allCases.count))) ?? .column }
    private var capStyle: CapStyle { CapStyle(rawValue: Int((seed >> 7) % UInt64(CapStyle.allCases.count))) ?? .block }
    private var fill: Double { 0.58 + Double((seed >> 13) % 28) / 100 }

    var body: some View {
        if allowPhoto, photos, let img = BottlePhotos.shared.image(title, subtitle) {
            PhotoTile(image: img).accessibilityLabel("\(title) by \(subtitle)")
        } else {
            drawing
        }
    }

    private var drawing: some View {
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
        .rotation3DEffect(.degrees(Double(drag.width) / 5), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
        .rotation3DEffect(.degrees(Double(-drag.height) / 9), axis: (x: 1, y: 0, z: 0), perspective: 0.45)
        .scaleEffect(appeared || !animated ? 1 : 0.86)
        .opacity(appeared || !animated ? 1 : 0)
        .gesture(interactive ? dragGesture : nil)
        .onAppear {
            if interactive { motion.start() }
            guard animated else { return }
            withAnimation(.spring(response: 0.8, dampingFraction: 0.7)) { appeared = true }
        }
        .onDisappear { if interactive { motion.stop() } }
        .accessibilityLabel("\(title) by \(subtitle)")
    }

    private var dragGesture: some Gesture {
        DragGesture()
            .onChanged { v in
                drag = CGSize(width: max(-150, min(150, v.translation.width)), height: max(-90, min(90, v.translation.height)))
            }
            .onEnded { _ in
                withAnimation(.spring(response: 0.7, dampingFraction: 0.42)) { drag = .zero }
            }
    }

    private func canvas(time: TimeInterval) -> some View {
        let tilt = Double(drag.width) / 150 + (interactive ? motion.roll * 1.2 : 0)
        return Canvas { ctx, size in
            FlaconPainter(size: size, shape: shape, cap: capStyle, fill: fill, liquid: liquid,
                          time: animated ? time : 0, tilt: max(-1, min(1, tilt)), seed: seed, tone: cap ?? .gold).draw(in: &ctx)
        } symbols: {
            label.tag(0)
        }
    }

    private var label: some View {
        VStack(spacing: 2) {
            Text(subtitle.uppercased())
                .font(.system(size: 6.5, weight: .semibold))
                .tracking(1.8)
                .lineLimit(1)
                .opacity(0.8)
            Text(title)
                .font(.system(size: 12, weight: .semibold, design: .serif))
                .lineLimit(3)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.55)
        }
        .foregroundStyle(Color(red: 0.24, green: 0.17, blue: 0.08))
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 86)
    }
}

enum FlaconShape: Int, CaseIterable { case column, square, round, faceted, tall, shoulder }
enum CapStyle: Int, CaseIterable { case block, sphere, cylinder, faceted, stone }

private struct FlaconPainter {
    let size: CGSize
    let shape: FlaconShape
    let cap: CapStyle
    let fill: Double
    let liquid: [Color]
    let time: TimeInterval
    let tilt: Double
    let seed: UInt64
    var tone: CapTone = .gold

    var w: CGFloat { size.width }
    var h: CGFloat { size.height }
    var base: Color { liquid.first ?? Theme.gold }

    var bodyRect: CGRect {
        let dims: (CGFloat, CGFloat) = switch shape {
        case .column: (0.60, 0.56)
        case .square: (0.76, 0.50)
        case .round: (0.78, 0.53)
        case .faceted: (0.72, 0.54)
        case .tall: (0.50, 0.62)
        case .shoulder: (0.66, 0.56)
        }
        let bw = w * dims.0, bh = h * dims.1
        return CGRect(x: (w - bw) / 2, y: h * 0.90 - bh, width: bw, height: bh)
    }

    /// Thickness of the visible side face (gives the flat bottles depth).
    var depth: CGFloat { shape == .round ? 0 : bodyRect.width * 0.09 }

    func bodyPath(_ r: CGRect) -> Path {
        switch shape {
        case .column, .tall:
            return Path(roundedRect: r, cornerSize: CGSize(width: r.width * 0.10, height: r.width * 0.10), style: .continuous)
        case .square:
            return Path(roundedRect: r, cornerSize: CGSize(width: r.width * 0.05, height: r.width * 0.05), style: .continuous)
        case .round:
            return Path(ellipseIn: r)
        case .faceted:
            let c = r.width * 0.17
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
        case .shoulder:
            let s = r.height * 0.18
            var p = Path()
            p.move(to: CGPoint(x: r.midX - r.width * 0.22, y: r.minY))
            p.addLine(to: CGPoint(x: r.midX + r.width * 0.22, y: r.minY))
            p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + s), control: CGPoint(x: r.maxX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - r.width * 0.08))
            p.addQuadCurve(to: CGPoint(x: r.maxX - r.width * 0.08, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX + r.width * 0.08, y: r.maxY))
            p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - r.width * 0.08), control: CGPoint(x: r.minX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.minY + s))
            p.addQuadCurve(to: CGPoint(x: r.midX - r.width * 0.22, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
            p.closeSubpath()
            return p
        }
    }

    // MARK: Draw

    func draw(in ctx: inout GraphicsContext) {
        let r = bodyRect
        let glass = bodyPath(r)

        drawFloor(&ctx, r)
        drawReflection(&ctx, glass, r)
        drawSideFace(&ctx, r)

        // Back wall of the glass
        ctx.fill(glass, with: .linearGradient(
            Gradient(colors: [Color.white.opacity(0.09), base.opacity(0.06), Color.black.opacity(0.30)]),
            startPoint: CGPoint(x: r.minX, y: r.minY), endPoint: CGPoint(x: r.maxX, y: r.maxY)))

        let wall = r.width * 0.075
        let inner = CGRect(x: r.minX + wall, y: r.minY + wall * 0.9, width: r.width - wall * 2, height: r.height - wall * 2.8)
        let innerPath = bodyPath(inner)

        drawLiquid(&ctx, inner, innerPath)
        drawDipTube(&ctx, r, inner)
        drawThickBase(&ctx, glass, r, inner)
        drawLabel(&ctx, r)
        drawGlassHighlights(&ctx, glass, r)
        drawBevel(&ctx, r)

        let neck = drawNeck(&ctx, r)
        drawCap(&ctx, above: neck)
    }

    private func drawFloor(_ ctx: inout GraphicsContext, _ r: CGRect) {
        // Contact shadow
        let shadow = CGRect(x: r.minX - r.width * 0.08, y: r.maxY - h * 0.018, width: r.width * 1.16, height: h * 0.05)
        ctx.fill(Path(ellipseIn: shadow), with: .radialGradient(
            Gradient(colors: [.black.opacity(0.6), .black.opacity(0.25), .clear]),
            center: CGPoint(x: shadow.midX, y: shadow.midY), startRadius: 0, endRadius: shadow.width / 2))
        // Caustic: coloured light that passed through the liquid, landing behind the bottle
        let pulse = time > 0 ? 0.85 + 0.15 * sin(time * 1.3) : 1
        let caustic = CGRect(x: r.midX - r.width * 0.42, y: r.maxY - h * 0.012, width: r.width * 0.84, height: h * 0.04)
        var light = ctx
        light.blendMode = .plusLighter
        light.fill(Path(ellipseIn: caustic), with: .radialGradient(
            Gradient(colors: [base.opacity(0.35 * pulse), base.opacity(0.08), .clear]),
            center: CGPoint(x: caustic.midX, y: caustic.midY), startRadius: 0, endRadius: caustic.width / 2))
        // Soft halo: light only, so dark bottles don't get a dark block behind them
        light.fill(Path(ellipseIn: r.insetBy(dx: -r.width * 0.35, dy: -r.height * 0.25)), with: .radialGradient(
            Gradient(colors: [base.opacity(0.14), .clear]),
            center: CGPoint(x: r.midX, y: r.midY), startRadius: 0, endRadius: r.width * 0.95))
    }

    private func drawReflection(_ ctx: inout GraphicsContext, _ glass: Path, _ r: CGRect) {
        var refl = ctx
        refl.clip(to: Path(CGRect(x: 0, y: r.maxY, width: w, height: h - r.maxY)))
        refl.translateBy(x: 0, y: r.maxY * 2)
        refl.scaleBy(x: 1, y: -1)
        refl.opacity = 0.08
        refl.fill(glass, with: .linearGradient(Gradient(colors: [.clear, .clear, base]),
                                               startPoint: CGPoint(x: r.midX, y: r.minY), endPoint: CGPoint(x: r.midX, y: r.maxY)))
    }

    private func drawSideFace(_ ctx: inout GraphicsContext, _ r: CGRect) {
        guard depth > 0 else { return }
        // Side face shows on the side the bottle is turned away from.
        let d = depth * 0.55 * (tilt > 0 ? -1 : 1)
        var side = bodyPath(r.offsetBy(dx: d, dy: -abs(d) * 0.3))
        side = side.subtracting(bodyPath(r))
        ctx.fill(side, with: .linearGradient(
            Gradient(colors: [base.opacity(0.45), Color.black.opacity(0.45)]),
            startPoint: CGPoint(x: r.midX, y: r.minY), endPoint: CGPoint(x: r.midX, y: r.maxY)))
        ctx.stroke(side, with: .color(.white.opacity(0.18)), lineWidth: 0.6)
    }

    private func surfaceY(_ t: CGFloat, level: CGFloat, slope: CGFloat, amp: CGFloat) -> CGFloat {
        level + slope * (1 - 2 * t)
            + sin(t * .pi * 2 + CGFloat(time * 2.0)) * amp
            + sin(t * .pi * 5 - CGFloat(time * 3.1)) * amp * 0.35
    }

    private func drawLiquid(_ ctx: inout GraphicsContext, _ inner: CGRect, _ innerPath: Path) {
        let level = inner.maxY - inner.height * fill
        let amp = inner.height * 0.010 + CGFloat(abs(tilt)) * inner.height * 0.02
        let slope = -CGFloat(tilt) * inner.height * 0.16
        let steps = 28

        var surface = Path()
        surface.move(to: CGPoint(x: inner.minX - 6, y: inner.maxY + 6))
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            surface.addLine(to: CGPoint(x: inner.minX - 6 + (inner.width + 12) * t, y: surfaceY(t, level: level, slope: slope, amp: amp)))
        }
        surface.addLine(to: CGPoint(x: inner.maxX + 6, y: inner.maxY + 6))
        surface.closeSubpath()

        var lc = ctx
        lc.clip(to: innerPath)
        let colors = liquid.count > 1 ? liquid : [base, base.opacity(0.7)]
        lc.fill(surface, with: .linearGradient(Gradient(colors: colors.map { $0.opacity(0.9) }),
                                               startPoint: CGPoint(x: inner.midX, y: level), endPoint: CGPoint(x: inner.midX, y: inner.maxY)))
        // Volume: darker sides, a glowing core
        lc.fill(surface, with: .linearGradient(
            Gradient(stops: [.init(color: .black.opacity(0.42), location: 0), .init(color: .clear, location: 0.28),
                             .init(color: .white.opacity(0.10), location: 0.5),
                             .init(color: .clear, location: 0.72), .init(color: .black.opacity(0.42), location: 1)]),
            startPoint: CGPoint(x: inner.minX, y: 0), endPoint: CGPoint(x: inner.maxX, y: 0)))
        lc.fill(surface, with: .linearGradient(Gradient(colors: [.clear, .black.opacity(0.28)]),
                                               startPoint: CGPoint(x: 0, y: level), endPoint: CGPoint(x: 0, y: inner.maxY)))

        // Bubbles drifting up (only when animated)
        if time > 0 {
            for i in 0..<7 {
                let s = Double((seed >> UInt64(i * 5)) % 97) / 97
                let speed = 0.08 + s * 0.08
                let p = (time * speed + s).truncatingRemainder(dividingBy: 1)
                let x = inner.minX + inner.width * CGFloat(0.15 + 0.7 * ((s * 7.3).truncatingRemainder(dividingBy: 1)))
                    + CGFloat(sin(time * 2 + Double(i))) * 2
                let y = inner.maxY - (inner.maxY - level) * CGFloat(p)
                let rad = CGFloat(0.8 + s * 1.8)
                lc.fill(Path(ellipseIn: CGRect(x: x - rad, y: y - rad, width: rad * 2, height: rad * 2)),
                        with: .color(.white.opacity(0.35 * (1 - p))))
            }
        }

        // Meniscus line and the soft sheen just under it
        var men = Path()
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let pt = CGPoint(x: inner.minX + inner.width * t, y: surfaceY(t, level: level, slope: slope, amp: amp))
            if i == 0 { men.move(to: pt) } else { men.addLine(to: pt) }
        }
        lc.stroke(men, with: .color(.white.opacity(0.55)), lineWidth: 1.1)
        lc.stroke(men.offsetBy(dx: 0, dy: 3), with: .color(.white.opacity(0.10)), lineWidth: 4)
    }

    private func drawDipTube(_ ctx: inout GraphicsContext, _ r: CGRect, _ inner: CGRect) {
        let x = r.midX + r.width * 0.05
        var tube = Path()
        tube.move(to: CGPoint(x: x, y: r.minY - 2))
        tube.addLine(to: CGPoint(x: x + r.width * 0.02, y: inner.maxY - 2))
        ctx.stroke(tube, with: .color(.white.opacity(0.22)), lineWidth: 1.6)
        ctx.stroke(tube.offsetBy(dx: 0.8, dy: 0), with: .color(.black.opacity(0.15)), lineWidth: 0.6)
    }

    private func drawThickBase(_ ctx: inout GraphicsContext, _ glass: Path, _ r: CGRect, _ inner: CGRect) {
        let rect = CGRect(x: r.minX, y: inner.maxY, width: r.width, height: r.maxY - inner.maxY)
        var bc = ctx
        bc.clip(to: glass)
        bc.fill(Path(rect), with: .linearGradient(
            Gradient(colors: [base.opacity(0.55), base.opacity(0.18), .white.opacity(0.16)]),
            startPoint: CGPoint(x: rect.midX, y: rect.minY), endPoint: CGPoint(x: rect.midX, y: rect.maxY)))
        // Refraction line where liquid meets the solid base
        bc.fill(Path(CGRect(x: inner.minX, y: inner.maxY, width: inner.width, height: 1)), with: .color(.white.opacity(0.45)))
    }

    private func drawLabel(_ ctx: inout GraphicsContext, _ r: CGRect) {
        // The plate is sized to its text, then the whole label is scaled down only if it won't fit the glass.
        let sym = ctx.resolveSymbol(id: 0)
        let text = sym?.size ?? CGSize(width: 86, height: 30)
        let padX: CGFloat = 9, padY: CGFloat = 6
        let natural = CGSize(width: text.width + padX * 2, height: text.height + padY * 2)
        let maxW = r.width * 0.70, maxH = r.height * 0.42
        let scale = min(1, maxW / natural.width, maxH / natural.height)
        let pw = natural.width * scale, ph = natural.height * scale
        let plate = CGRect(x: r.midX - pw / 2, y: r.minY + r.height * 0.52 - ph / 2, width: pw, height: ph)
        let path = Path(roundedRect: plate, cornerRadius: 2.5)
        ctx.drawLayer { l in
            l.addFilter(.shadow(color: .black.opacity(0.45), radius: 3, x: 0, y: 2))
            l.fill(path, with: .linearGradient(
                Gradient(stops: [
                    .init(color: Color(red: 0.78, green: 0.62, blue: 0.38), location: 0),
                    .init(color: Color(red: 0.99, green: 0.90, blue: 0.70), location: 0.35),
                    .init(color: Color(red: 0.86, green: 0.70, blue: 0.45), location: 0.6),
                    .init(color: Color(red: 0.97, green: 0.86, blue: 0.64), location: 1),
                ]),
                startPoint: CGPoint(x: plate.minX, y: plate.minY), endPoint: CGPoint(x: plate.maxX, y: plate.maxY)))
        }
        ctx.stroke(path, with: .color(.black.opacity(0.25)), lineWidth: 0.5)
        ctx.stroke(Path(roundedRect: plate.insetBy(dx: 2.5, dy: 2.5), cornerRadius: 1.5), with: .color(Color(red: 0.45, green: 0.32, blue: 0.15).opacity(0.5)), lineWidth: 0.5)
        if let sym {
            var lc = ctx
            lc.translateBy(x: plate.midX, y: plate.midY)
            lc.scaleBy(x: scale, y: scale)
            lc.draw(sym, at: .zero, anchor: .center)
        }
    }

    private func drawGlassHighlights(_ ctx: inout GraphicsContext, _ glass: Path, _ r: CGRect) {
        var hl = ctx
        hl.clip(to: glass)
        let shift = -CGFloat(tilt) * r.width * 0.12
        // Window reflections (two soft panes)
        let pane1 = CGRect(x: r.minX + r.width * 0.10 + shift, y: r.minY + r.height * 0.06, width: r.width * 0.10, height: r.height * 0.82)
        hl.fill(Path(roundedRect: pane1, cornerRadius: pane1.width / 2), with: .linearGradient(
            Gradient(colors: [.white.opacity(0.50), .white.opacity(0.12), .white.opacity(0.02)]),
            startPoint: CGPoint(x: 0, y: pane1.minY), endPoint: CGPoint(x: 0, y: pane1.maxY)))
        let pane2 = CGRect(x: pane1.maxX + r.width * 0.035, y: pane1.minY + r.height * 0.05, width: r.width * 0.025, height: r.height * 0.6)
        hl.fill(Path(roundedRect: pane2, cornerRadius: pane2.width / 2), with: .color(.white.opacity(0.18)))
        // Right-side rim light
        hl.fill(Path(CGRect(x: r.maxX - r.width * 0.06 + shift * 0.3, y: r.minY, width: r.width * 0.025, height: r.height)),
                with: .linearGradient(Gradient(colors: [.white.opacity(0.05), .white.opacity(0.32), .white.opacity(0.05)]),
                                      startPoint: CGPoint(x: 0, y: r.minY), endPoint: CGPoint(x: 0, y: r.maxY)))
        // Occasional sweeping glint
        let phase = time.truncatingRemainder(dividingBy: 5.5) / 5.5
        if time > 0 && phase < 0.3 {
            let gx = r.minX - r.width * 0.5 + r.width * 2 * CGFloat(phase / 0.3)
            var g = Path()
            g.move(to: CGPoint(x: gx, y: r.minY))
            g.addLine(to: CGPoint(x: gx + r.width * 0.16, y: r.minY))
            g.addLine(to: CGPoint(x: gx - r.width * 0.12, y: r.maxY))
            g.addLine(to: CGPoint(x: gx - r.width * 0.28, y: r.maxY))
            g.closeSubpath()
            hl.fill(g, with: .linearGradient(Gradient(colors: [.clear, .white.opacity(0.28), .clear]),
                                             startPoint: CGPoint(x: gx - r.width * 0.2, y: 0), endPoint: CGPoint(x: gx + r.width * 0.16, y: 0)))
        }
    }

    private func drawBevel(_ ctx: inout GraphicsContext, _ r: CGRect) {
        let outer = bodyPath(r)
        ctx.stroke(outer, with: .linearGradient(
            Gradient(colors: [.white.opacity(0.85), .white.opacity(0.2), .white.opacity(0.55)]),
            startPoint: CGPoint(x: r.minX, y: r.minY), endPoint: CGPoint(x: r.maxX, y: r.maxY)), lineWidth: 1.5)
        let innerEdge = bodyPath(r.insetBy(dx: r.width * 0.035, dy: r.width * 0.035))
        ctx.stroke(innerEdge, with: .color(.white.opacity(0.14)), lineWidth: 0.8)
    }

    var metal: Gradient {
        func stops(_ dark: Color, _ light: Color, _ mid: Color) -> Gradient {
            Gradient(stops: [.init(color: dark, location: 0), .init(color: light, location: 0.22), .init(color: mid, location: 0.45),
                             .init(color: light.opacity(0.95), location: 0.62), .init(color: mid, location: 0.85), .init(color: dark, location: 1)])
        }
        switch tone {
        case .gold:
            return stops(Color(red: 0.45, green: 0.32, blue: 0.17), Color(red: 0.99, green: 0.90, blue: 0.70), Color(red: 0.76, green: 0.57, blue: 0.32))
        case .silver:
            return stops(Color(white: 0.42), Color(white: 0.97), Color(white: 0.70))
        case .black:
            return stops(Color(white: 0.04), Color(white: 0.38), Color(white: 0.12))
        case .tinted(let r, let g, let b):
            let c = Color(red: r, green: g, blue: b)
            return stops(c.opacity(0.55), Color(red: min(1, r + 0.35), green: min(1, g + 0.35), blue: min(1, b + 0.35)), c)
        }
    }

    private func drawNeck(_ ctx: inout GraphicsContext, _ r: CGRect) -> CGRect {
        let nw = r.width * (shape == .tall ? 0.34 : 0.26)
        let neck = CGRect(x: r.midX - nw / 2, y: r.minY - h * 0.05, width: nw, height: h * 0.055)
        ctx.fill(Path(roundedRect: neck, cornerRadius: 2), with: .linearGradient(metal, startPoint: CGPoint(x: neck.minX, y: 0), endPoint: CGPoint(x: neck.maxX, y: 0)))
        // Crimp rings
        for i in 1...2 {
            let y = neck.minY + neck.height * CGFloat(i) / 3
            ctx.fill(Path(CGRect(x: neck.minX, y: y, width: neck.width, height: 0.8)), with: .color(.black.opacity(0.3)))
        }
        return neck
    }

    private func drawCap(_ ctx: inout GraphicsContext, above neck: CGRect) {
        let capH = h * 0.2
        let shift: CGFloat = 0
        func topEllipse(_ c: CGRect, _ ratio: CGFloat = 0.22) {
            let e = CGRect(x: c.minX, y: c.minY - c.width * ratio / 2, width: c.width, height: c.width * ratio)
            ctx.fill(Path(ellipseIn: e), with: .linearGradient(
                metal,
                startPoint: CGPoint(x: e.minX, y: e.minY), endPoint: CGPoint(x: e.maxX, y: e.maxY)))
        }
        switch cap {
        case .block:
            let cw = neck.width * 1.85
            let c = CGRect(x: neck.midX - cw / 2 + shift, y: neck.minY - capH, width: cw, height: capH)
            ctx.fill(Path(roundedRect: c, cornerRadius: 3), with: .linearGradient(metal, startPoint: CGPoint(x: c.minX, y: 0), endPoint: CGPoint(x: c.maxX, y: 0)))
            ctx.fill(Path(CGRect(x: c.minX, y: c.minY, width: c.width, height: 2)), with: .color(.white.opacity(0.5)))
            ctx.fill(Path(CGRect(x: c.minX, y: c.maxY - 2, width: c.width, height: 2)), with: .color(.black.opacity(0.3)))
        case .sphere:
            let d = neck.width * 1.9
            let c = CGRect(x: neck.midX - d / 2 + shift, y: neck.minY - d * 0.95, width: d, height: d)
            ctx.fill(Path(ellipseIn: c), with: .radialGradient(
                Gradient(colors: [metal.stops[1].color, metal.stops[2].color, metal.stops[0].color]),
                center: CGPoint(x: c.minX + c.width * (0.35 - CGFloat(tilt) * 0.1), y: c.minY + c.height * 0.3), startRadius: 0, endRadius: d * 0.8))
            ctx.fill(Path(ellipseIn: CGRect(x: c.minX + d * 0.22, y: c.minY + d * 0.14, width: d * 0.2, height: d * 0.12)), with: .color(.white.opacity(0.55)))
        case .cylinder:
            let cw = neck.width * 1.4
            let c = CGRect(x: neck.midX - cw / 2 + shift, y: neck.minY - capH * 1.1, width: cw, height: capH * 1.1)
            ctx.fill(Path(c), with: .linearGradient(metal, startPoint: CGPoint(x: c.minX, y: 0), endPoint: CGPoint(x: c.maxX, y: 0)))
            for i in 1...5 {
                let y = c.minY + c.height * CGFloat(i) / 6
                ctx.fill(Path(CGRect(x: c.minX, y: y, width: c.width, height: 0.7)), with: .color(.black.opacity(0.22)))
            }
            topEllipse(c)
        case .faceted:
            let cw = neck.width * 2.1
            let c = CGRect(x: neck.midX - cw / 2 + shift, y: neck.minY - capH * 0.95, width: cw, height: capH * 0.95)
            let top = CGPoint(x: c.midX, y: c.minY)
            let l = CGPoint(x: c.minX, y: c.minY + c.height * 0.42), rr = CGPoint(x: c.maxX, y: c.minY + c.height * 0.42)
            let bl = CGPoint(x: c.minX + c.width * 0.14, y: c.maxY), br = CGPoint(x: c.maxX - c.width * 0.14, y: c.maxY)
            let mid = CGPoint(x: c.midX + CGFloat(tilt) * c.width * 0.15, y: c.minY + c.height * 0.5)
            let facets: [([CGPoint], Double)] = [([top, l, mid], 0.85), ([top, mid, rr], 0.45), ([l, bl, mid], 0.55), ([mid, bl, br], 0.3), ([mid, br, rr], 0.2)]
            for (pts, light) in facets {
                var p = Path()
                p.addLines(pts)
                p.closeSubpath()
                ctx.fill(p, with: .color(Color(white: light).opacity(0.55)))
                ctx.fill(p, with: .color(base.opacity(0.35)))
                ctx.stroke(p, with: .color(.white.opacity(0.55)), lineWidth: 0.6)
            }
        case .stone:
            let cw = neck.width * 2.0
            let c = CGRect(x: neck.midX - cw / 2 + shift, y: neck.minY - capH * 0.75, width: cw, height: capH * 0.75)
            let p = Path(roundedRect: c, cornerSize: CGSize(width: cw * 0.45, height: c.height * 0.5), style: .continuous)
            ctx.fill(p, with: .linearGradient(
                Gradient(colors: [Color(white: 0.18), Color(white: 0.06)]),
                startPoint: CGPoint(x: c.minX, y: c.minY), endPoint: CGPoint(x: c.maxX, y: c.maxY)))
            ctx.fill(Path(roundedRect: CGRect(x: c.minX + cw * 0.15, y: c.minY + c.height * 0.12, width: cw * 0.35, height: c.height * 0.18), cornerRadius: 3),
                     with: .color(.white.opacity(0.22)))
            ctx.stroke(p, with: .color(Theme.gold.opacity(0.6)), lineWidth: 0.8)
        }
    }
}
