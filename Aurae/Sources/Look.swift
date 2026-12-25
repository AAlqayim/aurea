import SwiftUI
import CoreText

// MARK: - Typeface

enum Typeface {
    static let display = "Marcellus-Regular"
    static func register() {
        guard let u = Bundle.main.url(forResource: "Marcellus", withExtension: "ttf") else { return }
        CTFontManagerRegisterFontsForURL(u as CFURL, .process, nil)
    }
}

// MARK: - Logo

/// Three drops for top, heart and base. The outer two make an A, the heart is its crossbar.
enum Mark {
    static let colors = [Color(red: 0.96, green: 0.58, blue: 0.26), Color(red: 0.90, green: 0.87, blue: 0.45), Color(red: 0.94, green: 0.42, blue: 0.55)]

    /// `open` 0 = closed (all drops hang straight down), 1 = the finished mark.
    static func petal(_ i: Int, center c: CGPoint, size s: CGFloat, open: CGFloat = 1) -> Path {
        let heart = i == 2
        let r = s * (heart ? 0.135 : 0.2), h = s * (heart ? 0.54 : 1.03)
        let angle: CGFloat = heart ? 0 : (i == 0 ? 0.36 : -0.36) * open
        var p = Path()
        p.move(to: .zero)
        p.addCurve(to: CGPoint(x: r, y: h - r), control1: CGPoint(x: r * 0.18, y: h * 0.32), control2: CGPoint(x: r, y: h * 0.42))
        p.addArc(center: CGPoint(x: 0, y: h - r), radius: r, startAngle: .zero, endAngle: .degrees(180), clockwise: false)
        p.addCurve(to: .zero, control1: CGPoint(x: -r, y: h * 0.42), control2: CGPoint(x: -r * 0.18, y: h * 0.32))
        p.closeSubpath()
        return p.applying(CGAffineTransform(rotationAngle: angle))
            .applying(CGAffineTransform(translationX: c.x, y: c.y - s * (heart ? 0.10 : 0.5)))
    }
}

