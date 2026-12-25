import Foundation
import Observation

enum Shelf: String, Codable, CaseIterable, Identifiable {
    case have, had, want, signature
    var id: String { rawValue }
    var title: String {
        switch self {
        case .have: "I have it"
        case .had: "I had it"
        case .want: "I want it"
        case .signature: "Signature"
        }
    }
    var short: String {
        switch self {
        case .have: "Have"
        case .had: "Had"
        case .want: "Want"
        case .signature: "Signature"
        }
    }
    var symbol: String {
        switch self {
        case .have: "checkmark.seal.fill"
        case .had: "clock.arrow.circlepath"
        case .want: "heart.fill"
        case .signature: "crown.fill"
        }
    }
}

enum VoteKind: String, Codable, CaseIterable, Identifiable {
    case longevity, sillage, gender, value
    var id: String { rawValue }
    var title: String {
        switch self {
        case .longevity: "Longevity"
        case .sillage: "Sillage"
        case .gender: "Gender"
        case .value: "Price value"
        }
    }
    var symbol: String {
        switch self {
        case .longevity: "hourglass"
        case .sillage: "wind"
        case .gender: "person.2.fill"
        case .value: "tag.fill"
        }
    }
    var options: [String] {
        switch self {
        case .longevity: ["Very weak", "Weak", "Moderate", "Long lasting", "Eternal"]
        case .sillage: ["Intimate", "Moderate", "Strong", "Enormous"]
        case .gender: ["Female", "More female", "Unisex", "More male", "Male"]
        case .value: ["Way overpriced", "Overpriced", "OK", "Good value", "Great value"]
        }
    }
}

enum WearTime: String, Codable, CaseIterable, Identifiable {
    case winter, spring, summer, fall, day, night
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var symbol: String {
        switch self {
        case .winter: "snowflake"
        case .spring: "leaf.fill"
        case .summer: "sun.max.fill"
        case .fall: "wind.snow"
        case .day: "sun.horizon.fill"
        case .night: "moon.stars.fill"
        }
    }
}

struct Review: Codable, Identifiable, Hashable {
    var id = UUID()
    var perfumeId: String
    var rating: Int
    var title: String
    var body: String
    var date: Date = .now
}

/// Minimal record of a live (Scento) perfume so it can sit on shelves offline.
struct RemoteRef: Codable, Hashable, Identifiable {
    var slug: String
    var name: String
    var house: String
    var family: String
    var id: String { "scento:" + slug }
}

/// Something on a shelf: either a bundled perfume or a live one.
enum ShelfItem: Identifiable, Hashable {
    case local(Perfume)
    case remote(RemoteRef)
    var id: String {
        switch self {
        case .local(let p): p.id
        case .remote(let r): r.id
        }
    }
    var name: String {
        switch self {
        case .local(let p): p.name
        case .remote(let r): r.name
        }
    }
}

struct PerfumeUserData: Codable, Hashable {
    var shelves: Set<Shelf> = []
    /// 0 = not rated, otherwise 0.5 to 5 in half stars.
    var rating: Double = 0
    var votes: [VoteKind: Int] = [:]
    var wear: Set<WearTime> = []
    /// True when the bottle you own is a copy. Optional so older saves still open.
    var copy: Bool?
}

@Observable
final class UserStore {
    private(set) var data: [String: PerfumeUserData] = [:]
    private(set) var reviews: [Review] = []
    private(set) var recent: [String] = []
    private(set) var remote: [String: RemoteRef] = [:]
    private(set) var wearLog: [String: [Date]] = [:]
    private(set) var searches: [String] = []
    var compare: [String] = []

    private struct Snapshot: Codable {
        var data: [String: PerfumeUserData]
        var reviews: [Review]
        var recent: [String]
        var compare: [String]
        var remote: [String: RemoteRef]?
        var wearLog: [String: [Date]]?
        var searches: [String]?
    }

    private let url: URL = {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("aurae-user.json")
    }()

