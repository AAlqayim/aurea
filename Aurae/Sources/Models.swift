import Foundation

struct Accord: Codable, Hashable {
    let name: String
    let strength: Int
}

struct Perfume: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let brandId: String
    let year: Int
    let perfumerIds: [String]
    let gender: String
    let concentration: String
    let accords: [Accord]
    let top: [String]
    let heart: [String]
    let base: [String]
    let summary: String

    var allNotes: [String] { top + heart + base }
    var mainAccord: String { accords.first?.name ?? "Woody" }
}

struct Note: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let family: String
    let summary: String
}

struct Brand: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let country: String
    let founded: Int
    let summary: String
}

struct Perfumer: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let summary: String
}

enum Route: Hashable {
    case perfume(String)
    case brand(String)
    case perfumer(String)
    case note(String)
    case accord(String)
    case family(String)
    case article(String)
    case live(RemoteRef)
    case web(WebPerfume)
    case top
    case layering
    case similar(String, String)
    case liveHouse(String)
    case liveFamily(String)
    case liveNote(String)
    case compare
    case brands
    case perfumers
    case journal
}

final class Catalog {
    static let shared = Catalog()

    let perfumes: [Perfume]
    let notes: [Note]
    let brands: [Brand]
    let perfumers: [Perfumer]

    private let perfumeById: [String: Perfume]
    private let noteById: [String: Note]
    private let brandById: [String: Brand]
    private let perfumerById: [String: Perfumer]

    private struct Payload: Codable {
        let notes: [Note]
        let brands: [Brand]
        let perfumers: [Perfumer]
        let perfumes: [Perfume]
    }

    private init() {
        var payload = Payload(notes: [], brands: [], perfumers: [], perfumes: [])
        if let url = Bundle.main.url(forResource: "catalog", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(Payload.self, from: data) {
            payload = decoded
        }
        perfumes = payload.perfumes
        notes = payload.notes
        brands = payload.brands
        perfumers = payload.perfumers
        perfumeById = Dictionary(uniqueKeysWithValues: payload.perfumes.map { ($0.id, $0) })
        noteById = Dictionary(uniqueKeysWithValues: payload.notes.map { ($0.id, $0) })
        brandById = Dictionary(uniqueKeysWithValues: payload.brands.map { ($0.id, $0) })
        perfumerById = Dictionary(uniqueKeysWithValues: payload.perfumers.map { ($0.id, $0) })
    }

    func perfume(_ id: String) -> Perfume? { perfumeById[id] }
    func note(_ id: String) -> Note? { noteById[id] }
    func brand(_ id: String) -> Brand? { brandById[id] }
    func perfumer(_ id: String) -> Perfumer? { perfumerById[id] }

    func brandName(_ perfume: Perfume) -> String { brand(perfume.brandId)?.name ?? "" }

    func perfumes(brand id: String) -> [Perfume] {
        perfumes.filter { $0.brandId == id }.sorted { $0.year > $1.year }
    }

    func perfumes(perfumer id: String) -> [Perfume] {
        perfumes.filter { $0.perfumerIds.contains(id) }.sorted { $0.year > $1.year }
    }

    func perfumes(note id: String) -> [Perfume] {
        if let c = noteCache[id] { return c }
        let r = perfumes.filter { $0.allNotes.contains(id) }
        noteCache[id] = r
        return r
    }

    func perfumes(accord name: String) -> [Perfume] {
        if let c = accordCache[name] { return c }
        let r = perfumes
            .filter { p in p.accords.prefix(3).contains { $0.name == name } }
            .sorted { strength(of: name, in: $0) > strength(of: name, in: $1) }
        accordCache[name] = r
        return r
    }

    func strength(of accord: String, in perfume: Perfume) -> Int {
        perfume.accords.first { $0.name == accord }?.strength ?? 0
    }

    lazy var allAccords: [String] = {
        var counts: [String: Int] = [:]
        for p in perfumes { for a in p.accords { counts[a.name, default: 0] += 1 } }
        return counts.sorted { $0.value > $1.value }.map(\.key)
    }()

    private var accordCache: [String: [Perfume]] = [:]
    private var noteCache: [String: [Perfume]] = [:]
    private var similarCache: [String: [Perfume]] = [:]

    var noteFamilies: [String] {
        Array(Set(notes.map(\.family))).sorted()
    }

    /// Similarity: weighted accord overlap plus shared notes.
    func similar(to perfume: Perfume, limit: Int = 8) -> [Perfume] {
        if let c = similarCache[perfume.id] { return c }
        let r = computeSimilar(to: perfume, limit: limit)
        similarCache[perfume.id] = r
        return r
    }

    private func computeSimilar(to perfume: Perfume, limit: Int) -> [Perfume] {
        let mine = Dictionary(uniqueKeysWithValues: perfume.accords.map { ($0.name, Double($0.strength)) })
        let myNotes = Set(perfume.allNotes)
        let scored: [(Perfume, Double)] = perfumes.compactMap { other in
            guard other.id != perfume.id else { return nil }
            var dot = 0.0
            for a in other.accords { dot += (mine[a.name] ?? 0) * Double(a.strength) }
            let normA = sqrt(mine.values.reduce(0) { $0 + $1 * $1 })
            let normB = sqrt(other.accords.reduce(0.0) { $0 + Double($1.strength * $1.strength) })
            let cos = (normA > 0 && normB > 0) ? dot / (normA * normB) : 0
            let otherNotes = Set(other.allNotes)
            let union = myNotes.union(otherNotes).count
            let jaccard = union > 0 ? Double(myNotes.intersection(otherNotes).count) / Double(union) : 0
            return (other, cos * 0.7 + jaccard * 0.3)
        }
        return scored.sorted { $0.1 > $1.1 }.prefix(limit).map(\.0)
    }

    /// Stable "trending" order that rotates daily.
    lazy var trending: [Perfume] = {
        let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        return perfumes.sorted { stableHash($0.id, salt: day) < stableHash($1.id, salt: day) }
    }()

    private func stableHash(_ s: String, salt: Int) -> UInt64 {
        var h: UInt64 = 1469598103934665603 &+ UInt64(salt)
        for b in s.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return h
    }
}

extension String {
    var stableSeed: UInt64 {
        var h: UInt64 = 1469598103934665603
        for b in utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return h
    }
}