struct AuraMark: View {
    var tint: Color?
    var body: some View {
        Canvas { ctx, size in
            ctx.blendMode = tint == nil ? .screen : .normal
            for i in 0..<3 {
                ctx.fill(Mark.petal(i, center: CGPoint(x: size.width / 2, y: size.height / 2), size: min(size.width, size.height) * 0.96),
                         with: .color(tint?.opacity(i == 2 ? 1 : 0.62) ?? Mark.colors[i]))
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Aura light

enum Look {
    static let motion = "aurae.look.motion"
}

/// Soft pools of a perfume's own colours. Plain radial gradients, so it stays cheap to draw.
struct AuraFill: View {
    var colors: [Color]
    var strength = 1.0
    private func c(_ i: Int) -> Color { colors.isEmpty ? Theme.copper : colors[i % colors.count] }
    var body: some View {
        GeometryReader { g in
            let d = max(g.size.width, g.size.height)
            ZStack {
                Theme.ink
                Rectangle().fill(c(0).opacity(0.30 * strength))
                pool(c(0), 0.95 * strength, UnitPoint(x: 0.85, y: 0.12), d * 0.75)
                pool(c(1), 0.80 * strength, UnitPoint(x: 0.10, y: 0.35), d * 0.60)
                pool(c(2), 0.70 * strength, UnitPoint(x: 0.75, y: 0.95), d * 0.62)
            }
        }
    }
    private func pool(_ c: Color, _ o: Double, _ at: UnitPoint, _ r: CGFloat) -> some View {
        RadialGradient(colors: [c.opacity(o), c.opacity(o * 0.35), .clear], center: at, startRadius: 0, endRadius: r)
    }
}

/// Page background: the light falls from the top and is gone by mid-screen, so text below sits on plain ink.
struct AmbientBackground: View {
    var colors: [Color] = [Theme.copper, Theme.gold]
    var live = false
    @AppStorage(Look.motion) private var motion = true
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var drift = false

    private func c(_ i: Int) -> Color { colors.isEmpty ? Theme.copper : colors[i % colors.count] }
    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            ZStack {
                Theme.ink
                blob(c(0), live ? 0.62 : 0.26, w * 1.5).position(x: w * (drift ? 0.70 : 0.88), y: w * (drift ? 0.30 : 0.10))
                blob(c(1), live ? 0.50 : 0.20, w * 1.4).position(x: w * (drift ? 0.28 : 0.06), y: w * (drift ? 0.16 : 0.42))
                if live { blob(c(2), 0.42, w * 1.1).position(x: w * (drift ? 0.40 : 0.66), y: w * (drift ? 0.86 : 0.70)) }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear {
            guard live, motion, !reduce else { return }
            withAnimation(.easeInOut(duration: 9).repeatForever(autoreverses: true)) { drift = true }
        }
    }
    private func blob(_ c: Color, _ o: Double, _ d: CGFloat) -> some View {
        RadialGradient(colors: [c.opacity(o), c.opacity(o * 0.42), c.opacity(o * 0.1), .clear], center: .center, startRadius: 0, endRadius: d / 2)
            .frame(width: d, height: d)
    }
}

// MARK: - Zoom transition

/// The card you press grows into its page, and the page shrinks back into the same card (iOS 18 and later).
@MainActor
enum ZoomLink {
    private static var last: (route: Route, id: UUID, at: Date)?
    static func pressed(_ r: Route, _ id: UUID) { last = (r, id, .now) }
    static func source(for r: Route) -> UUID? {
        guard let l = last, l.route == r, Date.now.timeIntervalSince(l.at) < 1.5 else { return nil }
        return l.id
    }
}

private struct ZoomSpaceKey: EnvironmentKey { static let defaultValue: Namespace.ID? = nil }
extension EnvironmentValues {
    var zoomSpace: Namespace.ID? { get { self[ZoomSpaceKey.self] } set { self[ZoomSpaceKey.self] = newValue } }
}

/// Marks the picture part of a card as what grows. Only the picture: the rounded clip would cut into any text below it.
struct ZoomMark: ViewModifier {
    struct ID { let id: UUID; let radius: CGFloat }
    @Environment(\.zoomMark) private var mark
    @Environment(\.zoomSpace) private var space
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *), let space, let mark {
            content.matchedTransitionSource(id: mark.id, in: space) { $0.clipShape(.rect(cornerRadius: mark.radius)) }
        } else { content }
    }
}
private struct ZoomMarkKey: EnvironmentKey { static let defaultValue: ZoomMark.ID? = nil }
extension EnvironmentValues {
    var zoomMark: ZoomMark.ID? { get { self[ZoomMarkKey.self] } set { self[ZoomMarkKey.self] = newValue } }
}

struct ZoomStyle: ButtonStyle {
    let route: Route
    var radius: CGFloat = 24
    func makeBody(configuration: Configuration) -> some View {
        Source(route: route, radius: radius, pressed: configuration.isPressed, label: configuration.label)
    }
    private struct Source<L: View>: View {
        let route: Route
        let radius: CGFloat
        let pressed: Bool
        let label: L
        @State private var id = UUID()
        var body: some View {
            label
            .environment(\.zoomMark, ZoomMark.ID(id: id, radius: radius))
            .scaleEffect(pressed ? 0.97 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.7), value: pressed)
            .onChange(of: pressed) { _, now in if now { ZoomLink.pressed(route, id) } }
            .simultaneousGesture(TapGesture().onEnded { ZoomLink.pressed(route, id) })
        }
    }
}

struct ZoomDestination: ViewModifier {
    @State private var source: UUID?
    @Environment(\.zoomSpace) private var space
    init(_ route: Route) { _source = State(initialValue: ZoomLink.source(for: route)) }
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *), let source, let space {
            content.navigationTransition(.zoom(sourceID: source, in: space))
        } else { content }
    }
}

// MARK: - Cards

/// Bottle on its own light, name underneath. Used for every perfume card in the app.
struct ScentCard<Bottle: View>: View {
    let name: String
    let house: String
    let detail: String
    let colors: [Color]
    var width: CGFloat = 158
    @ViewBuilder var bottle: Bottle
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                AuraFill(colors: colors, strength: 0.62)
                bottle.padding(.vertical, 16).padding(.horizontal, 12)
            }
            .frame(width: width, height: width * 1.28)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .modifier(ZoomMark())
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(Theme.display(17)).foregroundStyle(Theme.cream).lineLimit(1)
                Text(house).font(Theme.label(13)).foregroundStyle(Theme.cream.opacity(0.75)).lineLimit(1)
                Text(detail).font(Theme.label(12)).foregroundStyle(Theme.muted).lineLimit(1)
            }
            .padding(.horizontal, 4)
        }
        .frame(width: width, alignment: .leading)
    }
}

