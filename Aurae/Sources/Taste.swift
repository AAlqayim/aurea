import SwiftUI

// MARK: - Scent facts: what Aurae remembers about every perfume you open or own

struct ScentFacts: Codable, Hashable {
    var name: String
    var house: String
    var accords: [Weighted] = []          // lower-cased names, strength 0...100
    var top: [String] = []
    var heart: [String] = []
    var base: [String] = []
    var year: Int?
    var audience: String?
    var seasons: [Weighted] = []          // winter, spring, summer, fall, day, night (0...100)
    var fragrantica: Double?              // out of 5
    var parfumo: Double?                  // out of 10
    var longevity: Double?                // out of 10
    var sillage: Double?                  // out of 10
    var alsoLike: [WebPerfume] = []

    var notes: [String] { top + heart + base }
    var isUseful: Bool { !accords.isEmpty || !notes.isEmpty }
    func season(_ n: String) -> Double? { seasons.first { $0.name == n }?.strength }
}

@MainActor
@Observable
final class FactsStore {
    static let shared = FactsStore()
    private(set) var all: [String: ScentFacts] = [:]
    private(set) var catchingUp = false
    private var attempted = Set<String>()

    private let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("aurae-facts.json")

    private init() {
        if let d = try? Data(contentsOf: url), let v = try? JSONDecoder().decode([String: ScentFacts].self, from: d) { all = v }
    }

    private func save() {
        guard !Demo.isOn, let d = try? JSONEncoder().encode(all) else { return }
        try? d.write(to: url, options: .atomic)
    }

    /// Facts for any perfume. Built-in perfumes always have accords and notes, even before their page is opened.
    func facts(_ id: String) -> ScentFacts? {
        guard let p = Catalog.shared.perfume(id) else { return all[id] }
        func names(_ ids: [String]) -> [String] { ids.compactMap { Catalog.shared.note($0)?.name } }
        var f = all[id] ?? ScentFacts(name: p.name, house: Catalog.shared.brandName(p))
        f.accords = p.accords.map { Weighted(name: $0.name.lowercased(), strength: Double($0.strength)) }
        f.top = names(p.top); f.heart = names(p.heart); f.base = names(p.base)
        f.year = p.year
        f.audience = p.gender
        return f
    }

    func set(_ f: ScentFacts, for id: String) {
        guard all[id] != f else { return }
        all[id] = f
        save()
    }

    /// Merges whatever a perfume page has loaded so far.
    func record(_ id: String, name: String, house: String, from m: CommunityModel) {
        var f = all[id] ?? ScentFacts(name: name, house: house)
        f.name = m.properName ?? name
        f.house = house
        if case .ready(let d) = m.fragrantica { Self.merge(d, into: &f) }
        if case .ready(let d) = m.parfumo { Self.merge(d, into: &f) }
        set(f, for: id)
    }

    static func merge(_ d: FragranticaData, into f: inout ScentFacts) {
        if !d.accords.isEmpty { f.accords = d.accords.map { Weighted(name: $0.name.lowercased(), strength: $0.strength) } }
        if !(d.top + d.heart + d.base).isEmpty { f.top = d.top; f.heart = d.heart; f.base = d.base }
        if !d.seasons.isEmpty { f.seasons = d.seasons }
        if !d.alsoLike.isEmpty { f.alsoLike = d.alsoLike }
        f.year = d.year ?? f.year
        f.audience = d.audience ?? f.audience
        f.fragrantica = d.rating ?? f.fragrantica
    }

    static func merge(_ d: ParfumoData, into f: inout ScentFacts) {
        if f.accords.isEmpty {
            f.accords = d.accords.enumerated().map { Weighted(name: $1.lowercased(), strength: max(30, 100 - Double($0) * 14)) }
        }
        if f.notes.isEmpty { f.top = d.top; f.heart = d.heart; f.base = d.base }
        f.year = f.year ?? d.year
        f.parfumo = d.overall?.value ?? f.parfumo
        f.longevity = d.scores.first { $0.label == "Longevity" }?.value ?? f.longevity
        f.sillage = d.scores.first { $0.label == "Sillage" }?.value ?? f.sillage
    }