    init() {
        if Demo.isOn { return }
        if let raw = try? Data(contentsOf: url),
           let snap = try? JSONDecoder().decode(Snapshot.self, from: raw) {
            data = snap.data
            reviews = snap.reviews
            recent = snap.recent
            compare = snap.compare
            remote = (snap.remote ?? [:]).mapValues { r in
                var r = r
                r.name = Normal.title(r.name)
                r.house = Normal.title(r.house)
                return r
            }
            wearLog = snap.wearLog ?? [:]
            searches = snap.searches ?? []
        }
    }

    // MARK: Backup

    func backup() -> Data? {
        let snap = Snapshot(data: data, reviews: reviews, recent: recent, compare: compare, remote: remote, wearLog: wearLog, searches: searches)
        return try? JSONEncoder().encode(snap)
    }

    /// Replaces everything with a backup file. Returns the number of perfumes in it, or nil if the file isn't one.
    func restore(_ raw: Data) -> Int? {
        guard let s = try? JSONDecoder().decode(Snapshot.self, from: raw) else { return nil }
        data = s.data; reviews = s.reviews; recent = s.recent; compare = s.compare
        remote = s.remote ?? [:]; wearLog = s.wearLog ?? [:]; searches = s.searches ?? []
        save()
        return s.data.filter { !$0.value.shelves.isEmpty || $0.value.rating > 0 }.count
    }

    private func save() {
        guard !Demo.isOn else { return }
        let snap = Snapshot(data: data, reviews: reviews, recent: recent, compare: compare, remote: remote, wearLog: wearLog, searches: searches)
        if let raw = try? JSONEncoder().encode(snap) {
            try? raw.write(to: url, options: .atomic)
        }
    }

    func entry(_ id: String) -> PerfumeUserData { data[id] ?? PerfumeUserData() }

    func isOn(_ shelf: Shelf, _ id: String) -> Bool { entry(id).shelves.contains(shelf) }

    func toggle(_ shelf: Shelf, _ id: String) {
        var e = entry(id)
        if e.shelves.contains(shelf) {
            e.shelves.remove(shelf)
        } else {
            e.shelves.insert(shelf)
            // Have and had are mutually exclusive; signature implies have.
            if shelf == .have { e.shelves.remove(.had) }
            if shelf == .had { e.shelves.remove(.have); e.shelves.remove(.signature) }
            if shelf == .signature { e.shelves.insert(.have); e.shelves.remove(.had) }
        }
        data[id] = e
        save()
    }

    /// Remember a live perfume so shelves and reviews can show it later.
    func rename(_ id: String, to name: String) {
        guard var r = remote[id], r.name != name else { return }
        r.name = name
        remote[id] = r
        save()
    }

    func register(_ ref: RemoteRef) {
        if remote[ref.id] != ref {
            remote[ref.id] = ref
            save()
        }
    }

    func remoteRef(_ id: String) -> RemoteRef? { remote[id] }

    func displayName(_ id: String) -> (name: String, house: String) {
        if let p = Catalog.shared.perfume(id) { return (p.name, Catalog.shared.brandName(p)) }
        if let r = remote[id] { return (r.name, r.house) }
        return ("Unknown", "")
    }

    func items(on shelf: Shelf) -> [ShelfItem] {
        data.filter { $0.value.shelves.contains(shelf) }
            .compactMap { key, _ -> ShelfItem? in
                if let p = Catalog.shared.perfume(key) { return .local(p) }
                if let r = remote[key] { return .remote(r) }
                return nil
            }
            .sorted { $0.name < $1.name }
    }

    func perfumes(on shelf: Shelf) -> [Perfume] {
        data.filter { $0.value.shelves.contains(shelf) }
            .compactMap { Catalog.shared.perfume($0.key) }
            .sorted { $0.name < $1.name }
    }

    /// Tapping the rating a perfume already has clears it; sliding just sets it.
    func setRating(_ value: Double, _ id: String, toggles: Bool = true) {
        var e = entry(id)
        if !toggles, e.rating == value { return }
        e.rating = (e.rating == value) ? 0 : value
        data[id] = e
        save()
    }