// MARK: - Tab icons

struct TabGlyph: View {
    let tab: Tab
    let on: Bool
    var body: some View {
        Canvas { ctx, size in
            let k = size.width / 24
            ctx.scaleBy(x: k, y: k)
            let c = GraphicsContext.Shading.color(on ? Theme.cream : Theme.muted)
            let line = StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
            func draw(_ p: Path, fill: Bool = true) {
                if on && fill { ctx.fill(p, with: c) } else { ctx.stroke(p, with: c, style: line) }
            }
            switch tab {
            case .discover:
                for i in 0..<2 { draw(Mark.petal(i, center: CGPoint(x: 12, y: 12), size: 20)) }
            case .search:
                ctx.stroke(Path(ellipseIn: CGRect(x: 4, y: 4, width: 13, height: 13)), with: c, style: StrokeStyle(lineWidth: on ? 2.4 : 1.5))
                var h = Path(); h.move(to: CGPoint(x: 15.4, y: 15.4)); h.addLine(to: CGPoint(x: 20, y: 20))
                ctx.stroke(h, with: c, style: StrokeStyle(lineWidth: on ? 2.4 : 1.5, lineCap: .round))
            case .notes:
                // Three stacked tiers: top, heart, base.
                for (i, w) in [7.0, 12, 17].enumerated() {
                    draw(Path(roundedRect: CGRect(x: 12 - w / 2, y: 4 + Double(i) * 5.8, width: w, height: 4.2), cornerRadius: 2.1))
                }
            case .collection:
                draw(Path(roundedRect: CGRect(x: 5, y: 9, width: 14, height: 11.5), cornerRadius: 3))
                draw(Path(roundedRect: CGRect(x: 9, y: 3, width: 6, height: 4), cornerRadius: 1.2))
            case .more:
                for x in [6.8, 17.2] { for y in [6.8, 17.2] {
                    draw(Path(ellipseIn: CGRect(x: x - 3, y: y - 3, width: 6, height: 6)))
                } }
            }
        }
        .frame(width: 24, height: 24)
    }
}

// MARK: - Appearance settings

struct AppearanceCard: View {
    @AppStorage(BottlePhotos.preference) private var photos = true
    @AppStorage(Look.motion) private var motion = true
    @State private var current = UIApplication.shared.alternateIconName
    @State private var failed = false
    private let icons: [(String?, String, String)] = [(nil, "PreviewAppIcon", "Night"), ("IconPaper", "PreviewIconPaper", "Paper"), ("IconMono", "PreviewIconMono", "Mono")]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Appearance").font(Theme.display(22)).foregroundStyle(Theme.cream)
            if UIApplication.shared.supportsAlternateIcons {
                HStack(spacing: 18) {
                    ForEach(icons, id: \.1) { icon in
                        Button { choose(icon.0) } label: {
                            VStack(spacing: 8) {
                                Image(icon.1).resizable().frame(width: 62, height: 62)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .padding(3)
                                    .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous)
                                        .strokeBorder(current == icon.0 ? Theme.cream : .clear, lineWidth: 1.5))
                                Text(icon.2).font(Theme.label(12)).foregroundStyle(current == icon.0 ? Theme.cream : Theme.muted)
                            }
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel("\(icon.2) app icon")
                    }
                }
                if failed { Text("iOS didn't allow the icon change for this install.").font(Theme.label(13)).foregroundStyle(Theme.muted) }
            }
            Toggle("Real bottle photos", isOn: $photos)
            Toggle("Moving light on perfume pages", isOn: $motion)
        }
        .font(Theme.label(15)).foregroundStyle(Theme.cream)
        .tint(Mark.colors[2])
        .padding(18)
        .card()
    }

    private func choose(_ name: String?) {
        UIApplication.shared.setAlternateIconName(name) { e in
            Task { @MainActor in
                withAnimation(.smooth) { failed = e != nil; current = UIApplication.shared.alternateIconName }
            }
        }
    }
}