    /// Quietly fills in perfumes that were shelved or rated before Aurae kept facts. Never opens the browser.
    func catchUp(_ store: UserStore, only ids: [String]? = nil) async {
        guard !catchingUp, ids != nil || !Demo.isOn else { return }
        let candidates = ids ?? store.data.filter { !$0.value.shelves.isEmpty || $0.value.rating > 0 }.map(\.key)
        let missing = candidates
            .filter { !attempted.contains($0) && (all[$0]?.fragrantica == nil && all[$0]?.parfumo == nil) }
            .prefix(15)
        guard !missing.isEmpty else { return }
        catchingUp = true
        defer { catchingUp = false }
        for id in missing {
            if Task.isCancelled { return }
            attempted.insert(id)
            guard let ref = store.remoteRef(id) ?? Catalog.shared.perfume(id).map({
                RemoteRef(slug: "", name: $0.name, house: Catalog.shared.brandName($0), family: "") }) else { continue }
            await Background.$quiet.withValue(true) {
                var f = all[id] ?? ScentFacts(name: ref.name, house: ref.house)
                let links = await CommunityService.shared.links(name: ref.name, house: ref.house)
                let key = ref.slug.hasPrefix("web:") ? String(ref.slug.dropFirst(4)) : ""
                let fUrl = key.contains("fragrantica.com") ? key : links.fragrantica
                let pUrl = key.contains("parfumo.com") ? key : links.parfumo
                if let u = fUrl, let d = try? await CommunityService.shared.fragrantica(u) { Self.merge(d, into: &f) }
                if let u = pUrl, let d = try? await CommunityService.shared.parfumo(u) { Self.merge(d, into: &f) }
                if f.isUseful { set(f, for: id) }
            }
            try? await Task.sleep(for: .milliseconds(600))
        }
    }
}

// MARK: - Taste: learned from your stars and shelves, on this phone only

struct Taste {
    /// Accord and note preferences, scaled so the strongest is 1 (likes) or -1 (dislikes).
    var accords: [String: Double] = [:]
    var notes: [String: Double] = [:]
    /// How many perfumes it was learned from.
    var evidence = 0
    fileprivate var samples: [Sample] = []

    /// One of your perfumes: how much you like it (-1...1), how much it counts, and how it smells.
    fileprivate struct Sample { let name: String; let stars: Double; let liking: Double; let counts: Double; let smell: Smell }

    static let needed = 3
    var isReady: Bool { evidence >= Self.needed }

    struct Match {
        let percent: Int
        let likes: [String]
        let doubts: [String]
        /// The perfume of yours that says most about this one.
        let because: String?
        var words: String {
            switch percent {
            case 80...: "Very much your taste"
            case 65..<80: "Likely to suit you"
            case 45..<65: "Could go either way"
            default: "Not your usual style"
            }
        }
    }

    /// How much you like it, and how much that opinion counts. Stars always outweigh owning something without rating it;
    /// a middling rating says little, a clear one says a lot.
    static func opinion(_ e: PerfumeUserData) -> (liking: Double, counts: Double)? {
        if e.rating > 0 {
            let likings = [-1, -1, -0.8, -0.55, -0.28, 0.05, 0.38, 0.7, 0.88, 1], counts = [1, 1, 1, 0.9, 0.7, 0.4, 0.7, 1, 1.1, 1.25]
            let i = min(9, max(0, Int((e.rating * 2).rounded()) - 1))
            return (likings[i], counts[i])
        }
        if e.shelves.contains(.signature) { return (0.85, 1) }
        if e.shelves.contains(.have) { return (0.35, 0.45) }
        if e.shelves.contains(.want) { return (0.3, 0.3) }
        return nil
    }