    func isCopy(_ id: String) -> Bool { entry(id).copy == true }
    func setCopy(_ on: Bool, _ id: String) {
        var e = entry(id)
        guard (e.copy == true) != on else { return }
        e.copy = on
        data[id] = e
        save()
    }

    func vote(_ kind: VoteKind, _ option: Int, _ id: String) {
        var e = entry(id)
        if e.votes[kind] == option { e.votes[kind] = nil } else { e.votes[kind] = option }
        data[id] = e
        save()
    }

    func toggleWear(_ time: WearTime, _ id: String) {
        var e = entry(id)
        if e.wear.contains(time) { e.wear.remove(time) } else { e.wear.insert(time) }
        data[id] = e
        save()
    }

    func reviews(for id: String) -> [Review] {
        reviews.filter { $0.perfumeId == id }.sorted { $0.date > $1.date }
    }

    func add(_ review: Review) {
        reviews.removeAll { $0.id == review.id }
        reviews.append(review)
        if review.rating > 0 {
            var e = entry(review.perfumeId)
            e.rating = Double(review.rating)
            data[review.perfumeId] = e
        }
        save()
    }

    func delete(_ review: Review) {
        reviews.removeAll { $0.id == review.id }
        save()
    }

    func viewed(_ id: String) {
        recent.removeAll { $0 == id }
        recent.insert(id, at: 0)
        if recent.count > 15 { recent = Array(recent.prefix(15)) }
        save()
    }

    func toggleCompare(_ id: String) {
        if let i = compare.firstIndex(of: id) {
            compare.remove(at: i)
        } else {
            compare.append(id)
            if compare.count > 3 { compare.removeFirst() }
        }
        save()
    }

    func clearCompare() {
        compare = []
        save()
    }

    // MARK: Wear log

    func woreToday(_ id: String) -> Bool {
        wearLog[id]?.contains { Calendar.current.isDateInToday($0) } ?? false
    }

    func toggleWoreToday(_ id: String) {
        var dates = wearLog[id] ?? []
        if let i = dates.firstIndex(where: { Calendar.current.isDateInToday($0) }) {
            dates.remove(at: i)
        } else {
            dates.append(.now)
        }
        wearLog[id] = dates.isEmpty ? nil : dates
        save()
    }

    func wearCount(_ id: String) -> Int { wearLog[id]?.count ?? 0 }

    /// Days in the last `days` on which anything was worn.
    func wornDays(last days: Int) -> Set<Date> {
        let cal = Calendar.current
        let start = cal.date(byAdding: .day, value: -days, to: cal.startOfDay(for: .now)) ?? .now
        return Set(wearLog.values.flatMap { $0 }.filter { $0 >= start }.map { cal.startOfDay(for: $0) })
    }

    var mostWorn: [(String, Int)] {
        wearLog.map { ($0.key, $0.value.count) }.sorted { $0.1 > $1.1 }
    }

    // MARK: Recent searches

    func remember(search q: String) {
        let t = q.trimmingCharacters(in: .whitespaces)
        guard t.count >= 2 else { return }
        searches.removeAll { $0.caseInsensitiveCompare(t) == .orderedSame }
        searches.insert(t, at: 0)
        if searches.count > 8 { searches = Array(searches.prefix(8)) }
        save()
    }

    func clearSearches() {
        searches = []
        save()
    }

    var ratedCount: Int { data.values.filter { $0.rating > 0 }.count }

    /// Accords weighted across the user's owned shelf, for the collection "scent profile".
    func scentProfile() -> [(String, Double)] {
        let owned = perfumes(on: .have) + perfumes(on: .signature)
        guard !owned.isEmpty else { return [] }
        var totals: [String: Double] = [:]
        for p in Set(owned) { for a in p.accords { totals[a.name, default: 0] += Double(a.strength) } }
        let maxV = totals.values.max() ?? 1
        return totals.map { ($0.key, $0.value / maxV) }.sorted { $0.1 > $1.1 }.prefix(6).map { $0 }
    }
}
