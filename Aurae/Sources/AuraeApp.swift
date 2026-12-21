import SwiftUI

@main
struct AuraeApp: App {
    @State private var store = UserStore()
    @State private var showSplash = true

    init() {
        // The app draws its own floating tab bar.
        UITabBar.appearance().isHidden = true
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                RootView()
                    .environment(store)
                if showSplash {
                    SplashView()
                        .transition(.opacity.combined(with: .scale(scale: 1.08)))
                        .zIndex(1)
                }
            }
            .preferredColorScheme(.dark)
            .tint(Theme.gold)
            .task {
                try? await Task.sleep(for: .seconds(1.4))
                withAnimation(.easeInOut(duration: 0.6)) { showSplash = false }
            }
        }
    }
}

struct SplashView: View {
    @State private var drawn = false
    @State private var glow = false
    var body: some View {
        ZStack {
            AmbientBackground()
            VStack(spacing: 16) {
                ZStack {
                    Circle()
                        .trim(from: 0, to: drawn ? 1 : 0)
                        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .frame(width: 96, height: 96)
                        .rotationEffect(.degrees(-90))
                    Image(systemName: "drop.fill")
                        .font(.system(size: 38))
                        .foregroundStyle(Theme.accent)
                        .scaleEffect(glow ? 1 : 0.6)
                        .opacity(glow ? 1 : 0)
                }
                Text("Aurae")
                    .font(Theme.display(44))
                    .foregroundStyle(Theme.cream)
                    .opacity(glow ? 1 : 0)
                    .offset(y: glow ? 0 : 10)
                Text("THE SCENT ENCYCLOPEDIA")
                    .font(Theme.label(11, .semibold)).tracking(3)
                    .foregroundStyle(Theme.muted)
                    .opacity(glow ? 1 : 0)
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9)) { drawn = true }
            withAnimation(.spring(response: 0.7, dampingFraction: 0.7).delay(0.35)) { glow = true }
        }
    }
}
