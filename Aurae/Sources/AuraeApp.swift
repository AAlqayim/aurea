import SwiftUI

@main
struct AuraeApp: App {
    @State private var store = UserStore()
    @State private var showSplash = true

    init() {
        // The app draws its own floating tab bar.
        UITabBar.appearance().isHidden = true
    }

    @State private var phase: LaunchPhase = .intro

    var body: some Scene {
        WindowGroup {
            ZStack {
                // The app sits underneath and settles into place as the splash dissolves.
                RootView()
                    .environment(store)
                    .scaleEffect(phase == .done ? 1 : 0.96)
                    .opacity(phase == .intro ? 0 : 1)
                    .blur(radius: phase == .done ? 0 : 8)
                if phase != .done {
                    SplashView(phase: phase)
                        .allowsHitTesting(phase == .intro)
                        .zIndex(1)
                }
            }
            .background(Theme.ink.ignoresSafeArea())
            .preferredColorScheme(.dark)
            .tint(Theme.gold)
            .task {
                try? await Task.sleep(for: .seconds(1.25))
                withAnimation(.smooth(duration: 0.55)) { phase = .outro }
                try? await Task.sleep(for: .seconds(0.35))
                withAnimation(.smooth(duration: 0.7)) { phase = .done }
            }
        }
    }
}

enum LaunchPhase { case intro, outro, done }

struct SplashView: View {
    let phase: LaunchPhase
    @State private var drawn = false
    @State private var shown = false

    var body: some View {
        ZStack {
            Theme.ink.ignoresSafeArea()
                .opacity(phase == .intro ? 1 : 0)
            VStack(spacing: 16) {
                ZStack {
                    Circle()
                        .trim(from: 0, to: drawn ? 1 : 0)
                        .stroke(Theme.gold.opacity(0.8), style: StrokeStyle(lineWidth: 1, lineCap: .round))
                        .frame(width: 92, height: 92)
                        .rotationEffect(.degrees(-90))
                    Image(systemName: "drop")
                        .font(.system(size: 32, weight: .ultraLight))
                        .foregroundStyle(Theme.gold)
                        .opacity(shown ? 1 : 0)
                        .scaleEffect(shown ? 1 : 0.85)
                }
                .scaleEffect(phase == .intro ? 1 : 0.82)
                Text("Aurae")
                    .font(Theme.display(42))
                    .foregroundStyle(Theme.cream)
                    .tracking(phase == .intro ? 0.5 : 6)
                    .opacity(shown ? 1 : 0)
                    .offset(y: shown ? 0 : 6)
                Text("THE SCENT ENCYCLOPEDIA")
                    .font(Theme.eyebrow).tracking(3)
                    .foregroundStyle(Theme.muted)
                    .opacity(shown ? 1 : 0)
            }
            .opacity(phase == .intro ? 1 : 0)
            .offset(y: phase == .intro ? 0 : -10)
            .blur(radius: phase == .intro ? 0 : 4)
        }
        .onAppear {
            withAnimation(.smooth(duration: 1.0)) { drawn = true }
            withAnimation(.smooth(duration: 0.8).delay(0.3)) { shown = true }
        }
    }
}
