import SwiftUI

/// Accords and notes, laid out the same way on every perfume page whatever the source.
struct ScentProfile: View {
    var accords: [Weighted]
    var top: [String] = []
    var heart: [String] = []
    var base: [String] = []
    /// Notes a source lists without saying when they appear.
    var flat: [String] = []
    var signature: [String] = []
    /// True while a source that could still fill the gaps is being read.
    var loading = false
    @State private var grown = false

    /// Some sources put everything in one tier; that isn't a pyramid.
    private var tiered: Bool { [top, heart, base].filter { !$0.isEmpty }.count >= 2 }
    private var single: [String] { tiered ? [] : (top + heart + base).isEmpty ? flat : top + heart + base }

    var body: some View {
        VStack(alignment: .leading, spacing: 30) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Main accords").font(Theme.display(22)).foregroundStyle(Theme.cream)
                if accords.isEmpty {
                    placeholder(4)
                } else {
                    VStack(spacing: 4) {
                        ForEach(Array(accords.prefix(6).enumerated()), id: \.element.name) { i, a in
                            let known = Catalog.shared.allAccords.first { $0.caseInsensitiveCompare(a.name) == .orderedSame }
                            let line = AccordLine(name: a.name, fraction: grown ? a.strength / 100 : 0, delay: Double(i) * 0.05)
                                .padding(.vertical, 6).contentShape(Rectangle())
                            if let known {
                                NavigationLink(value: Route.accord(known)) { line }.buttonStyle(PressableStyle(scale: 0.99))
                            } else { line }
                        }
                    }
                    .onAppear { grown = true }
                    .transition(.opacity)
                }
            }
            VStack(alignment: .leading, spacing: 14) {
                Text("Fragrance notes").font(Theme.display(22)).foregroundStyle(Theme.cream)
                if tiered {
                    LivePyramid(pyramid: ScentoPerfume.Pyramid(top: top, heart: heart, base: base), signature: signature).transition(.opacity)
                } else if !single.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Listed together, without top, heart and base").font(Theme.label(12)).foregroundStyle(Theme.muted)
                        FlowLayout(spacing: 8) { ForEach(single, id: \.self) { LiveNoteChip(name: $0, signature: signature.contains($0)) } }
                    }
                    .transition(.opacity)
                } else {
                    placeholder(3)
                }
            }
        }
        .padding(.horizontal, 20)
        .animation(.smooth(duration: 0.5), value: accords)
        .animation(.smooth(duration: 0.5), value: top + heart + base + flat)
    }

    @ViewBuilder private func placeholder(_ n: Int) -> some View {
        if loading { SkeletonRows(count: n) } else {
            Text("Not listed by any source yet").font(Theme.label(14)).foregroundStyle(Theme.muted)
        }
    }
}

/// The bar at the top of every perfume page.
struct PerfumeBar: View {
    let title: String
    let id: String
    let card: ShareCardView
    let solid: Bool
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        HStack {
            Button { dismiss() } label: { GlassIcon(symbol: "chevron.left") }.accessibilityLabel("Back")
            Spacer()
            Text(title).font(Theme.display(17)).foregroundStyle(Theme.cream).lineLimit(1)
                .opacity(solid ? 1 : 0).offset(y: solid ? 0 : 8)
            Spacer()
            CompareButton(id: id)
            ShareCardButton(card: card)
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background {
            Rectangle().fill(.ultraThinMaterial)
                .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.78), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                .ignoresSafeArea()
                .opacity(solid ? 1 : 0)
        }
        .animation(Theme.spring, value: solid)
    }
}

/// Softens content as it scrolls under the clock, on screens without a bar.
struct StatusFade: ViewModifier {
    @State private var on = false
    func body(content: Content) -> some View {
        content
            .onScrollGeometryChangeCompat { let v = $0 > 12; if v != on { on = v } }
            .overlay(alignment: .top) {
                Color.clear.frame(height: 10)
                    .background {
                        Rectangle().fill(.ultraThinMaterial)
                            .overlay(Theme.ink.opacity(0.45))
                            .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.7), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                            .ignoresSafeArea(edges: .top)
                    }
                    .opacity(on ? 1 : 0)
                    .animation(.easeOut(duration: 0.2), value: on)
                    .allowsHitTesting(false)
            }
    }
}