    /// A smell as a set of directions. Things most perfumes share, like "woody", count for less than what sets one apart.
    struct Smell {
        var accords: [String: Double] = [:]
        var notes: [String: Double] = [:]

        @MainActor private static let rarity: (accords: [String: Double], notes: [String: Double], total: Double) = {
            var a: [String: Double] = [:], n: [String: Double] = [:], total = 0.0
            for p in Catalog.shared.perfumes {
                guard let f = FactsStore.shared.facts(p.id) else { continue }
                total += 1
                for x in Set(f.accords.prefix(8).map(\.name)) { a[x, default: 0] += 1 }
                for x in Set(f.notes.map { $0.lowercased() }) { n[x, default: 0] += 1 }
            }
            return (a, n, max(1, total))
        }()

        @MainActor init(_ f: ScentFacts) {
            let r = Self.rarity
            for a in f.accords.prefix(8) { accords[a.name] = a.strength * log(1 + r.total / (r.accords[a.name] ?? 1)) }
            for n in Set(f.notes.map({ $0.lowercased() })) { notes[n] = log(1 + r.total / (r.notes[n] ?? 1)) }
        }

        private static func alike(_ a: [String: Double], _ b: [String: Double]) -> Double? {
            guard !a.isEmpty, !b.isEmpty else { return nil }
            let dot = a.reduce(0) { $0 + $1.value * (b[$1.key] ?? 0) }
            let size = sqrt(a.values.reduce(0) { $0 + $1 * $1 } * b.values.reduce(0) { $0 + $1 * $1 })
            return size > 0 ? dot / size : 0
        }
        /// 0 = nothing in common, 1 = the same.
        func likeness(to o: Smell) -> Double {
            switch (Self.alike(accords, o.accords), Self.alike(notes, o.notes)) {
            case let (a?, n?): a * 0.7 + n * 0.3
            case let (a?, nil): a
            case let (nil, n?): n
            default: 0
            }
        }
    }

    @MainActor
    static func learn(from store: UserStore, excluding: String? = nil) -> Taste {
        var t = Taste()
        var sums: (a: [String: Double], n: [String: Double]) = ([:], [:]), weights = sums
        for (id, e) in store.data where id != excluding {
            guard var o = opinion(e), let f = FactsStore.shared.facts(id), f.isUseful else { continue }
            if e.copy == true { o.counts *= 0.7 }      // a copy only roughly smells like the notes listed
            t.evidence += 1
            t.samples.append(Sample(name: f.name, stars: e.rating, liking: o.liking, counts: o.counts, smell: Smell(f)))
            for a in f.accords.prefix(8) {
                sums.a[a.name, default: 0] += o.liking * o.counts * a.strength / 100
                weights.a[a.name, default: 0] += o.counts * a.strength / 100
            }
            for n in Set(f.notes.map({ $0.lowercased() })) { sums.n[n, default: 0] += o.liking * o.counts; weights.n[n, default: 0] += o.counts }
        }
        // An average, so owning many woody perfumes doesn't by itself make woody a favourite; one perfume alone proves little.
        func settle(_ s: [String: Double], _ w: [String: Double]) -> [String: Double] {
            let v = s.reduce(into: [String: Double]()) { $0[$1.key] = $1.value / ((w[$1.key] ?? 0) + 0.8) }
            let m = v.values.map(abs).max() ?? 0
            return m > 0 ? v.mapValues { $0 / m } : v
        }
        t.accords = settle(sums.a, weights.a)
        t.notes = settle(sums.n, weights.n)
        return t
    }

