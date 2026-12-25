import SwiftUI

/// What the year looked like, from the shelf, stars and wear diary on this phone.
@MainActor
struct YearSummary {
    let year: Int
    var shelf: [ShelfItem] = []
    var houses = 0
    var topHouse: (name: String, count: Int)?
    var accords: [(String, Double)] = []
    var notes: [String] = []
    var daysWorn = 0
    var star: ShelfItem?
    var starReason = ""

    static let needed = 3
    var isReady: Bool { shelf.count >= Self.needed }

    /// The year being looked back on: this one, or last year during January.
    static var current: Int {
        let c = Calendar.current.dateComponents([.year, .month], from: .now)
        return (c.year ?? 2026) - ((c.month ?? 12) == 1 ? 1 : 0)
    }
    /// December and January, when a look back makes sense on the home screen.
    static var inSeason: Bool { [12, 1].contains(Calendar.current.component(.month, from: .now)) }

    init(store: UserStore) {
        year = Self.current
        shelf = store.owned
        let byHouse = Dictionary(grouping: shelf, by: \.house).mapValues(\.count)
        houses = byHouse.count
        if let h = byHouse.max(by: { ($0.value, $1.key) < ($1.value, $0.key) }), h.value > 1 { topHouse = (h.key, h.value) }
        let taste = Taste.learn(from: store)
        if taste.isReady { accords = Array(taste.topAccords.prefix(3)); notes = Array(taste.favouriteNotes.prefix(3)) }

        let cal = Calendar.current, y = year
        let worn = store.wearLog.mapValues { $0.filter { cal.component(.year, from: $0) == y } }.filter { !$0.value.isEmpty }
        daysWorn = Set(worn.values.joined().map { cal.startOfDay(for: $0) }).count
        if let top = worn.max(by: { ($0.value.count, $1.key) < ($1.value.count, $0.key) }), top.value.count > 1, let item = ShelfItem(id: top.key, store: store) {
            star = item; starReason = "Worn \(top.value.count) times, more than any other"
        } else if let best = shelf.max(by: { store.entry($0.id).rating < store.entry($1.id).rating }), store.entry(best.id).rating >= 4 {
            star = best; starReason = "You gave it \(store.entry(best.id).rating.stars) stars"
        }
    }

    var colors: [Color] {
        accords.isEmpty ? [Mark.colors[2], Mark.colors[0], Theme.copper] : accords.map { Theme.color(forAccord: $0.0.capitalized) }
    }
}

/// The entry on Insights and, around New Year, on Discover.
struct YearBanner: View {
    @Environment(UserStore.self) private var store
    @State private var open = false
    var body: some View {
        let s = YearSummary(store: store)
        Button { open = true } label: {
            ZStack(alignment: .leading) {
                AuraFill(colors: s.colors, strength: 0.75)
                VStack(alignment: .leading, spacing: 5) {
                    Text("Your \(String(s.year)) in scent").font(Theme.display(25)).foregroundStyle(Theme.cream)
                    Text(s.isReady ? "Your shelf, your taste and your bottle of the year"
                                   : "Mark \(YearSummary.needed - s.shelf.count) more as \"Have\" to see it")
                        .font(Theme.label(13)).foregroundStyle(Theme.cream.opacity(0.8)).multilineTextAlignment(.leading)
                }
                .padding(20)
            }
            .frame(height: 112)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(PressableStyle(scale: 0.98))
        .disabled(!s.isReady)
        .padding(.horizontal, 20)
        .fullScreenCover(isPresented: $open) { YearStory(summary: s) }
        .onAppear { if Demo.screen == "year" { open = true } }
    }
}

struct YearStory: View {
    let summary: YearSummary
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var index = 0
    @State private var progress = 0.0
    @State private var held = false
    @State private var image: Image?

    private enum Page { case intro, shelf, taste, star, finale }
    private var pages: [Page] {
        var p: [Page] = [.intro, .shelf]
        if !summary.accords.isEmpty { p.append(.taste) }
        if summary.star != nil { p.append(.star) }
        return p + [.finale]
    }
    private static let seconds = 6.0

