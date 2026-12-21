import SwiftUI

// MARK: - Today's pick: suggests one of your own perfumes for the weather and time of day.

enum Mood {
    static let fresh: Set<String> = ["Citrus", "Fresh", "Marine", "Aquatic", "Green", "Fresh Spicy", "Aromatic", "Lavender", "Ozonic", "Mineral", "Musky", "Aldehydic", "Fruity", "White Floral"]
    static let warm: Set<String> = ["Amber", "Vanilla", "Oud", "Warm Spicy", "Tobacco", "Leather", "Sweet", "Boozy", "Balsamic", "Smoky", "Coffee", "Cacao", "Praline", "Caramel", "Incense", "Almond", "Patchouli", "Woody"]

    /// Positive = fresh, negative = warm.
    static func freshness(_ item: ShelfItem) -> Double {
        switch item {
        case .local(let p):
            var s = 0.0
            for a in p.accords.prefix(4) {
                if fresh.contains(a.name) { s += Double(a.strength) }
                if warm.contains(a.name) { s -= Double(a.strength) }
            }
            return s / 100
        case .remote(let r):
            let f = r.family.lowercased()
            if ["citrus", "sea", "aqua", "green", "fresh", "fruit", "herb"].contains(where: f.contains) { return 1 }
            if ["amber", "resin", "spice", "sweet", "gourmand", "leather", "smoke", "wood"].contains(where: f.contains) { return -1 }
            return 0
        }
    }

    /// Bahrain-style climate by default: hot from April to October.
    static var wantsFresh: Double {
        let cal = Calendar.current
        let month = cal.component(.month, from: .now)
        let hour = cal.component(.hour, from: .now)
        let hot = (4...10).contains(month)
        let day = (7..<18).contains(hour)
        return (hot ? 1 : -0.5) + (day ? 0.6 : -0.8)
    }

    static var context: String {
        let hour = Calendar.current.component(.hour, from: .now)
        let month = Calendar.current.component(.month, from: .now)
        let hot = (4...10).contains(month)
        let part = (5..<12).contains(hour) ? "morning" : (12..<18).contains(hour) ? "afternoon" : "evening"
        return "\(hot ? "Warm" : "Cool") \(part)"
    }
}

struct TodaysPick: View {
    @Environment(UserStore.self) private var store
    @State private var shuffle = 0

    private var pick: ShelfItem? {
        let owned = Array(Set(store.items(on: .have) + store.items(on: .signature)))
        guard !owned.isEmpty else { return nil }
        let want = Mood.wantsFresh
        let recent = Set(store.wearLog.filter { $0.value.contains { Date().timeIntervalSince($0) < 2 * 86400 } }.map(\.key))
        let ranked = owned.sorted { a, b in
            score(a, want, recent) > score(b, want, recent)
        }
        return ranked[shuffle % ranked.count]
    }

    private func score(_ i: ShelfItem, _ want: Double, _ recent: Set<String>) -> Double {
        var s = Mood.freshness(i) * want
        if recent.contains(i.id) { s -= 3 }
        s += Double(store.entry(i.id).rating) * 0.2
        return s
    }

    var body: some View {
        if let item = pick {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Today's pick", subtitle: "\(Mood.context) · from your shelf")
                HStack(spacing: 16) {
                    bottle(item).frame(width: 92, height: 140)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(house(item).uppercased()).font(Theme.label(11, .semibold)).tracking(1.4).foregroundStyle(Theme.gold).lineLimit(1)
                        Text(item.name).font(Theme.display(22)).foregroundStyle(Theme.cream).lineLimit(2)
                        HStack(spacing: 8) {
                            NavigationLink(value: route(item)) {
                                Text("Open").font(Theme.label(13, .semibold))
                                    .padding(.horizontal, 14).padding(.vertical, 8)
                                    .foregroundStyle(Theme.ink).background(Theme.accent, in: Capsule())
                            }
                            Button {
                                withAnimation(Theme.bouncy) { shuffle += 1 }
                            } label: {
                                Image(systemName: "shuffle").font(.system(size: 13, weight: .bold))
                                    .frame(width: 34, height: 34)
                                    .foregroundStyle(Theme.cream).background(Theme.surfaceHigh, in: Circle())
                            }
                            .sensoryFeedback(.selection, trigger: shuffle)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)
                .card()
                .padding(.horizontal, 20)
                .id(item.id)
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
            }
        }
    }

    private func house(_ i: ShelfItem) -> String {
        switch i {
        case .local(let p): Catalog.shared.brandName(p)
        case .remote(let r): r.house
        }
    }

    private func route(_ i: ShelfItem) -> Route {
        switch i {
        case .local(let p): .perfume(p.id)
        case .remote(let r): .live(r)
        }
    }

    @ViewBuilder
    private func bottle(_ i: ShelfItem) -> some View {
        switch i {
        case .local(let p): BottleView(perfume: p)
        case .remote(let r): LiveBottle(name: r.name, house: r.house, family: r.family)
        }
    }
}

// MARK: - For you: built from the perfumes you rated 4 or 5 stars.

struct ForYou: View {
    @Environment(UserStore.self) private var store

