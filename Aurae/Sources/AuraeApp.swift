import SwiftUI

@main
struct AuraeApp: App {
    @State private var store = UserStore()
    @State private var showSplash = true

    init() {
        // The app draws its own floating tab bar.
        UITabBar.appearance().isHidden = true
        if Demo.isOn { Demo.seed(store) }
    }

    @State private var phase: LaunchPhase = .intro

    var body: some Scene {
        WindowGroup {
            ZStack {
                // The background browser lives full-size behind everything so the system doesn't pause its scripts.
                BrowserHost()
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                // Home is built and laid out underneath from the start, so the reveal has nothing left to load.
                RootView()
                    .environment(store)
                    .scaleEffect(phase == .intro ? 1.08 : 1)
                    .opacity(phase == .intro ? 0.6 : 1)
                if phase != .done {
                    SplashView(phase: phase)
                        .allowsHitTesting(false)
                        .zIndex(1)
                }
            }
            .background(Theme.ink.ignoresSafeArea())
            .preferredColorScheme(.dark)
            .tint(Theme.gold)
            .task {
                if Demo.isOn { LaunchState.shared.revealed = true; phase = .done; return }
                try? await Task.sleep(for: .seconds(3.1))
                withAnimation(.timingCurve(0.55, 0, 0.2, 1, duration: 1.5)) { phase = .outro }
                try? await Task.sleep(for: .seconds(0.35))
                LaunchState.shared.revealed = true
                try? await Task.sleep(for: .seconds(1.3))
                phase = .done
            }
        }
    }
}

enum LaunchPhase { case intro, outro, done }

/// Lets the home screen hold its entrance animations until the splash opens.
@Observable
final class LaunchState {
    static let shared = LaunchState()
    var revealed = false
}

struct SplashView: View {
    let phase: LaunchPhase
    @State private var start = Date()
    @State private var titleShown = false

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let maxR = hypot(size.width, size.height)
            ZStack {
                Theme.ink
                TimelineView(.animation) { tl in
                    // Played at a calmer pace than real time.
                    let t = tl.date.timeIntervalSince(start) / 1.55
                    Canvas { ctx, sz in SplashPainter(t: t, size: sz).draw(&ctx) }
                }
                VStack(spacing: 10) {
                    Text("Aurae")
                        .font(Theme.display(40))
                        .foregroundStyle(Theme.cream)
                        .tracking(titleShown ? 1 : 8)
                        .opacity(titleShown ? 1 : 0)
                    Text("THE SCENT ENCYCLOPEDIA")
                        .font(Theme.eyebrow).tracking(3)
                        .foregroundStyle(Theme.muted)
                        .opacity(titleShown ? 1 : 0)
                }
                .offset(y: 104)
            }
            .scaleEffect(phase == .intro ? 1 : 1.05)
            // Circular reveal: a hole opens from the centre of the ripple and widens to the edges.
            .mask {
                Rectangle()
                    .overlay {
                        Circle()
                            .frame(width: phase == .intro ? 0 : maxR * 2, height: phase == .intro ? 0 : maxR * 2)
                            .position(x: size.width / 2, y: size.height / 2)
                            .blendMode(.destinationOut)
                    }
                    .compositingGroup()
            }
        }
        .ignoresSafeArea()
        .onAppear {
            start = Date()
            withAnimation(.smooth(duration: 1.1).delay(1.9)) { titleShown = true }
        }
    }
}

/// Rain, a falling drop, its splash and the ripple that becomes the logo ring.
private struct SplashPainter {
    let t: Double
    let size: CGSize

    private func ease(_ x: Double) -> Double { x * x }
    private func easeOut(_ x: Double) -> Double { 1 - pow(1 - x, 3) }
    private func clamp(_ x: Double) -> Double { max(0, min(1, x)) }