    var body: some View {
        let page = pages[index]
        ZStack {
            AuraFill(colors: rotated, strength: 0.95).ignoresSafeArea()
                .animation(.easeInOut(duration: 1.1), value: index)
            // Left third goes back, the rest goes forward; holding pauses.
            HStack(spacing: 0) {
                Color.clear.contentShape(Rectangle()).frame(maxWidth: 130).onTapGesture { move(-1) }
                Color.clear.contentShape(Rectangle()).onTapGesture { move(1) }
            }
            .simultaneousGesture(LongPressGesture(minimumDuration: 0.25).sequenced(before: DragGesture(minimumDistance: 0))
                .onChanged { v in if case .second = v { held = true } }
                .onEnded { _ in held = false })
            .accessibilityHidden(true)

            content(page)
                .id(index)
                .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 1.04)), removal: .opacity))
                .padding(.horizontal, 28)

            VStack {
                HStack(spacing: 5) {
                    ForEach(pages.indices, id: \.self) { i in
                        Capsule().fill(Theme.cream.opacity(0.28))
                            .overlay(alignment: .leading) {
                                GeometryReader { g in Capsule().fill(Theme.cream).frame(width: g.size.width * (i < index ? 1 : i == index ? progress : 0)) }
                            }
                            .frame(height: 3)
                    }
                }
                .accessibilityHidden(true)
                HStack {
                    if voiceOver && index + 1 < pages.count { Button("Next") { move(1) }.foregroundStyle(Theme.cream) }
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.cream).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Close")
                }
                Spacer()
            }
            .padding(.horizontal, 16).padding(.top, 8)
        }
        .statusBarHidden()
        .task(id: index) { await play() }
        .task {
            let r = ImageRenderer(content: YearCard(summary: summary))
            r.scale = 3
            if let ui = r.uiImage { image = Image(uiImage: ui) }
        }
    }

    private var rotated: [Color] {
        let c = summary.colors
        return c.indices.map { c[($0 + index) % c.count] }
    }

    private func move(_ d: Int) {
        let n = index + d
        guard pages.indices.contains(n) else { return }
        progress = 0
        withAnimation(.smooth(duration: 0.55)) { index = n }
    }

    private func play() async {
        progress = 0
        guard !voiceOver else { return }
        while progress < 1 {
            try? await Task.sleep(for: .milliseconds(33))
            if Task.isCancelled { return }
            if !held { progress = min(1, progress + 0.033 / Self.seconds) }
        }
        if index + 1 < pages.count { move(1) }
    }

    @ViewBuilder private func content(_ p: Page) -> some View {
        switch p {
        case .intro:
            VStack(spacing: 26) {
                AuraMark().frame(width: 130, height: 130)
                Text("Your \(String(summary.year))\nin scent").font(Theme.display(48)).multilineTextAlignment(.center)
            }
            .foregroundStyle(Theme.cream)
        case .shelf:
            VStack(alignment: .leading, spacing: 14) {
                YearCount(to: summary.shelf.count).font(Theme.display(130)).minimumScaleFactor(0.5).lineLimit(1)
                Text("perfumes on your shelf, from \(summary.houses) house\(summary.houses == 1 ? "" : "s").").font(Theme.display(30))
                if let h = summary.topHouse {
                    Text("\(h.name) leads with \(h.count).").font(Theme.label(17)).opacity(0.85)
                }
                if summary.daysWorn > 0 {
                    Text("You logged a scent on \(summary.daysWorn) day\(summary.daysWorn == 1 ? "" : "s").").font(Theme.label(17)).opacity(0.85)
                }
            }
            .foregroundStyle(Theme.cream)
            .frame(maxWidth: .infinity, alignment: .leading)
        case .taste:
            VStack(alignment: .leading, spacing: 30) {
                Text("You lean \(summary.accords[0].0.lowercased())").font(Theme.display(42)).fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .bottom, spacing: 18) {
                    ForEach(Array(summary.accords.enumerated()), id: \.offset) { i, a in
                        VStack(spacing: 10) {
                            AuraOrb(color: Theme.color(forAccord: a.0.capitalized)).frame(width: [122, 88, 62][i])
                            Text(a.0.capitalized).font(Theme.label(15))
                        }
                        .modifier(PopIn(delay: 0.25 + Double(i) * 0.18))
                    }
                }
                if !summary.notes.isEmpty {
                    Text("You keep coming back to \(summary.notes.map { $0.lowercased() }.formatted(.list(type: .and))).").font(Theme.label(17)).opacity(0.85)
                }
            }
            .foregroundStyle(Theme.cream)
            .frame(maxWidth: .infinity, alignment: .leading)
        case .star:
            if let s = summary.star {
                VStack(spacing: 18) {
                    Text("Your bottle of the year").font(Theme.label(17)).opacity(0.85)
                    ItemBottle(item: s, animated: true).frame(height: 330)
                    Text(s.name).font(Theme.display(38)).multilineTextAlignment(.center).minimumScaleFactor(0.6).lineLimit(2)
                    Text(summary.starReason).font(Theme.label(16)).opacity(0.85)
                }
                .foregroundStyle(Theme.cream)
                .allowsHitTesting(false)
            }
        case .finale:
            VStack(spacing: 22) {
                YearCard(summary: summary)
                    .frame(width: 420, height: 640).scaleEffect(0.68).frame(width: 286, height: 436)
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .shadow(color: .black.opacity(0.4), radius: 24, y: 12)
                    .allowsHitTesting(false)
                if let image {
                    ShareLink(item: image, preview: SharePreview("My \(String(summary.year)) in scent", image: image)) {
                        Text("Share").font(Theme.label(16, .semibold)).foregroundStyle(Theme.ink)
                            .frame(width: 200, height: 50).background(Theme.cream, in: Capsule())
                    }
                }
            }
        }
    }
}

