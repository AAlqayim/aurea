import SwiftUI

// MARK: - Today's pick: one of your own perfumes for the weather and time of day.

@MainActor
enum Mood {
    static let fresh: Set<String> = ["citrus", "fresh", "marine", "aquatic", "green", "fresh spicy", "aromatic", "lavender", "ozonic", "mineral", "musky", "aldehydic", "fruity", "white floral"]
    static let warm: Set<String> = ["amber", "vanilla", "oud", "warm spicy", "tobacco", "leather", "sweet", "boozy", "balsamic", "smoky", "coffee", "cacao", "praline", "caramel", "incense", "almond", "patchouli", "woody"]

    /// 1 = entirely fresh, -1 = entirely warm.
    static func freshness(_ item: ShelfItem) -> Double {
        guard let f = FactsStore.shared.facts(item.id), !f.accords.isEmpty else { return 0 }
        var s = 0.0, total = 0.0
        for a in f.accords.prefix(5) {
            total += a.strength
            if fresh.contains(a.name) { s += a.strength }
            if warm.contains(a.name) { s -= a.strength }
        }
        return total > 0 ? s / total : 0
    }

    static var hour: Int { Calendar.current.component(.hour, from: .now) }
    static var isNight: Bool { !(6..<18).contains(hour) }
    static var part: String { (5..<12).contains(hour) ? "morning" : (12..<18).contains(hour) ? "afternoon" : "evening" }

    /// Measured temperature, or a seasonal guess when there's no connection.
    static var temperature: Double {
        if let t = WeatherModel.shared.reading?.temperature { return t }
        let month = Calendar.current.component(.month, from: .now)
        return (4...10).contains(month) ? 33 : 19
    }

    static var season: String {
        switch temperature { case 28...: "summer"; case 20..<28: "spring"; case 12..<20: "fall"; default: "winter" }
    }

    static var context: String {
        if let r = WeatherModel.shared.reading { return "\(Int(r.temperature.rounded()))\u{00B0} in \(r.place), \(part)" }
        return part.capitalized
    }

    /// Why a perfume suits right now, and how strongly.
    static func fit(_ item: ShelfItem) -> (score: Double, reason: String?) {
        let warmth = max(-1, min(1, (temperature - 22) / 9)) - (isNight ? 0.35 : 0)
        let fr = freshness(item)
        var score = fr * warmth
        var reason: String? = abs(fr) > 0.25 && fr * warmth > 0.12 ? (fr > 0 ? "Light enough for the heat" : "Warm enough for the cooler air") : nil
        if let f = FactsStore.shared.facts(item.id) {
            let s = f.season(season), t = f.season(isNight ? "night" : "day")
            if let s { score += (s - 50) / 60 }
            if let t { score += (t - 50) / 90 }
            if let s, s >= 60 {
                let label = season == "fall" ? "autumn" : season
                reason = "\(Int(s))% of wearers pick it for \(label)\((t ?? 0) >= 60 ? (isNight ? " and nights" : " and daytime") : "")"
            }
        }
        return (score, reason)
    }
}

struct TodaysPick: View {
    @Environment(UserStore.self) private var store
    @State private var shuffle = 0
    @State private var editPlace = false

    private var ranked: [(ShelfItem, String?)] {
        store.enjoyed.map { i -> (ShelfItem, Double, String?) in
            let f = Mood.fit(i)
            var s = f.score + Double(store.entry(i.id).rating) * 0.12
            if let last = store.wearLog[i.id]?.max(), !Calendar.current.isDateInToday(last), Date().timeIntervalSince(last) < 2 * 86400 { s -= 2 }
            if store.woreToday(i.id) { s += 10 }
            return (i, s, f.reason)
        }
        .sorted { ($0.1, $1.0.id) > ($1.1, $0.0.id) }
        .map { ($0.0, $0.2) }
    }

    var body: some View {
        let list = ranked
        if !list.isEmpty {
            let (item, reason) = list[shuffle % list.count]
            let worn = store.woreToday(item.id)
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .lastTextBaseline) {
                    Text(worn ? "Wearing today" : "Today's pick").font(Theme.display(24)).foregroundStyle(Theme.cream)
                    Spacer()
                    Button { editPlace = true } label: {
                        Text(Mood.context).font(Theme.label(13)).foregroundStyle(Theme.muted).lineLimit(1).contentTransition(.numericText())
                    }
                    .accessibilityHint("Changes the weather city")
                }
                HStack(spacing: 18) {
                    NavigationLink(value: item.route) { ItemBottle(item: item).frame(width: 96, height: 150) }
                        .buttonStyle(PressableStyle())
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.house).font(Theme.label(13)).foregroundStyle(Theme.gold).lineLimit(1)
                        Text(item.name).font(Theme.display(24)).foregroundStyle(Theme.cream).lineLimit(2)
                        if let reason { Text(reason).font(Theme.label(13)).foregroundStyle(Theme.muted) }
                        HStack(spacing: 8) {
                            Button {
                                withAnimation(Theme.bouncy) { store.toggleWoreToday(item.id) }
                            } label: {
                                Label(worn ? "Wearing it" : "Wear it", systemImage: worn ? "checkmark" : "drop")
                                    .font(Theme.label(13, .medium)).padding(.horizontal, 14).frame(height: 36)
                                    .foregroundStyle(worn ? Theme.ink : Theme.cream)
                                    .background(Capsule().fill(worn ? Theme.gold : .clear))
                                    .overlay(Capsule().strokeBorder(worn ? .clear : Theme.cream.opacity(0.2), lineWidth: 0.75))
                            }
                            if list.count > 1 {
                                Button { withAnimation(.smooth(duration: 0.35)) { shuffle += 1 } } label: {
                                    Image(systemName: "arrow.right").font(.system(size: 13)).frame(width: 36, height: 36)
                                        .foregroundStyle(Theme.cream)
                                        .overlay(Circle().strokeBorder(Theme.cream.opacity(0.2), lineWidth: 0.75))
                                }
                                .accessibilityLabel("Next suggestion")
                            }
                        }
                        .padding(.top, 4)
                    }
                    Spacer(minLength: 0)
                }
                .id(item.id)
                .transition(.opacity)
            }
            .padding(.horizontal, 20)
            .sensoryFeedback(.selection, trigger: shuffle)
            .sensoryFeedback(.success, trigger: worn)
            .task { await WeatherModel.shared.refresh() }
            .sheet(isPresented: $editPlace) {
                PlaceSheet().presentationDetents([.height(300)]).presentationCornerRadius(28)
            }
        }
    }
}