    func draw(_ ctx: inout GraphicsContext) {
        let cx = size.width / 2, cy = size.height / 2
        let gold = Theme.gold

        // 1. Fine rain, fading in then easing off as the main drop lands.
        let rainAlpha = clamp(t / 0.3) * (1 - clamp((t - 0.9) / 0.6))
        if rainAlpha > 0 {
            for i in 0..<46 {
                let s = Double(i)
                let x = (s * 97.3).truncatingRemainder(dividingBy: Double(size.width))
                let speed = 900 + (s * 53).truncatingRemainder(dividingBy: 500)
                let len = 14 + (s * 7).truncatingRemainder(dividingBy: 22)
                let y = (t * speed + s * 131).truncatingRemainder(dividingBy: Double(size.height) + 80) - 40
                var p = Path()
                p.move(to: CGPoint(x: x, y: y))
                p.addLine(to: CGPoint(x: x - 2, y: y + len))
                ctx.stroke(p, with: .color(gold.opacity(0.18 * rainAlpha * (0.4 + (s * 0.37).truncatingRemainder(dividingBy: 0.6)))), lineWidth: 1)
            }
        }

        // 2. The main drop falls (accelerating) to the centre.
        let fall = clamp((t - 0.2) / 0.6)
        if fall > 0 && fall < 1 {
            let y = -40 + (cy + 40) * ease(fall)
            let stretch = 1 + fall * 0.6
            var drop = Path()
            let r: CGFloat = 9
            drop.move(to: CGPoint(x: cx, y: y - r * 2.4 * stretch))
            drop.addQuadCurve(to: CGPoint(x: cx + r, y: y), control: CGPoint(x: cx + r, y: y - r * 1.2 * stretch))
            drop.addArc(center: CGPoint(x: cx, y: y), radius: r, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
            drop.addQuadCurve(to: CGPoint(x: cx, y: y - r * 2.4 * stretch), control: CGPoint(x: cx - r, y: y - r * 1.2 * stretch))
            ctx.fill(drop, with: .linearGradient(Gradient(colors: [gold.opacity(0.5), gold]),
                                                 startPoint: CGPoint(x: cx, y: y - r * 2.4), endPoint: CGPoint(x: cx, y: y + r)))
        }

        // 3. Impact: a few droplets jump up and fall back.
        let hit = 0.8
        let sp = t - hit
        if sp > 0 && sp < 0.6 {
            for i in 0..<8 {
                let a = Double(i) / 8 * .pi - .pi        // upward half
                let v = 120 + Double(i % 3) * 40
                let x = cx + CGFloat(cos(a) * v * sp)
                let y = cy + CGFloat(sin(a) * v * sp + 420 * sp * sp)
                let rr = CGFloat(2.2 - sp * 3)
                if rr > 0 {
                    ctx.fill(Path(ellipseIn: CGRect(x: x - rr, y: y - rr, width: rr * 2, height: rr * 2)),
                             with: .color(gold.opacity(1 - sp / 0.6)))
                }
            }
        }

        // 4. Ripples spread out; the first settles into the logo ring.
        for k in 0..<3 {
            let rt = t - hit - Double(k) * 0.16
            guard rt > 0 else { continue }
            let p = clamp(rt / 1.1)
            let radius = CGFloat(easeOut(p)) * (k == 0 ? 46 : CGFloat(80 + k * 40))
            let alpha = k == 0 ? 0.85 : (1 - p) * 0.35
            let ring = Path(ellipseIn: CGRect(x: cx - radius, y: cy - radius * (k == 0 ? 1 : 0.32), width: radius * 2,
                                              height: radius * 2 * (k == 0 ? 1 : 0.32)))
            ctx.stroke(ring, with: .color(gold.opacity(alpha)), lineWidth: k == 0 ? 1.2 : 0.8)
        }

        // 5. The drop reappears inside the ring as the mark.
        let mark = clamp((t - 1.15) / 0.5)
        if mark > 0 {
            let r: CGFloat = 8 + CGFloat(easeOut(mark)) * 3
            var drop = Path()
            drop.move(to: CGPoint(x: cx, y: cy - r * 2.2))
            drop.addQuadCurve(to: CGPoint(x: cx + r, y: cy + r * 0.4), control: CGPoint(x: cx + r, y: cy - r * 0.9))
            drop.addArc(center: CGPoint(x: cx, y: cy + r * 0.4), radius: r, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
            drop.addQuadCurve(to: CGPoint(x: cx, y: cy - r * 2.2), control: CGPoint(x: cx - r, y: cy - r * 0.9))
            ctx.stroke(drop, with: .color(gold.opacity(mark)), lineWidth: 1.1)
        }
    }
}