/// The picture people can share. Uses the 3D bottle, never the brand photo.
struct YearCard: View {
    let summary: YearSummary
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            AuraFill(colors: summary.colors, strength: 0.95)
            if let s = summary.star {
                FlaconView(liquid: PaletteStore.get(s.name, s.house)?.liquid ?? summary.colors, title: s.name, subtitle: s.house, animated: false,
                           cap: PaletteStore.get(s.name, s.house)?.cap, allowPhoto: false, instant: true)
                    .frame(height: 330).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).padding(.top, 24)
            }
            LinearGradient(colors: [.clear, Theme.ink.opacity(0.82)], startPoint: UnitPoint(x: 0.5, y: 0.35), endPoint: .bottom)
            VStack(alignment: .leading, spacing: 10) {
                Text("My \(String(summary.year)) in scent").font(Theme.display(38))
                line("On my shelf", "\(summary.shelf.count) perfumes, \(summary.houses) houses")
                if !summary.accords.isEmpty { line("I lean", summary.accords.map { $0.0.lowercased() }.formatted(.list(type: .and))) }
                if let s = summary.star { line("Bottle of the year", s.name) }
                HStack(spacing: 6) {
                    AuraMark().frame(width: 26, height: 26)
                    Text("Aurae").font(Theme.display(20))
                }
                .padding(.top, 8)
            }
            .foregroundStyle(Theme.cream)
            .padding(30)
        }
        .frame(width: 420, height: 640)
    }
    private func line(_ a: String, _ b: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(a).font(.system(size: 14)).opacity(0.7)
            Text(b).font(.system(size: 18, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}

private struct YearCount: View {
    let to: Int
    @State private var n = 0
    var body: some View {
        Text("\(n)").contentTransition(.numericText(value: Double(n))).monospacedDigit()
            .onAppear { withAnimation(.smooth(duration: 1.2).delay(0.2)) { n = to } }
            .accessibilityLabel("\(to)")
    }
}

private struct PopIn: ViewModifier {
    let delay: Double
    @State private var on = false
    func body(content: Content) -> some View {
        content.scaleEffect(on ? 1 : 0.2, anchor: .bottom).opacity(on ? 1 : 0)
            .onAppear { withAnimation(.spring(response: 0.7, dampingFraction: 0.62).delay(delay)) { on = true } }
    }
}