    /// What you'd likely think of it: your opinions of the perfumes that smell most like it, the closest counting far more than the rest.
    /// A low rating therefore pulls down its lookalikes and leaves everything else alone.
    @MainActor
    func match(_ f: ScentFacts) -> Match? {
        guard isReady, f.isUseful else { return nil }
        let smell = Smell(f)
        var sum = 0.0, total = 0.07
        var closest: (sample: Sample, pull: Double, likeness: Double)?
        for s in samples {
            let near = s.smell.likeness(to: smell), pull = s.counts * pow(near, 2.5)
            sum += s.liking * pull; total += pull
            if pull > (closest?.pull ?? 0) { closest = (s, pull, near) }
        }
        let percent = Int((50 + 47 * sum / total).rounded())
        let ranked = f.accords.prefix(8).map { ($0.name, (accords[$0.name] ?? 0) * $0.strength) }.sorted { $0.1 > $1.1 }
        let noteLikes = f.notes.filter { (notes[$0.lowercased()] ?? 0) > 0.6 }.map { $0.lowercased() }
        let likes = ranked.filter { $0.1 > 25 }.map(\.0) + noteLikes
        var because: String?
        if let c = closest, c.likeness > 0.3 {
            because = c.sample.stars > 0 ? "Close to \(c.sample.name), which you gave \(c.sample.stars.stars) star\(c.sample.stars == 1 ? "" : "s")" : "Close to \(c.sample.name) on your shelf"
        }
        return Match(percent: max(3, min(97, percent)),
                     likes: percent < 45 ? [] : Array(NSOrderedSet(array: likes)).compactMap { $0 as? String }.prefix(3).map { $0 },
                     doubts: ranked.reversed().filter { $0.1 < -12 }.prefix(2).map(\.0), because: because)
    }

    var favouriteNotes: [String] { notes.filter { $0.value > 0.25 }.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(10).map(\.key) }
    var avoided: [String] { accords.filter { $0.value < -0.2 }.sorted { $0.value < $1.value }.prefix(4).map(\.key) }
    var topAccords: [(String, Double)] { accords.filter { $0.value > 0.05 }.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(7).map { ($0.key, $0.value) } }
}

/// "Your taste" line on every perfume page.
struct TasteMatchCard: View {
    let id: String
    @Environment(UserStore.self) private var store

    var body: some View {
        let taste = Taste.learn(from: store, excluding: id)
        let facts = FactsStore.shared.facts(id)
        Group {
            if let facts, let m = taste.match(facts) {
                HStack(alignment: .center, spacing: 16) {
                    ZStack {
                        Circle().stroke(Theme.surfaceHigh, lineWidth: 3)
                        Circle().trim(from: 0, to: Double(m.percent) / 100)
                            .stroke(Theme.gold, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text("\(m.percent)%").font(Theme.mono(15)).foregroundStyle(Theme.cream).contentTransition(.numericText())
                    }
                    .frame(width: 58, height: 58)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(m.words).font(Theme.display(19)).foregroundStyle(Theme.cream)
                        if !m.likes.isEmpty {
                            Text("You tend to like \(m.likes.formatted(.list(type: .and)))").font(Theme.label(13)).foregroundStyle(Theme.muted)
                        }
                        if let b = m.because { Text(b).font(Theme.label(13)).foregroundStyle(Theme.muted) }
                        else if !m.doubts.isEmpty {
                            Text("Less so \(m.doubts.formatted(.list(type: .and)))").font(Theme.label(13)).foregroundStyle(Theme.muted)
                        }
                    }
                    Spacer(minLength: 0)
                }
            } else if !taste.isReady {
                HStack(spacing: 14) {
                    Image(systemName: "circle.dotted").font(.system(size: 24, weight: .light)).foregroundStyle(Theme.gold)
                    Text("Rate or shelve \(Taste.needed - taste.evidence) more perfume\(Taste.needed - taste.evidence == 1 ? "" : "s") and Aurae will tell you how well each one fits your taste.")
                        .font(Theme.label(13)).foregroundStyle(Theme.muted)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.vertical, 14)
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 0.5) }
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 0.5) }
        .animation(.smooth(duration: 0.6), value: facts)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Layering: pairs from your own shelf

struct LayerPair: Identifiable {
    let under: ShelfItem
    let over: ShelfItem
    let shared: [String]
    let adds: [String]
    let score: Double
    var id: String { under.id + "+" + over.id }
}