// MARK: - For you: ranked by your own taste, plus what fans of your favourites wear.

struct ForYou: View {
    @Environment(UserStore.self) private var store

    var body: some View {
        let taste = Taste.learn(from: store)
        let picks = taste.isReady ? ranked(taste) : []
        VStack(alignment: .leading, spacing: 30) {
            if !picks.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    SectionHeader(title: "For you", subtitle: "Learned from \(taste.evidence) perfumes you rated or shelved")
                    ItemShelf(items: picks.map(\.0), captions: Dictionary(uniqueKeysWithValues: picks.map { ($0.0.id, "\($0.1)% match") }))
                }
            }
            if let (source, list) = fans {
                VStack(alignment: .leading, spacing: 14) {
                    SectionHeader(title: "Fans of \(source) also like", subtitle: "From Fragrantica wearers")
                    ItemShelf(items: list)
                }
            }
        }
    }

    private func untouched(_ id: String) -> Bool {
        let e = store.entry(id)
        return e.rating == 0 && e.shelves.isEmpty
    }

    private func ranked(_ taste: Taste) -> [(ShelfItem, Int)] {
        let ids = Set(Catalog.shared.perfumes.map(\.id)).union(FactsStore.shared.all.keys)
        return ids.filter(untouched).compactMap { id -> (ShelfItem, Int)? in
            guard let i = ShelfItem(id: id, store: store), let f = FactsStore.shared.facts(id), let m = taste.match(f), m.percent >= 50 else { return nil }
            return (i, m.percent)
        }
        .sorted { ($0.1, $1.0.name) > ($1.1, $0.0.name) }
        .prefix(12).map { $0 }
    }

    /// Changes daily between the perfumes you love that have a list.
    private var fans: (String, [ShelfItem])? {
        let loved = store.data.filter { $0.value.rating >= 4 || $0.value.shelves.contains(.signature) }.map(\.key).sorted()
            .compactMap { FactsStore.shared.facts($0) }.filter { $0.alsoLike.count >= 3 }
        guard !loved.isEmpty else { return nil }
        let day = Calendar.current.ordinality(of: .day, in: .era, for: .now) ?? 0
        let f = loved[day % loved.count]
        let list = f.alsoLike.map(\.asRemote).filter { untouched($0.id) }.prefix(12).map { ShelfItem.remote($0) }
        return list.isEmpty ? nil : (f.name, list)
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
                Text("\(days.count) day\(days.count == 1 ? "" : "s") in 5 weeks").font(Theme.label(12, .semibold)).foregroundStyle(Theme.gold)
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
    let accords: [String]
    let rating: Int

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            AuraFill(colors: accords.isEmpty ? liquid : accords.prefix(3).map { Theme.color(forAccord: $0.capitalized) })
            FlaconView(liquid: liquid, title: name, subtitle: house, animated: false, allowPhoto: false, instant: true)
                .frame(height: 340)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.top, 40)
            LinearGradient(colors: [.clear, Theme.ink.opacity(0.8)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 8) {
                Text(name).font(Theme.display(42)).foregroundStyle(Theme.cream).lineLimit(2).minimumScaleFactor(0.6)
                Text(house).font(.system(size: 18)).foregroundStyle(Theme.cream.opacity(0.85))
                if !accords.isEmpty {
                    Text(accords.prefix(3).joined(separator: ", ").capitalized).font(.system(size: 15)).foregroundStyle(Theme.cream.opacity(0.68))
                }
                HStack(spacing: 6) {
                    if rating > 0 {
                        ForEach(1...5, id: \.self) { i in
                            Image(systemName: i <= rating ? "star.fill" : "star").foregroundStyle(i <= rating ? Theme.cream : Theme.muted)
                        }
                    }
                    Spacer()
                    AuraMark().frame(width: 26, height: 26)
                    Text("Aurae").font(Theme.display(20)).foregroundStyle(Theme.cream)
                }
                .font(.system(size: 16))
                .padding(.top, 14)
            }
            .padding(32)
        }
        .frame(width: 420, height: 640)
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
