import Foundation

// Live data from the free, keyless Scento Perfume API (https://www.scento.com/developers/perfume-api).
// Responses are cached in memory and on disk via URLCache, and Scento is credited on every screen that uses it.

struct ScentoLink: Decodable, Hashable {
    let label: String
    let url: URL
}

struct Folio<D: Decodable>: Decodable {
    let lede: String?
    let detail: D
    let scento_page: ScentoLink?
    let continuation: String?
}

/// A perfume reference as it appears in lists (search, neighbours, matches, house signatures).
struct ScentoRef: Decodable, Hashable, Identifiable {
    let name: String
    let house: String?
    let family: String?
    let page: String?
    let kind: String?
    let shared: [String]?
    let difference: String?
    let tier: String?
    let tier_hits: [String: String]?

    var id: String { slug + "|" + (house ?? "") }

    /// Path segment for /perfumes/{perfume}. Uses the page slug when present, otherwise the name.
    var slug: String {
        if let page, let url = URL(string: page) {
            let parts = url.pathComponents.filter { $0 != "/" }
            if parts.count >= 2, ["perfumes", "brand", "note"].contains(parts[0]) { return parts[1] }
        }
        return name
    }

    var asRemote: RemoteRef { RemoteRef(slug: slug, name: name, house: house ?? "", family: family ?? "") }
}

/// Accepts a number or a numeric string (or null) from the API.
struct LooseInt: Decodable, Hashable {
    let value: Int?
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { value = nil }
        else if let i = try? c.decode(Int.self) { value = i }
        else if let s = try? c.decode(String.self) { value = Int(s.prefix(4)) }
        else { value = nil }
    }
}

struct ScentoPerfume: Decodable, Hashable {
    struct Pyramid: Decodable, Hashable {
        let top: [String]?
        let heart: [String]?
        let base: [String]?
    }
    struct Wears: Decodable, Hashable {
        let seasons: [String]?
        let hours: [String]?
    }
    let name: String?
    let house: String?
    let yearRaw: LooseInt?
    let perfumerRaw: [String]?
    let perfumerName: String?
    let concentration: String?
    let family: String?
    let subfamily: String?
    let pyramid: Pyramid?
    let notes: [String]?
    let character: String?
    let character_words: [String]?
    let wears: Wears?
    let signature_materials: [String]?
    let found: Bool?

    var year: Int? { yearRaw?.value }
    var perfumer: String? { perfumerName ?? perfumerRaw?.joined(separator: ", ") }

    enum CodingKeys: String, CodingKey {
        case name, house, concentration, family, subfamily, pyramid, notes, character, character_words, wears, signature_materials, found
        case yearRaw = "year"
        case perfumerRaw = "perfumer"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try? c.decodeIfPresent(String.self, forKey: .name)
        house = try? c.decodeIfPresent(String.self, forKey: .house)
        concentration = try? c.decodeIfPresent(String.self, forKey: .concentration)
        family = try? c.decodeIfPresent(String.self, forKey: .family)
        subfamily = try? c.decodeIfPresent(String.self, forKey: .subfamily)
        pyramid = try? c.decodeIfPresent(Pyramid.self, forKey: .pyramid)
        notes = try? c.decodeIfPresent([String].self, forKey: .notes)
        character = try? c.decodeIfPresent(String.self, forKey: .character)
        character_words = try? c.decodeIfPresent([String].self, forKey: .character_words)
        wears = try? c.decodeIfPresent(Wears.self, forKey: .wears)
        signature_materials = try? c.decodeIfPresent([String].self, forKey: .signature_materials)
        found = try? c.decodeIfPresent(Bool.self, forKey: .found)
        yearRaw = try? c.decodeIfPresent(LooseInt.self, forKey: .yearRaw)
        // The perfumer may come as a single name or a list of names.
        perfumerName = try? c.decodeIfPresent(String.self, forKey: .perfumerRaw)
        perfumerRaw = try? c.decodeIfPresent([String].self, forKey: .perfumerRaw)
    }
}

struct ScentoSearch: Decodable {
    let total: Int?
    let matches: [ScentoRef]?
}

struct ScentoNeighbours: Decodable {
    let total: Int?
    let neighbours: [ScentoRef]?
}

struct ScentoMatch: Decodable {
    let total: Int?
    let perfumes: [ScentoRef]?
}

struct ScentoHouse: Decodable {
    let name: String?
    let country: String?
    let founded: LooseInt?
    let type: String?
    let style: String?
    let signatures: [ScentoRef]?
    let families_spread: [String: Int]?
    let perfumes_in_database: Int?
    let found: Bool?
}

struct ScentoMaterial: Decodable {
    let name: String?
    let natural_or_synthetic: String?
    let smells_like: String?
    let family: String?
    let scento_family: String?
    let pairs_well_with: [String]?
    let showcased_in: [ScentoRef]?
    let found: Bool?
}