@MainActor
enum Layering {
    /// Contrasts that usually work: a dense base lifted by something brighter.
    private static let good: [(String, String)] = [
        ("vanilla", "citrus"), ("vanilla", "woody"), ("vanilla", "smoky"), ("vanilla", "tobacco"), ("vanilla", "coffee"), ("vanilla", "fruity"),
        ("oud", "rose"), ("oud", "floral"), ("amber", "citrus"), ("amber", "rose"), ("amber", "woody"), ("leather", "iris"), ("leather", "fruity"),
        ("musky", "floral"), ("musky", "white floral"), ("musky", "citrus"), ("musky", "rose"), ("woody", "citrus"), ("woody", "rose"),
        ("woody", "aromatic"), ("sweet", "woody"), ("sweet", "warm spicy"), ("patchouli", "rose"), ("marine", "woody"), ("green", "musky")]
    private static let dense: Set<String> = ["oud", "amber", "leather", "smoky", "tobacco", "vanilla", "balsamic", "patchouli", "sweet", "boozy", "incense", "warm spicy", "coffee", "cacao", "caramel"]

    private static func density(_ f: ScentFacts) -> Double {
        let t = f.accords.prefix(6)
        let all = t.reduce(0) { $0 + $1.strength }
        return all > 0 ? t.filter { dense.contains($0.name) }.reduce(0) { $0 + $1.strength } / all : 0
    }

    static func pairs(_ items: [ShelfItem], limit: Int = 8) -> [LayerPair] {
        let known = items.compactMap { i in FactsStore.shared.facts(i.id).flatMap { $0.accords.isEmpty ? nil : (i, $0) } }
        var out: [LayerPair] = []
        for a in known.indices {
            for b in known.indices where b > a {
                let (ia, fa) = known[a], (ib, fb) = known[b]
                let aTop = fa.accords.prefix(4).map(\.name), bTop = fb.accords.prefix(4).map(\.name)
                let shared = Set(fa.notes.map { $0.lowercased() }).intersection(fb.notes.map { $0.lowercased() })
                let hits = good.filter { (aTop.contains($0.0) && bTop.contains($0.1)) || (aTop.contains($0.1) && bTop.contains($0.0)) }.count
                let overlap = Set(aTop).intersection(bTop).count
                let da = density(fa), db = density(fb)
                var score = Double(min(shared.count, 4)) * 0.6 + Double(min(hits, 3)) * 1.0 + abs(da - db) * 1.5
                if overlap >= 3 { score -= 2 }                      // nearly the same scent twice
                if da > 0.6 && db > 0.6 { score -= 2 }              // two heavy scents fight
                guard score >= 1.4 else { continue }
                let (u, o, ft, uTop) = da >= db ? (ia, ib, bTop, aTop) : (ib, ia, aTop, bTop)
                out.append(LayerPair(under: u, over: o, shared: shared.sorted().prefix(3).map { $0 },
                                     adds: ft.filter { !uTop.contains($0) }.prefix(2).map { $0 }, score: score))
            }
        }
        // Keep it varied: no perfume in more than three suggestions.
        var used: [String: Int] = [:]
        return out.sorted { ($0.score, $1.id) > ($1.score, $0.id) }.filter { p in
            guard used[p.under.id, default: 0] < 3, used[p.over.id, default: 0] < 3 else { return false }
            used[p.under.id, default: 0] += 1; used[p.over.id, default: 0] += 1
            return true
        }.prefix(limit).map { $0 }
    }
}