    var body: some View {
        let catalog = Catalog.shared
        let loved = catalog.perfumes.filter { store.entry($0.id).rating >= 4 }
        if !loved.isEmpty {
            let excluded = Set(store.data.filter { $0.value.rating > 0 || !$0.value.shelves.isEmpty }.map(\.key))
            var counts: [String: Int] = [:]
            let _ = loved.forEach { l in catalog.similar(to: l).prefix(6).forEach { counts[$0.id, default: 0] += 1 } }
            let picks = counts.filter { !excluded.contains($0.key) }
                .sorted { $0.value > $1.value }
                .compactMap { catalog.perfume($0.key) }
            if !picks.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    SectionHeader(title: "For you", subtitle: "Because you loved \(loved.prefix(2).map(\.name).joined(separator: " and "))")
                    HorizontalShelf(perfumes: Array(picks.prefix(10)))
                }
            }
        }
    }
}

// MARK: - Wear diary on the Shelf tab

struct WearDiary: View {
    @Environment(UserStore.self) private var store
    @State private var shown = false

    var body: some View {
        let days = store.wornDays(last: 34)
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let cells: [Date] = (0..<35).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: today) }
        let top = store.mostWorn.prefix(3)

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Wear diary").font(Theme.display(20)).foregroundStyle(Theme.cream)
                Spacer()
                Text("\(days.count) days in 5 weeks").font(Theme.label(12, .semibold)).foregroundStyle(Theme.gold)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 5) {
                ForEach(Array(cells.enumerated()), id: \.offset) { i, d in
                    let on = days.contains(d)
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(on ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.surfaceHigh))
                        .aspectRatio(1, contentMode: .fit)
                        .overlay {
                            if cal.isDateInToday(d) {
                                RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Theme.cream.opacity(0.7), lineWidth: 1)
                            }
                        }
                        .scaleEffect(shown ? 1 : 0.3)
                        .opacity(shown ? 1 : 0)
                        .animation(.spring(response: 0.5, dampingFraction: 0.7).delay(Double(i) * 0.012), value: shown)
                }
            }
            if !top.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Most worn").font(Theme.label(13, .semibold)).foregroundStyle(Theme.muted)
                    ForEach(Array(top), id: \.0) { id, n in
                        let d = store.displayName(id)
                        HStack {
                            Text(d.name).font(Theme.label(14, .semibold)).foregroundStyle(Theme.cream).lineLimit(1)
                            Text(d.house).font(Theme.label(12)).foregroundStyle(Theme.muted).lineLimit(1)
                            Spacer()
                            Text("\(n)×").font(Theme.label(13, .bold)).foregroundStyle(Theme.gold)
                        }
                    }
                }
            } else {
                Text("Tap \"I'm wearing this today\" on anything you own to fill your diary.")
                    .font(Theme.label(12)).foregroundStyle(Theme.muted)
            }
        }
        .padding(16)
        .card()
        .onAppear { shown = true }
    }
}

// MARK: - Shareable card image

struct ShareCardView: View {
    let name: String
    let house: String
    let liquid: [Color]
    let seed: UInt64
    let accords: [String]
    let rating: Int

    var body: some View {
        VStack(spacing: 18) {
            FlaconView(seed: seed, liquid: liquid, title: name, subtitle: house, animated: false)
                .frame(height: 300)
            VStack(spacing: 6) {
                Text(house.uppercased()).font(.system(size: 13, weight: .semibold)).tracking(2.5).foregroundStyle(Theme.gold)
                Text(name).font(.system(size: 36, weight: .semibold, design: .serif)).foregroundStyle(Theme.cream)
                    .multilineTextAlignment(.center)
                if !accords.isEmpty {
                    Text(accords.prefix(3).joined(separator: " · ").lowercased())
                        .font(.system(size: 14, weight: .medium, design: .rounded)).foregroundStyle(Theme.muted)
                }
                if rating > 0 {
                    HStack(spacing: 4) {
                        ForEach(1...5, id: \.self) { i in
                            Image(systemName: i <= rating ? "star.fill" : "star")
                                .foregroundStyle(i <= rating ? Theme.gold : Theme.muted)
                        }
                    }
                    .font(.system(size: 16))
                    .padding(.top, 4)
                }
            }
            Text("AURAE").font(.system(size: 11, weight: .bold)).tracking(4).foregroundStyle(Theme.muted)
        }
        .padding(36)
        .frame(width: 420, height: 640)
        .background {
            ZStack {
                Theme.ink
                RadialGradient(colors: [(liquid.first ?? Theme.gold).opacity(0.45), .clear], center: .top, startRadius: 0, endRadius: 420)
            }
        }
    }
}

/// Renders the share card once and offers it through the share sheet.
struct ShareCardButton: View {
    let card: ShareCardView
    @State private var image: Image?

    var body: some View {
        Group {
            if let image {
                ShareLink(item: image, preview: SharePreview(card.name, image: image)) {
                    GlassIcon(symbol: "square.and.arrow.up")
                }
            } else {
                GlassIcon(symbol: "square.and.arrow.up").opacity(0.5)
            }
        }
        .task {
            let r = ImageRenderer(content: card)
            r.scale = 3
            if let ui = r.uiImage { image = Image(uiImage: ui) }
        }
    }
}