struct ScentoFamilyNode: Decodable, Hashable, Identifiable {
    let id: String
    let name: String
    let definition: String?
    let subfamilies: [String]?
    let perfumes: Int?
}

struct ScentoFamilies: Decodable {
    let tree: [ScentoFamilyNode]?
}

struct ScentoFamily: Decodable {
    let family: String?
    let id: String?
    let definition: String?
    let subfamilies: [String]?
    let exemplars: [ScentoRef]?
    let neighbouring_families: [String]?
    let perfumes: Int?
}

enum ScentoError: LocalizedError {
    case http(Int), offline
    var errorDescription: String? {
        switch self {
        case .http(let code): "Scento returned an error (\(code))."
        case .offline: "Couldn't reach Scento. Check your connection."
        }
    }
}

actor ScentoAPI {
    static let shared = ScentoAPI()
    private let base = URL(string: "https://www.scento.com/api/perfume/v1")!
    private var memory: [URL: Data] = [:]
    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.urlCache = URLCache(memoryCapacity: 8 << 20, diskCapacity: 64 << 20)
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.timeoutIntervalForRequest = 15
        return URLSession(configuration: config)
    }()

    private func get<D: Decodable>(_ path: [String], _ query: [String: String] = [:], as: D.Type) async throws -> Folio<D> {
        var url = base
        for p in path { url.append(path: p) }
        var comps = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        if !query.isEmpty { comps.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) } }
        let final = comps.url!
        let data: Data
        if let cached = memory[final] {
            data = cached
        } else {
            do {
                var req = URLRequest(url: final)
                req.setValue("application/json", forHTTPHeaderField: "Accept")
                req.setValue("Aurae-iOS/1.0", forHTTPHeaderField: "User-Agent")
                let (d, resp) = try await session.data(for: req)
                if let http = resp as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { throw ScentoError.http(http.statusCode) }
                data = d
                memory[final] = d
            } catch let e as ScentoError {
                throw e
            } catch {
                throw ScentoError.offline
            }
        }
        return try JSONDecoder().decode(Folio<D>.self, from: data)
    }

    func search(_ q: String, kind: String = "any", continuation: String? = nil) async throws -> Folio<ScentoSearch> {
        var query = ["q": q, "kind": kind]
        if let continuation { query["continuation"] = continuation }
        return try await get(["search"], query, as: ScentoSearch.self)
    }

    func perfume(_ slug: String) async throws -> Folio<ScentoPerfume> {
        try await get(["perfumes", slug], as: ScentoPerfume.self)
    }

    func neighbours(_ slug: String, continuation: String? = nil) async throws -> Folio<ScentoNeighbours> {
        var query: [String: String] = [:]
        if let continuation { query["continuation"] = continuation }
        return try await get(["perfumes", slug, "neighbours"], query, as: ScentoNeighbours.self)
    }

    func match(materials: [String], tier: String = "any", continuation: String? = nil) async throws -> Folio<ScentoMatch> {
        var query = ["materials": materials.prefix(4).joined(separator: ","), "tier": tier]
        if let continuation { query["continuation"] = continuation }
        return try await get(["materials", "match"], query, as: ScentoMatch.self)
    }

    func house(_ slug: String) async throws -> Folio<ScentoHouse> {
        try await get(["houses", slug], as: ScentoHouse.self)
    }

    func material(_ name: String) async throws -> Folio<ScentoMaterial> {
        try await get(["materials", name], as: ScentoMaterial.self)
    }

    func families() async throws -> Folio<ScentoFamilies> {
        try await get(["families"], as: ScentoFamilies.self)
    }

    func family(_ id: String) async throws -> Folio<ScentoFamily> {
        try await get(["families", id], as: ScentoFamily.self)
    }
}

enum Community {
    /// Opens the first matching perfume page on a site (via DuckDuckGo's "first result" redirect),
    /// so the user sees the live page with its own reviews, ratings and rankings.
    static func url(site: String, name: String, house: String) -> URL {
        let q = "!ducky site:\(site) \(name) \(house)"
        var c = URLComponents(string: "https://duckduckgo.com/")!
        c.queryItems = [URLQueryItem(name: "q", value: q)]
        return c.url!
    }
    static func fragrantica(_ name: String, _ house: String) -> URL { url(site: "fragrantica.com/perfume", name: name, house: house) }
    static func parfumo(_ name: String, _ house: String) -> URL { url(site: "parfumo.com/Perfumes", name: name, house: house) }
}

extension String {
    /// "parfums-de-marly" style slug for Scento house paths.
    var scentoSlug: String {
        let folded = folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .init(identifier: "en"))
        return folded.lowercased()
            .replacingOccurrences(of: "&", with: " and ")
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: "-")
    }
}