struct LayeringView: View {
    @Environment(UserStore.self) private var store
    var body: some View {
        let owned = store.enjoyed
        let pairs = Layering.pairs(owned)
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Layering").font(Theme.display(36)).foregroundStyle(Theme.cream)
                    Text("Pairs from your shelf that share notes and add contrast. Spray the first, let it dry, then the second.")
                        .font(Theme.label(14)).foregroundStyle(Theme.muted)
                }
                if pairs.isEmpty {
                    EmptyState(symbol: "square.2.layers.3d", title: owned.count < 2 ? "Add two perfumes" : "No clear pairs yet",
                               message: owned.count < 2 ? "Mark perfumes as \"Have\" and Aurae will suggest which to wear together."
                                                        : "Your shelf is quite similar in style. Something lighter or fresher would open up more combinations.")
                }
                ForEach(pairs) { p in
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .top, spacing: 12) {
                            side(p.under, step: "First")
                            Image(systemName: "plus").font(.system(size: 14, weight: .light)).foregroundStyle(Theme.muted).padding(.top, 62)
                            side(p.over, step: "Then")
                        }
                        Text(reason(p)).font(Theme.label(13)).foregroundStyle(Theme.cream.opacity(0.8))
                    }
                    .padding(.bottom, 18)
                    .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 0.5) }
                }
                if !pairs.isEmpty {
                    Text("Suggestions follow general pairing habits, not a rule. Try one spray of each first.")
                        .font(Theme.label(12)).foregroundStyle(Theme.muted)
                }
                TabBarSpacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
        }
        .background(AmbientBackground())
        .navigationBarTitleDisplayMode(.inline)
    }

    private func reason(_ p: LayerPair) -> String {
        var s: [String] = []
        if !p.shared.isEmpty { s.append("Both have \(p.shared.formatted(.list(type: .and))).") }
        if !p.adds.isEmpty { s.append("\(p.over.name) adds a \(p.adds.formatted(.list(type: .and))) side.") }
        return s.joined(separator: " ")
    }

    private func side(_ i: ShelfItem, step: String) -> some View {
        NavigationLink(value: i.route) {
            VStack(spacing: 6) {
                Text(step).font(Theme.eyebrow).foregroundStyle(Theme.muted)
                ItemBottle(item: i).frame(height: 104)
                Text(i.name).font(Theme.label(15, .medium)).foregroundStyle(Theme.cream).lineLimit(2).multilineTextAlignment(.center)
                Text(i.house).font(Theme.label(12)).foregroundStyle(Theme.muted).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(PressableStyle())
    }
}

// MARK: - Shelf item helpers

extension ShelfItem {
    init?(id: String, store: UserStore) {
        if let p = Catalog.shared.perfume(id) { self = .local(p) }
        else if let r = store.remoteRef(id) { self = .remote(r) }
        else { return nil }
    }
    var house: String {
        switch self {
        case .local(let p): Catalog.shared.brandName(p)
        case .remote(let r): r.house
        }
    }
    var route: Route {
        switch self {
        case .local(let p): .perfume(p.id)
        case .remote(let r): .live(r)
        }
    }
}

extension UserStore {
    /// Owned perfumes, leaving out the ones rated two and a half stars or less.
    var enjoyed: [ShelfItem] { owned.filter { let r = entry($0.id).rating; return r == 0 || r > 2.5 } }

    var owned: [ShelfItem] {
        var seen = Set<String>()
        return (items(on: .signature) + items(on: .have)).filter { seen.insert($0.id).inserted }
    }
}

struct ItemBottle: View {
    let item: ShelfItem
    var animated = false
    var body: some View {
        switch item {
        case .local(let p): BottleView(perfume: p, animated: animated)
        case .remote(let r): LiveBottle(name: r.name, house: r.house, family: r.family, animated: animated)
        }
    }
}

/// Horizontal strip that takes built-in and web perfumes alike.
struct ItemShelf: View {
    let items: [ShelfItem]
    var captions: [String: String] = [:]
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 14) {
                ForEach(items) { i in
                    VStack(alignment: .leading, spacing: 6) {
                        switch i {
                        case .local(let p): PerfumeCard(perfume: p)
                        case .remote(let r): LiveCard(ref: r)
                        }
                        if let c = captions[i.id] {
                            Text(c).font(Theme.label(12)).foregroundStyle(Theme.gold).padding(.leading, 4)
                        }
                    }
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal, 20)
        }
        .scrollTargetBehavior(.viewAligned)
    }
}
