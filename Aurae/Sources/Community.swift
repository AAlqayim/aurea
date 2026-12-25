import Foundation
import SwiftUI
import WebKit
import Vision
import ImageIO

// One place that finds a perfume on Fragrantica and Parfumo and reads its headline figures.
// Only aggregate numbers, note/accord names, the year and (Fragrantica) the bottle photo address are kept.
// No review text is read or stored. Pages are fetched directly; a hidden browser is only a fallback.

/// Marks quiet background work, which must never open the browser or a verification sheet.
enum Background {
    @TaskLocal static var quiet = false
}

struct FragranticaData: Codable, Hashable {
    var url: String
    var rating: Double?
    var votes: Int?
    var accords: [Weighted] = []
    var top: [String] = []
    var heart: [String] = []
    var base: [String] = []
    var year: Int?
    var audience: String?
    var photo: String?
    // Wearer votes (only aggregate counts or percentages).
    var seasons: [Weighted] = []
    var longevity: [Vote] = []
    var sillage: [Vote] = []
    var gender: [Vote] = []
    var value: [Vote] = []
    var alsoLike: [WebPerfume] = []
    var name: String?
    var longevitySummary: String?
    var sillageSummary: String?
    var shareImage: String?

    var hasPerformance: Bool { !seasons.isEmpty || !longevity.isEmpty || longevitySummary != nil }
}

struct Vote: Codable, Hashable {
    let label: String
    let count: Int
}

struct ParfumoData: Codable, Hashable {
    struct Score: Codable, Hashable {
        let label: String
        let value: Double
        let votes: Int?
    }
    var url: String
    var name: String?
    var scores: [Score] = []
    var ranking: String?
    var accords: [String] = []
    var top: [String] = []
    var heart: [String] = []
    var base: [String] = []
    var year: Int?

    var overall: Score? { scores.first { $0.label == "Scent" } }
}

struct Weighted: Codable, Hashable {
    let name: String
    let strength: Double
}

struct CommunityLinksFound: Codable, Hashable {
    var fragrantica: String?
    var parfumo: String?
}

/// A perfume found on the web, before we know anything else about it.
struct WebPerfume: Codable, Hashable, Identifiable {
    var name: String
    var house: String
    var fragrantica: String?
    var parfumo: String?
    var gender: String?
    var id: String { Normal.key(name, house) }

    var fragranticaID: String? {
        guard let f = fragrantica, let m = f.range(of: #"-(\d+)\.html"#, options: .regularExpression) else { return nil }
        return String(f[m].dropFirst().dropLast(5))
    }

    /// Fragrantica's own bottle photo for this perfume (shown as a credited reference).
    var photoURL: URL? {
        fragranticaID.flatMap { URL(string: "https://fimgs.net/mdimg/perfume-thumbs/375x500.\($0).jpg") }
    }

    var asRemote: RemoteRef {
        RemoteRef(slug: "web:" + (fragrantica ?? parfumo ?? id), name: name, house: house, family: "")
    }

    init(name: String, house: String, fragrantica: String? = nil, parfumo: String? = nil) {
        self.name = name; self.house = house; self.fragrantica = fragrantica; self.parfumo = parfumo
    }

    init?(fragranticaURL u: String) {
        guard let url = URL(string: u) else { return nil }
        let p = url.pathComponents.filter { $0 != "/" }
        guard p.count >= 3, p[0] == "perfume" else { return nil }
        var file = p[2].replacingOccurrences(of: ".html", with: "")
        if let d = file.lastIndex(of: "-"), Int(file[file.index(after: d)...]) != nil { file = String(file[..<d]) }
        self.init(name: Normal.pretty(file, sep: "-"), house: Normal.pretty(p[1], sep: "-"), fragrantica: u)
    }

    init?(parfumoURL u: String) {
        guard let url = URL(string: u) else { return nil }
        let p = url.pathComponents.filter { $0 != "/" }
        guard p.count >= 3, p[0] == "Perfumes" else { return nil }
        self.init(name: Normal.pretty(p[2], sep: "_"), house: Normal.pretty(p[1], sep: "_"), parfumo: u)
    }
}

enum Normal {
    static func pretty(_ s: String, sep: Character) -> String { title(s) }

    private static let small: Set<String> = ["of", "a", "an", "the", "and", "de", "du", "des", "la", "le", "les", "by", "for",
                                             "in", "on", "et", "d", "l", "di", "del", "da", "von", "van", "to", "with", "pour"]
    private static let upper: Set<String> = ["edp", "edt", "edc", "ii", "iii", "iv", "vi", "vii", "viii", "ix", "xi", "xx", "usa", "uk", "nyc", "cdg", "vs", "bdk", "ysl", "j'adore"]

    /// Turns an address slug ("portrait-of-a-lady-eau-de-parfum") into a readable name ("Portrait of a Lady Eau de Parfum").
    /// Names that already have capitals are left as they are.
    static func title(_ raw: String) -> String {
        let s = (raw.removingPercentEncoding ?? raw)
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .split(separator: " ").joined(separator: " ")
        guard s == s.lowercased() else { return s }       // already properly cased
        let words = s.split(separator: " ").map(String.init)
        return words.enumerated().map { i, w in
            if upper.contains(w) { return w.uppercased() }
            if i > 0, small.contains(w) { return w }
            if w.count > 1, w.dropFirst().first == "'" {   // l'homme, d'or
                return String(w.prefix(2)).uppercased() + w.dropFirst(2).prefix(1).uppercased() + w.dropFirst(3)
            }
            return w.prefix(1).uppercased() + w.dropFirst()
        }.joined(separator: " ")
    }
    static func words(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .init(identifier: "en"))
            .lowercased()
            .replacingOccurrences(of: "&", with: " and ")
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
    static func key(_ name: String, _ house: String) -> String { words(name) + "|" + words(house) }

    private static let filler: Set<String> = ["de", "du", "des", "la", "le", "les", "l", "d", "of", "the", "a", "an", "and", "by", "for", "et"]
    private static let trade: Set<String> = ["perfumes", "perfume", "parfums", "parfum", "fragrances", "fragrance", "paris", "london", "house", "maison", "prives", "beauty", "cosmetics"]

    /// The words that tell a perfume apart, without the house, the concentration or "for women".
    private static func core(_ name: String, _ house: String) -> (words: [String], extrait: Bool) {
        var s = " " + words(name) + " "
        let extrait = s.contains(" extrait ")
        for p in ["for women and men", "for women", "for men", "eau de parfum", "eau de toilette", "eau de cologne", "extrait de parfum", "extrait", "edp", "edt", "edc"] {
            s = s.replacingOccurrences(of: " " + p + " ", with: " ")
        }
        let all = s.split(separator: " ").map(String.init), h = Set(words(house).split(separator: " ").map(String.init))
        let noHouse = all.filter { !h.contains($0) && !filler.contains($0) }
        let kept = noHouse.isEmpty ? all.filter { !filler.contains($0) } : noHouse
        return ((kept.isEmpty ? all : kept).sorted(), extrait)
    }

    static func oneLetterApart(_ a: String, _ b: String) -> Bool {
        let x = Array(a), y = Array(b)
        guard abs(x.count - y.count) <= 1, min(x.count, y.count) >= 5 else { return false }
        var i = 0
        while i < min(x.count, y.count), x[i] == y[i] { i += 1 }
        var j = 0
        while j < min(x.count, y.count) - i, x[x.count - 1 - j] == y[y.count - 1 - j] { j += 1 }
        return max(x.count, y.count) - i - j <= 1
    }

    /// How well a found (name, house) matches the one we want. 16 = certain, `accept` and above = safe to use, 0 = different house.
    /// "Sauvage" never matches "Sauvage Elixir": an extra word means another perfume.
    static let certain = 16, accept = 11
    static func match(_ name: String, _ house: String, want wn: String, _ wh: String) -> Int {
        let n = core(name, house), a = core(wn, wh)
        guard !n.words.isEmpty, !a.words.isEmpty else { return 0 }
        let h = Set(words(house).split(separator: " ").map(String.init)).subtracting(trade).subtracting(filler)
        let w = Set(words(wh).split(separator: " ").map(String.init)).subtracting(trade).subtracting(filler)
        var s: Int
        if h.isEmpty || w.isEmpty { s = 3 } else if h.isSubset(of: w) || w.isSubset(of: h) { s = 6 } else if !h.isDisjoint(with: w) { s = 3 } else { return 0 }
        if n.words == a.words { s += 10 }
        else if oneLetterApart(n.words.joined(), a.words.joined()) { s += 8 }
        else {
            let x = Set(n.words), y = Set(a.words)
            if x.isSubset(of: y) || y.isSubset(of: x) { s += max(0, 5 - x.symmetricDifference(y).count) }
        }
        if n.extrait != a.extrait { s -= 3 }
        return max(0, s)
    }

    static let flankers: Set<String> = ["intense", "intenso", "elixir", "sport", "noir", "night", "nuit", "absolu", "absolute", "absolue", "parfum", "extreme", "privee", "prive", "legere", "summer", "ete", "blue", "bleu", "gold", "rose",
                                                "oud", "exclusif", "edition", "limited", "collector", "fraiche", "fresh", "cologne", "mist", "hair", "body", "lotion", "oil", "deodorant", "aqua", "eau", "royal", "black", "white", "red", "man", "woman", "homme", "femme", "qahwa", "dukhan"]
    /// "XJ 1861 Naxos" for "Naxos": the full name plus a couple of harmless words. Never a flanker such as Elixir or Sport.
    static func longerName(_ name: String, _ house: String, of wn: String, _ wh: String) -> Bool {
        guard match(wn, house, want: wn, wh) >= 13 else { return false }      // the house must agree
        let n = Set(core(name, house).words), a = Set(core(wn, wh).words)
        let more = n.subtracting(a)
        return !a.isEmpty && a.isSubset(of: n) && more.count <= 2 && more.isDisjoint(with: flankers) && core(name, house).extrait == core(wn, wh).extrait
    }
    /// A house without words like "Paris" or "Parfums", as sites often file it.
    static func shortHouse(_ h: String) -> String {
        let kept = h.split(separator: " ").filter { !trade.contains(words(String($0))) }
        return kept.isEmpty ? h : kept.joined(separator: " ")
    }
    static func searchWords(_ name: String, _ house: String) -> String { core(name, house).words.isEmpty ? words(name) : words(name).split(separator: " ").filter { core(name, house).words.contains(String($0)) }.joined(separator: " ") }
}

enum CommunityError: LocalizedError {
    case blocked, notFound, timeout, unreadable
    var errorDescription: String? {
        switch self {
        case .blocked: "The site is asking for a browser check."
        case .notFound: "Not listed on this site."
        case .timeout: "The site took too long to answer."
        case .unreadable: "Couldn't read the figures on this page."
        }
    }
}

// MARK: - Cache

enum CommunityCache {
    static let maxAge: TimeInterval = 7 * 24 * 3600
    /// Page addresses hardly ever change, so once found they are kept for half a year.
    static let addressAge: TimeInterval = 180 * 24 * 3600
    private struct Entry<T: Codable>: Codable { let at: Date; let value: T }

    private static var dir: URL {
        let d = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("community", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    private static func file(_ key: String) -> URL {
        let safe = key.data(using: .utf8)!.base64EncodedString().replacingOccurrences(of: "/", with: "_").prefix(150)
        return dir.appendingPathComponent(String(safe) + ".json")
    }
    static func get<T: Codable>(_ key: String, _ type: T.Type, maxAge: TimeInterval = CommunityCache.maxAge) -> T? {
        guard let d = try? Data(contentsOf: file(key)), let e = try? JSONDecoder().decode(Entry<T>.self, from: d),
              Date().timeIntervalSince(e.at) < maxAge else { return nil }
        return e.value
    }
    static func set<T: Codable>(_ key: String, _ value: T) {
        if let d = try? JSONEncoder().encode(Entry(at: .now, value: value)) { try? d.write(to: file(key), options: .atomic) }
    }
}

// MARK: - Fetching

actor CommunityService {
    static let shared = CommunityService()

    private let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 12
        c.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1",
            "Accept": "text/html,application/xhtml+xml",
            "Accept-Language": "en-US,en;q=0.9",
        ]
        c.urlCache = URLCache(memoryCapacity: 4 << 20, diskCapacity: 40 << 20)
        return URLSession(configuration: c)
    }()

    private var inflight: [String: Task<String, Error>] = [:]
    /// Sites that recently refused a plain request: go straight to the browser instead of waiting to be refused again.
    private var refused: [String: Date] = [:]
    private func refuse(_ host: String) { refused[host] = .now }

    /// Page HTML, directly or (if the site blocks plain requests) through the hidden browser.
    func html(_ url: URL, allowBrowser: Bool = true, side: Bool = false) async throws -> String {
        let key = url.absoluteString
        if let t = inflight[key] { return try await t.value }
        let host = url.host() ?? ""
        let skip = allowBrowser && !Background.quiet && (refused[host].map { Date().timeIntervalSince($0) < 1800 } ?? false)
        let task = Task<String, Error> {
            if !skip { do {
                let (data, resp) = try await session.data(from: url)
                let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
                let body = String(decoding: data, as: UTF8.self)
                if (200..<300).contains(code), !Self.isChallenge(body) { return body }
                if code == 404 { throw CommunityError.notFound }
                if code == 403 || code == 429 || code == 503 || Self.isChallenge(body) { refuse(host) }
            } catch let e as CommunityError {
                throw e
            } catch {
                // fall through to the browser
            } }
            guard allowBrowser, !Background.quiet else { throw CommunityError.blocked }
            guard side || host.contains("parfumo") else { return try await BrowserLoader.shared.html(url) }
            do { return try await BrowserLoader.second.html(url) } catch CommunityError.blocked {
                return try await BrowserLoader.shared.html(url)      // the one that can show a check to the person
            }
        }
        inflight[key] = task
        defer { inflight[key] = nil }
        return try await task.value
    }

    static func isChallenge(_ body: String) -> Bool {
        body.count < 20_000 && (body.contains("cf-chl") || body.contains("Just a moment") || body.contains("challenge-platform"))
    }

    // MARK: Search engines → perfume page links

    /// Finds Fragrantica and Parfumo perfume pages for a free-text query.
    /// `onPartial` receives the merged list each time another source answers, so results show as they arrive.
    func webSearch(_ query: String, page: Int = 0,
                   onPartial: (@MainActor @Sendable ([WebPerfume]) -> Void)? = nil) async -> [WebPerfume] {
        let cacheKey = "web4|\(Normal.words(query))|\(page)"
        if let c = CommunityCache.get(cacheKey, [WebPerfume].self), !c.isEmpty { return c }
        var result: [WebPerfume] = []
        func add(_ list: [WebPerfume]) {
            for p in list where Self.relevant(p, to: query) {
                if let i = result.firstIndex(where: { $0.id == p.id }) {
                    result[i].fragrantica = result[i].fragrantica ?? p.fragrantica
                    result[i].parfumo = result[i].parfumo ?? p.parfumo
                    result[i].gender = result[i].gender ?? p.gender
                } else {
                    result.append(p)
                }
            }
        }
        // Every source runs at once; whichever answers first is shown first.
        var siteAnswered = page > 0
        await withTaskGroup(of: (Bool, [WebPerfume]).self) { g in
            if page == 0 { g.addTask { (true, await self.fragranticaSiteSearch(query)) } }
            g.addTask { (false, await self.searchEngines(query, page: page)) }
            for await (isSite, list) in g {
                if isSite && !list.isEmpty { siteAnswered = true }
                add(list)
                if let onPartial, !result.isEmpty, !Task.isCancelled { await onPartial(result) }
            }
        }
        if Task.isCancelled { return result }
        if page == 0 && result.filter({ $0.fragrantica != nil }).count < 6 {
            add(await fallbackEngines("\(query) site:fragrantica.com/perfume"))
        }
        if page == 0 && result.filter({ $0.parfumo != nil }).count < 4 {
            add(await fallbackEngines("\(query) site:parfumo.com/Perfumes"))
        }
        // A search that was cut short must never be remembered as the full answer.
        if Task.isCancelled { return result }
        for p in result { if let f = p.fragrantica { learn(fromFragranticaURL: f) } }
        for p in result where p.fragrantica != nil || p.parfumo != nil {
            let k = "links|" + Normal.key(p.name, p.house)
            if CommunityCache.get(k, CommunityLinksFound.self, maxAge: CommunityCache.addressAge) == nil {
                CommunityCache.set(k, CommunityLinksFound(fragrantica: p.fragrantica, parfumo: p.parfumo))
            }
        }
        if siteAnswered && !result.isEmpty { CommunityCache.set(cacheKey, result) }
        return result
    }

    /// A result counts only if every word of the query appears in its name or house (allowing word prefixes).
    static func relevant(_ p: WebPerfume, to query: String) -> Bool {
        let hay = Normal.words(p.name + " " + p.house).split(separator: " ").map(String.init)
        let wanted = Normal.words(query).split(separator: " ").map(String.init).filter { $0.count >= 2 }
        guard !wanted.isEmpty else { return true }
        return wanted.allSatisfy { w in hay.contains { $0 == w || $0.hasPrefix(w) || (w.count >= 4 && w.hasPrefix($0) && $0.count >= 3) } }
    }

    /// Fragrantica's search page renders its results with scripts, so it's read through the browser.
    func fragranticaSiteSearch(_ query: String) async -> [WebPerfume] {
        var c = URLComponents(string: "https://www.fragrantica.com/search/")!
        c.queryItems = [URLQueryItem(name: "query", value: query)]
        guard let u = c.url, !Background.quiet else { return [] }
        // Wait until result links that actually contain the search words appear (the page shows other links first).
        let words = Normal.words(query).split(separator: " ").filter { $0.count >= 2 }.map { "'\($0)'" }.joined(separator: ",")
        let js = """
        (() => {
          const words = [\(words)];
          const norm = s => (s || '').toLowerCase().normalize('NFD').replace(/[\\u0300-\\u036f]/g, '').replace(/[^a-z0-9]+/g, ' ');
          const links = [...document.querySelectorAll('a[href*="/perfume/"]')]
            .filter(a => /\\/perfume\\/[^/]+\\/[^/]+-\\d+\\.html/.test(a.href))
            .filter(a => { const t = norm(a.href + ' ' + a.textContent); return words.every(w => t.includes(w)); })
            .map(a => a.href);
          return links.length ? JSON.stringify([...new Set(links)].slice(0, 40)) : '';
        })()
        """
        guard let json = await BrowserLoader.shared.rendered(u, js: js, seconds: 12),
              let urls = try? JSONDecoder().decode([String].self, from: Data(json.utf8)) else { return [] }
        return urls.compactMap(WebPerfume.init(fragranticaURL:))
    }

    /// Parfumo's own search results: names and links only.
    func parfumoSiteSearch(_ query: String) async -> [WebPerfume] {
        guard let q = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed), !Background.quiet,
              let u = URL(string: "https://www.parfumo.com/s_perfumes_x.php?in=1&filter=\(q)"), let page = try? await html(u) else { return [] }
        var seen = Set<String>(), out: [WebPerfume] = []
        for m in page.matches(of: /\/Perfumes\/([^"'\/?#\s]+)\/([^"'\/?#\s]+)/) where !["Tops", "Flops", "Trends", "New", "Discover", "Dupes"].contains(String(m.1)) {
            let url = "https://www.parfumo.com" + String(m.0)
            if seen.insert(url).inserted, let p = WebPerfume(parfumoURL: url) { out.append(p) }
        }
        return out
    }

    private func searchEngines(_ query: String, page: Int) async -> [WebPerfume] {
        let ddgOffset = page == 0 ? "" : "&s=\(page * 30)&dc=\(page * 30 + 1)"
        let bingOffset = page == 0 ? "" : "&first=\(page * 10 + 1)"
        // Separate queries per site return far more perfumes than one combined query.
        async let a = engineLinks("https://html.duckduckgo.com/html/?q=", "\(query) site:fragrantica.com/perfume", suffix: ddgOffset)
        async let b = engineLinks("https://html.duckduckgo.com/html/?q=", "\(query) site:parfumo.com/Perfumes", suffix: ddgOffset)
        async let c = engineLinks("https://www.bing.com/search?setlang=en&count=30&q=", "\(query) perfume (site:fragrantica.com OR site:parfumo.com)", suffix: bingOffset)
        let all = await a + b + c
        // Merge Fragrantica + Parfumo entries for the same perfume.
        var out: [String: WebPerfume] = [:]
        var order: [String] = []
        for p in all {
            if var existing = out[p.id] {
                existing.fragrantica = existing.fragrantica ?? p.fragrantica
                existing.parfumo = existing.parfumo ?? p.parfumo
                existing.gender = existing.gender ?? p.gender
                out[p.id] = existing
            } else {
                out[p.id] = p
                order.append(p.id)
            }
        }
        return order.compactMap { out[$0] }
    }

    private func engineLinks(_ base: String, _ q: String, suffix: String) async -> [WebPerfume] {
        guard let enc = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: base + enc + suffix),
              let html = try? await html(url, allowBrowser: false) else { return [] }
        var decoded = (html.removingPercentEncoding ?? html) + html
        // Bing wraps results as /ck/a?...&u=a1<base64url>; decode those into real URLs.
        for m in html.matches(of: /[?&]u=a1([A-Za-z0-9_\-]+)/) {
            var b64 = String(m.1).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
            while b64.count % 4 != 0 { b64 += "=" }
            if let d = Data(base64Encoded: b64), let u = String(data: d, encoding: .utf8) { decoded += "\n" + u }
        }
        var found: [WebPerfume] = []
        var seen = Set<String>()
        func gender(near r: Range<String.Index>) -> String? {
            let end = decoded.index(r.upperBound, offsetBy: min(400, decoded.distance(from: r.upperBound, to: decoded.endIndex)))
            let start = decoded.index(r.lowerBound, offsetBy: -min(300, decoded.distance(from: decoded.startIndex, to: r.lowerBound)))
            let around = decoded[start..<end].lowercased()
            if around.contains("for women and men") || around.contains("unisex") { return "Unisex" }
            if around.contains("for women") || around.contains("women's") { return "Feminine" }
            if around.contains("for men") || around.contains("men's") { return "Masculine" }
            return nil
        }
        for m in decoded.matches(of: /https?:\/\/www\.fragrantica\.com\/perfume\/[A-Za-z0-9_\-%.]+\/[A-Za-z0-9_\-%.]+-\d+\.html/) {
            let u = String(m.0)
            if seen.insert(u).inserted, var p = WebPerfume(fragranticaURL: u) {
                p.gender = gender(near: m.range)
                found.append(p)
            }
        }
        for m in decoded.matches(of: /https?:\/\/www\.parfumo\.com\/Perfumes\/[A-Za-z0-9_\-%.]+\/[A-Za-z0-9_\-%.]+/) {
            var u = String(m.0)
            while u.hasSuffix(".") { u.removeLast() }
            if ["Tops", "Flops", "Trends", "New"].contains(where: { u.contains("/Perfumes/\($0)/") }) { continue }
            if seen.insert(u).inserted, var p = WebPerfume(parfumoURL: u) {
                p.gender = gender(near: m.range)
                found.append(p)
            }
        }
        return found
    }

    // MARK: Global charts (Parfumo top lists)

    struct TopEntry: Codable, Hashable, Identifiable {
        let rank: Int
        let name: String
        let house: String
        let score: Double
        let votes: Int
        let url: String?
        var id: Int { rank }
        var asWeb: WebPerfume { WebPerfume(name: name, house: house, parfumo: url) }
    }

    // MARK: A house's full range (Parfumo brand listing, 20 per page)

    struct RangePage: Codable {
        let perfumes: [WebPerfume]
        let total: Int?
    }

    func range(house: String, page: Int) async throws -> RangePage {
        let key = "range2|\(Normal.words(house))|\(page)"
        if let c = CommunityCache.get(key, RangePage.self), !c.perfumes.isEmpty { return c }
        let slug = Self.underscored(house)
        guard let u = URL(string: "https://www.parfumo.com/Perfumes/\(slug)?current_page=\(page)&v=list&o=nr_desc") else {
            throw CommunityError.notFound
        }
        let html = try await html(u)
        let result = Parse.range(html, house: house)
        guard !result.perfumes.isEmpty else { throw CommunityError.notFound }
        CommunityCache.set(key, result)
        return result
    }

    /// gender: Women | Men | Unisex; period: "" (all time), "month", "week" or a year.
    func top(gender: String, period: String) async throws -> [TopEntry] {
        let key = "top2|\(gender)|\(period)"
        if let c = CommunityCache.get(key, [TopEntry].self), !c.isEmpty { return c }
        let path = "https://www.parfumo.com/Perfumes/Tops/\(gender)" + (period.isEmpty ? "" : "/\(period)")
        guard let u = URL(string: path) else { throw CommunityError.notFound }
        let html = try await html(u)
        let list = Parse.top(html)
        guard !list.isEmpty else { throw CommunityError.unreadable }
        CommunityCache.set(key, list)
        return list
    }

    /// Extra engines that serve plain HTML, tried one at a time when the main search misses.
    private func fallbackEngines(_ query: String) async -> [WebPerfume] {
        let engines = ["https://search.brave.com/search?source=web&q=",
                       "https://www.mojeek.com/search?q=",
                       "https://lite.duckduckgo.com/lite/?q="]
        for e in engines {
            let found = await engineLinks(e, query, suffix: "")
            if !found.isEmpty { return found }
        }
        return []
    }

    // MARK: Brand indexes (deterministic lookup, no search engine needed)

    /// Fragrantica designer slugs learned from any perfume URL seen, keyed by the house's words.
    private var learnedSlugs: [String: String] = CommunityCache.get("designer-slugs", [String: String].self) ?? [:]

    func learn(fromFragranticaURL u: String) {
        guard let url = URL(string: u) else { return }
        let parts = url.pathComponents.filter { $0 != "/" }
        guard parts.count >= 3, parts[0] == "perfume" else { return }
        let slug = parts[1]
        let key = Normal.words(Normal.pretty(slug, sep: "-"))
        if learnedSlugs[key] != slug {
            learnedSlugs[key] = slug
            CommunityCache.set("designer-slugs", learnedSlugs)
        }
    }

    private func designerSlugs(for house: String) -> [String] {
        let words = Normal.words(house)
        let dashed = house.folding(options: .diacriticInsensitive, locale: .init(identifier: "en"))
            .replacingOccurrences(of: "&", with: "")
            .replacingOccurrences(of: "'", with: "-")
            .split(whereSeparator: { $0 == " " || $0 == "." })
            .joined(separator: "-")
        var out: [String] = []
        // Houses Fragrantica files under a longer or older name.
        let filed = ["kilian": "By-Kilian", "maison margiela": "Maison-Martin-Margiela", "margiela": "Maison-Martin-Margiela", "lattafa": "Lattafa-Perfumes", "kayali": "Kayali-Fragrances", "jo malone": "Jo-Malone-London", "initio": "Initio-Parfums-Prives"]
        if let s = filed[words] ?? filed[Normal.words(Normal.shortHouse(house))] { out.append(s) }
        // Learned slugs first: exact house, then a longer Fragrantica name that contains it ("Lattafa" -> "Lattafa-Perfumes").
        if let s = learnedSlugs[words] { out.append(s) }
        let hw = Set(words.split(separator: " "))
        for (k, s) in learnedSlugs where !out.contains(s) && hw.isSubset(of: Set(k.split(separator: " "))) { out.append(s) }
        for v in [dashed, dashed + "-Perfumes", dashed + "-Parfums", dashed + "-Paris", "Parfums-" + dashed, dashed + "-Fragrances"]
            where !out.contains(v) { out.append(v) }
        return out
    }

    /// Every perfume Fragrantica lists for a house (one page per brand, cached for a week).
    func fragranticaIndex(house: String) async -> [WebPerfume] {
        let key = "fidx2|" + Normal.words(house)
        if let c = CommunityCache.get(key, [WebPerfume].self), !c.isEmpty { return c }
        for slug in designerSlugs(for: house) {
            guard let u = URL(string: "https://www.fragrantica.com/designers/\(slug).html"),
                  let page = try? await html(u, side: true) else { continue }
            var seen = Set<String>()
            var list: [WebPerfume] = []
            var labels: [String: String] = [:]
            for m in page.matches(of: /href="((?:https?:\/\/www\.fragrantica\.com)?\/perfume\/[A-Za-z0-9_\-%.]+\/[A-Za-z0-9_\-%.]+-\d+\.html)"[^>]*>([\s\S]{0,200}?)<\/a>/) {
                var u = String(m.1)
                if u.hasPrefix("/") { u = "https://www.fragrantica.com" + u }
                let label = Parse.decodeEntities(String(m.2).replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                if !label.isEmpty, label.count < 80, labels[u] == nil { labels[u] = label }
            }
            for m in page.matches(of: /(?:https?:\/\/www\.fragrantica\.com)?\/perfume\/[A-Za-z0-9_\-%.]+\/[A-Za-z0-9_\-%.]+-\d+\.html/) {
                var u = String(m.0)
                if u.hasPrefix("/") { u = "https://www.fragrantica.com" + u }
                if seen.insert(u).inserted, var p = WebPerfume(fragranticaURL: u) {
                    if let l = labels[u] { p.name = l }
                    list.append(p)
                }
            }
            if list.count >= 2 {
                learn(fromFragranticaURL: list[0].fragrantica ?? "")
                CommunityCache.set(key, list)
                return list
            }
        }
        return []
    }

    /// Parfumo addresses follow /Perfumes/{House}/{Name}; try the likely spellings. If plain requests are
    /// refused, the page is opened in the app's browser instead (so the check can't silently fail).
    private func parfumoDirect(name: String, house: String) async -> String? {
        let h = Self.underscored(Normal.shortHouse(house))
        let n = Self.underscored(name)
        var candidates = [n, n + "_Eau_de_Parfum", n + "_Eau_de_Toilette", n + "_Extrait_de_Parfum", n + "_Parfum"]
        if let first = house.split(separator: " ").first.map(String.init), first.count > 2 {
            candidates += [n.replacingOccurrences(of: first + "_", with: "")]
        }
        for (i, c) in Array(NSOrderedSet(array: candidates)).compactMap({ $0 as? String }).enumerated() {
            let url = "https://www.parfumo.com/Perfumes/\(h)/\(c)"
            guard let u = URL(string: url) else { continue }
            // Only the first spelling may use the slower browser fallback.
            guard let page = try? await withTimeout(18, { try await self.html(u, allowBrowser: i == 0) }) else { continue }
            if Self.isParfumoPerfumePage(page, house: house) { return url }
        }
        return nil
    }

    static func isParfumoPerfumePage(_ html: String, house: String) -> Bool {
        let lower = html.lowercased()
        return lower.contains("ratings") && (lower.contains("fragrance pyramid") || lower.contains("scent") || lower.contains("longevity"))
            && lower.contains(Normal.words(house).split(separator: " ").first.map(String.init) ?? "")
    }

    /// Looks through a house's Parfumo listing (most popular first) for a perfume.
    private func parfumoFromRange(name: String, house: String) async -> String? {
        for page in 1...6 {
            guard let r = try? await range(house: house, page: page) else { return nil }
            if let hit = r.perfumes.first(where: { Normal.match($0.name, house, want: name, house) >= Normal.certain }) { return hit.parfumo }
            if r.perfumes.count < 20 { return nil }
        }
        return nil
    }

    enum Site: Sendable { case fragrantica, parfumo }

    /// Finds the two site pages for a known perfume, both at once.
    func links(name: String, house: String) async -> CommunityLinksFound {
        async let f = link(.fragrantica, name: name, house: house)
        async let p = link(.parfumo, name: name, house: house)
        return await CommunityLinksFound(fragrantica: f, parfumo: p)
    }

    private func remember(_ site: Site, _ url: String, _ key: String) {
        var l = CommunityCache.get(key, CommunityLinksFound.self, maxAge: CommunityCache.addressAge) ?? CommunityLinksFound()
        if site == .fragrantica { l.fragrantica = url; learn(fromFragranticaURL: url) } else { l.parfumo = url }
        CommunityCache.set(key, l)
    }

    /// Asks every quick source together and stops at the first certain match; slower ones are only tried if none is certain.
    func link(_ site: Site, name: String, house: String) async -> String? {
        let key = "links|" + Normal.key(name, house)
        func pick(_ p: WebPerfume) -> String? { site == .fragrantica ? p.fragrantica : p.parfumo }
        if let c = CommunityCache.get(key, CommunityLinksFound.self, maxAge: CommunityCache.addressAge),
           let u = site == .fragrantica ? c.fragrantica : c.parfumo { return u }
        let missKey = "nolink2|\(site)|" + key
        if CommunityCache.get(missKey, Bool.self, maxAge: 1800) != nil { return nil }

        var best: (url: String, score: Int)?
        var longer: [String] = []
        func consider(_ list: [WebPerfume]) {
            for p in list {
                if let u = pick(p), !longer.contains(u), Normal.longerName(p.name, p.house, of: name, house) { longer.append(u) }
                guard let u = pick(p) else { continue }
                let s = Normal.match(p.name, p.house, want: name, house)
                if s >= Normal.accept, s > (best?.score ?? 0) { best = (u, s) }
            }
        }
        let filter = site == .fragrantica ? "site:fragrantica.com/perfume" : "site:parfumo.com/Perfumes"
        await withTaskGroup(of: [WebPerfume].self) { g in
            g.addTask { await self.engineLinks("https://html.duckduckgo.com/html/?q=", "\(name) \(house) \(filter)", suffix: "") }
            g.addTask { await self.engineLinks("https://www.bing.com/search?setlang=en&count=20&q=", "\(name) \(house) \(filter)", suffix: "") }
            g.addTask {
                if site == .fragrantica { return await self.fragranticaIndex(house: house) }
                guard let u = await self.parfumoDirect(name: name, house: house) else { return [] }
                return [WebPerfume(name: name, house: house, parfumo: u)]
            }
            for await list in g {
                consider(list)
                if (best?.score ?? 0) >= Normal.certain { g.cancelAll(); break }
            }
        }
        // The site's own search, by the perfume's name alone: houses are spelled too many ways to insist on them.
        if best == nil, longer.count != 1 {
            let plain = Normal.searchWords(name, house)
            consider(await site == .fragrantica ? fragranticaSiteSearch(plain) : parfumoSiteSearch(plain))
        }
        if best == nil, longer.count != 1 {
            consider(await fallbackEngines("\(name) \(house) \(filter)"))
            if best == nil, longer.isEmpty, site == .parfumo, let u = await parfumoFromRange(name: name, house: Normal.shortHouse(house)) { best = (u, Normal.certain) }
        }
        // One perfume whose full name contains this one is a safe answer; several aren't.
        if best == nil, longer.count == 1 { best = (longer[0], Normal.accept) }
        guard !Task.isCancelled else { return best?.url }
        if let best { remember(site, best.url, key) } else if !Background.quiet { CommunityCache.set(missKey, true) }
        return best?.url
    }

    /// Saves a page the person picked by hand.
    func setLink(name: String, house: String, fragrantica: String? = nil, parfumo: String? = nil) {
        let key = "links|" + Normal.key(name, house)
        var l = CommunityCache.get(key, CommunityLinksFound.self, maxAge: CommunityCache.addressAge) ?? CommunityLinksFound()
        if let fragrantica { l.fragrantica = fragrantica }
        if let parfumo { l.parfumo = parfumo }
        CommunityCache.set(key, l)
    }

    static func underscored(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "")
            .split(whereSeparator: { $0 == " " || $0 == "'" })
            .joined(separator: "_")
            .addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? s
    }

    // MARK: Page readers

    /// Whatever was read before, however old, to show at once while a fresh copy loads.
    nonisolated static func remembered(fragrantica url: String) -> FragranticaData? { CommunityCache.get("f|" + url, FragranticaData.self, maxAge: .infinity) }
    nonisolated static func remembered(parfumo url: String) -> ParfumoData? { CommunityCache.get("p|" + url, ParfumoData.self, maxAge: .infinity) }

    func fragrantica(_ url: String) async throws -> FragranticaData {
        if let c = CommunityCache.get("f|" + url, FragranticaData.self), c.name != nil, !(c.top + c.heart + c.base).isEmpty { return c }
        guard let u = URL(string: url) else { throw CommunityError.notFound }
        let html = try await html(u)
        let d = Parse.fragrantica(html, url: url)
        guard d.rating != nil || !d.accords.isEmpty else { throw CommunityError.unreadable }
        CommunityCache.set("f|" + url, d)
        return d
    }

    func parfumo(_ url: String) async throws -> ParfumoData {
        if let c = CommunityCache.get("p|" + url, ParfumoData.self), c.name != nil, !(c.top + c.heart + c.base).isEmpty { return c }
        guard let u = URL(string: url) else { throw CommunityError.notFound }
        var d = Parse.parfumo(try await html(u), url: url)
        if d.scores.isEmpty, d.top.isEmpty, d.heart.isEmpty, let later = await BrowserLoader.second.rendered(u, js: "/Longevity|Top Notes|Heart Notes/.test(document.body.innerText) ? document.documentElement.outerHTML : ''", seconds: 5) {
            d = Parse.parfumo(later, url: url)      // the ratings came in a moment after the page
        }
        guard !d.scores.isEmpty || !d.top.isEmpty || !d.heart.isEmpty else { throw CommunityError.unreadable }
        CommunityCache.set("p|" + url, d)
        return d
    }
}

// MARK: - Parsers (aggregate figures and names only)

enum Parse {
    static func text(_ html: String) -> String {
        var s = html
        s = s.replacingOccurrences(of: #"<script[\s\S]*?</script>"#, with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: #"<style[\s\S]*?</style>"#, with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: #"<(br|/p|/div|/li|/h\d|/a|/span|/td|/tr)[^>]*>"#, with: "\n", options: .regularExpression)
        s = s.replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
        s = decodeEntities(s)
        let lines = s.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression) }
        return lines.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    static func decodeEntities(_ s: String) -> String {
        var r = s
        for (k, v) in ["&amp;": "&", "&quot;": "\"", "&#39;": "'", "&apos;": "'", "&nbsp;": " ", "&lt;": "<", "&gt;": ">", "&eacute;": "é", "&egrave;": "è"] {
            r = r.replacingOccurrences(of: k, with: v)
        }
        while let m = r.firstMatch(of: /&#[xX]([0-9a-fA-F]{1,5});/) {
            r.replaceSubrange(m.range, with: UInt32(m.1, radix: 16).flatMap(Unicode.Scalar.init).map { String(Character($0)) } ?? " ")
        }
        while let m = r.firstMatch(of: /&#(\d{1,6});/) {
            r.replaceSubrange(m.range, with: UInt32(m.1).flatMap(Unicode.Scalar.init).map { String(Character($0)) } ?? " ")
        }
        return r
    }

    static func number(_ s: Substring) -> Double? { Double(s.replacingOccurrences(of: ",", with: "")) }

    static func fragrantica(_ html: String, url: String) -> FragranticaData {
        var d = FragranticaData(url: url)
        if let m = html.firstMatch(of: /itemprop="ratingValue"[^>]*>\s*([0-9.]+)/) { d.rating = number(m.1) }
        if let m = html.firstMatch(of: /itemprop="ratingCount"[^>]*>\s*([0-9,]+)/) { d.votes = number(m.1).map(Int.init) }
        let plain = text(html)
        if d.rating == nil, let m = plain.firstMatch(of: /rating ([0-9.]+) out of 5 with ([0-9,]+) votes/) {
            d.rating = number(m.1); d.votes = number(m.2).map(Int.init)
        }
        // Accord bars carry their strength as a CSS width.
        for m in html.matches(of: /class="accord-bar"[^>]*?style="([^"]*)"[^>]*>([^<]{1,40})</) {
            if let w = String(m.1).firstMatch(of: /width:\s*([0-9.]+)%/), let v = number(w.1) {
                d.accords.append(Weighted(name: String(m.2).trimmingCharacters(in: .whitespaces), strength: v))
            }
        }
        if d.accords.isEmpty, let r = plain.range(of: "main accords", options: .caseInsensitive) {
            let lines = plain[r.upperBound...].split(separator: "\n").prefix(12)
            for (i, l) in lines.enumerated() where l.count < 22 && l.rangeOfCharacter(from: .decimalDigits) == nil {
                d.accords.append(Weighted(name: String(l), strength: max(20, 100 - Double(i) * 9)))
            }
            d.accords = Array(d.accords.prefix(8))
        }
        // The page states its notes in one sentence that is there from the start; the pictures of them load later.
        d.top = stated("top", plain); d.heart = stated("(?:middle|heart)", plain); d.base = stated("base", plain)
        // One level alone is somebody's remark in a comment, not the pyramid.
        if [d.top, d.heart, d.base].filter({ !$0.isEmpty }).count < 2 { d.top = []; d.base = []; d.heart = features(plain) }
        if d.top.isEmpty && d.heart.isEmpty && d.base.isEmpty {
            d.top = notes(html, from: "Top Notes", to: ["Middle Notes", "Base Notes"])
            d.heart = notes(html, from: "Middle Notes", to: ["Base Notes"])
            d.base = notes(html, from: "Base Notes", to: ["Vote for Ingredients", "Rating", "Performance", "Perfume Rating"])
        }
        if d.top.isEmpty && d.heart.isEmpty && d.base.isEmpty {
            d.heart = Array(noteLinks(html).prefix(20))
        }
        // Proper name from the heading: "Portrait of a Lady Frederic Malle for women" -> "Portrait of a Lady".
        if let h = html.firstMatch(of: /<h1[^>]*>([\s\S]{1,300}?)<\/h1>/) {
            var t = decodeEntities(String(h.1).replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression))
                .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
            for suffix in [" for women and men", " for women", " for men"] where t.hasSuffix(suffix) { t = String(t.dropLast(suffix.count)) }
            if let w = WebPerfume(fragranticaURL: url) {
                let house = w.house
                if let r = t.range(of: house, options: [.caseInsensitive, .backwards]), r.upperBound == t.endIndex {
                    t = String(t[..<r.lowerBound]).trimmingCharacters(in: .whitespaces)
                } else if let first = house.split(separator: " ").first, let r = t.range(of: " " + first, options: [.caseInsensitive, .backwards]) {
                    t = String(t[..<r.lowerBound]).trimmingCharacters(in: .whitespaces)
                }
            }
            if !t.isEmpty, t.count < 80 { d.name = t }
        }
        if let t = html.firstMatch(of: /<title>([^<]+)<\/title>/) {
            let title = decodeEntities(String(t.1))
            if let y = title.firstMatch(of: /(19|20)\d\d/) { d.year = Int(y.0) }
            if title.contains("for women and men") { d.audience = "Unisex" }
            else if title.contains("for women") { d.audience = "Feminine" }
            else if title.contains("for men") { d.audience = "Masculine" }
        }
        // "People who like this also like": names and links only.
        if let start = html.range(of: "People who like this also like") {
            let rest = html[start.upperBound...]
            let end = rest.range(of: "Find more recommendations")?.lowerBound ?? rest.index(rest.startIndex, offsetBy: min(20000, rest.count))
            var seen = Set<String>()
            for m in String(rest[..<end]).matches(of: /https?:\/\/www\.fragrantica\.com\/perfume\/[A-Za-z0-9_\-%.]+\/[A-Za-z0-9_\-%.]+-\d+\.html/) {
                let u = String(m.0)
                if u != url, seen.insert(u).inserted, let p = WebPerfume(fragranticaURL: u) { d.alsoLike.append(p) }
            }
        }
        // og:image is Fragrantica's summary graphic, not the bottle; keep it only to read the voting summary from.
        if let m = html.firstMatch(of: /property="og:image"\s+content="([^"]+)"/) { d.shareImage = String(m.1) }
        if let id = url.firstMatch(of: /-(\d+)\.html/) { d.photo = "https://fimgs.net/mdimg/perfume-thumbs/375x500.\(id.1).jpg" }
        return d
    }

    /// "Top notes are A, B and C; middle notes are …"
    private static func stated(_ tier: String, _ plain: String) -> [String] {
        let s = plain.replacingOccurrences(of: "\n", with: " ")
        guard let r = s.range(of: "\\b" + tier + "\\s+notes?\\s+(?:are|is)\\s+[^;.]{2,500}", options: [.regularExpression, .caseInsensitive]) else { return [] }
        return names(String(s[r]).replacingOccurrences(of: "^.*?notes?\\s+(?:are|is)\\s+", with: "", options: [.regularExpression, .caseInsensitive]))
    }
    /// Perfumes without a pyramid: "The fragrance features A, B and C."
    private static func features(_ plain: String) -> [String] {
        let s = plain.replacingOccurrences(of: "\n", with: " ")
        guard let r = s.range(of: "fragrance features\\s+[^;.]{2,500}", options: [.regularExpression, .caseInsensitive]) else { return [] }
        return names(String(String(s[r]).dropFirst(18)))
    }
    private static func names(_ list: String) -> [String] {
        var out: [String] = []
        for part in list.replacingOccurrences(of: "\\s+and\\s+", with: ",", options: .regularExpression).components(separatedBy: ",") {
            let n = part.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
            guard n.count > 1, n.count < 40, !out.contains(n) else { continue }
            guard n.split(separator: " ").count <= 5 else { return [] }
            out.append(n)
        }
        // Note names are capitalised, bar the odd "elemi"; ordinary prose isn't.
        guard out.filter({ $0.first?.isLowercase == false }).count * 2 > out.count else { return [] }
        out = out.map { $0.prefix(1).uppercased() + $0.dropFirst() }
        return Array(out.prefix(20))
    }

    private static func noteLinks(_ html: some StringProtocol) -> [String] {
        var out: [String] = []
        for m in String(html).matches(of: /<a[^>]+href="[^"]*\/notes\/[^"]+"[^>]*>([\s\S]{0,400}?)<\/a>/) {
            let name = decodeEntities(String(m.1).replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression))
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            if !name.isEmpty, name.count < 40, !out.contains(name) { out.append(name) }
        }
        return out
    }

    private static func notes(_ html: String, from: String, to: [String]) -> [String] {
        guard let start = html.range(of: from) else { return [] }
        let rest = html[start.upperBound...]
        let end = to.compactMap { rest.range(of: $0)?.lowerBound }.min() ?? rest.index(rest.startIndex, offsetBy: min(6000, rest.count))
        return Array(noteLinks(rest[..<end]).prefix(20))
    }

    /// Parfumo chart. Each entry links to /Perfumes/{House}/{Name}; the score and vote count follow the link.
    static func top(_ html: String) -> [CommunityService.TopEntry] {
        var out: [CommunityService.TopEntry] = []
        var seen = Set<String>()
        let pattern = /href="(?:https:\/\/www\.parfumo\.com)?(\/Perfumes\/([^"\/?#]+)\/([^"\/?#]+))"/
        let matches = Array(html.matches(of: pattern))
        for (k, m) in matches.enumerated() {
            let path = String(m.1)
            let houseRaw = String(m.2), nameRaw = String(m.3)
            if ["Tops", "Flops", "Trends", "New", "Discover", "Dupes"].contains(houseRaw) { continue }
            if seen.contains(path) { continue }
            // Look between this link and the next different perfume link for "8.9 ... 13333".
            let end = matches[(k + 1)...].first { String($0.1) != path }?.range.lowerBound ?? html.endIndex
            let chunk = text(String(html[m.range.upperBound..<end]))
            guard let sm = chunk.firstMatch(of: /(?:^|\s)(\d{1,2}\.\d)(?:\s|$)[\s\S]{0,40}?(\d[\d,]{0,7})(?:\s|$)/),
                  let score = Double(sm.1), score <= 10,
                  let votes = Int(sm.2.replacingOccurrences(of: ",", with: "")) else { continue }
            seen.insert(path)
            let name = Normal.pretty(nameRaw, sep: "_"), house = Normal.pretty(houseRaw, sep: "_")
            out.append(.init(rank: out.count + 1, name: decodeEntities(name), house: decodeEntities(house),
                             score: score, votes: votes, url: "https://www.parfumo.com" + path))
            if out.count >= 100 { break }
        }
        return out
    }

    /// Names and links from a brand listing page (no other content is read).
    static func range(_ html: String, house: String) -> CommunityService.RangePage {
        var byPath: [String: String] = [:]
        var order: [String] = []
        let pattern = /href="(?:https:\/\/www\.parfumo\.com)?(\/Perfumes\/([^"\/?#]+)\/([^"\/?#]+))"[^>]*>([\s\S]{0,300}?)<\/a>/
        for m in html.matches(of: pattern) {
            let path = String(m.1)
            if ["Tops", "Flops", "Trends", "New", "Discover", "Dupes"].contains(String(m.2)) { continue }
            let label = decodeEntities(String(m.4).replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression))
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            if byPath[path] == nil { order.append(path); byPath[path] = "" }
            if (byPath[path] ?? "").isEmpty, !label.isEmpty, label.count < 80 { byPath[path] = label }
        }
        let perfumes: [WebPerfume] = order.map { path in
            let slug = String(path.split(separator: "/").last ?? "")
            var name = byPath[path] ?? ""
            if name.isEmpty {
                name = (slug.removingPercentEncoding ?? slug).replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ")
            }
            return WebPerfume(name: name, house: house, parfumo: "https://www.parfumo.com" + path)
        }
        var total: Int?
        if let m = text(html).firstMatch(of: /of\s+([0-9,]+)/) { total = Int(m.1.replacingOccurrences(of: ",", with: "")) }
        return .init(perfumes: perfumes, total: total)
    }

    static func parfumo(_ html: String, url: String) -> ParfumoData {
        var d = ParfumoData(url: url)
        let plain = text(html)
        for label in ["Scent", "Longevity", "Sillage", "Bottle", "Value for money"] {
            let pattern = "(?m)^" + label + "\\s*\\n?\\s*([0-9]{1,2}\\.[0-9])\\s*\\n?\\s*([0-9,]+)\\s*Ratings"
            if let r = plain.range(of: pattern, options: .regularExpression) {
                let chunk = String(plain[r])
                let nums = chunk.matches(of: /([0-9][0-9.,]*)/).map { String($0.1) }
                if nums.count >= 2, let v = Double(nums[0]) {
                    d.scores.append(.init(label: label, value: v, votes: Int(nums[1].replacingOccurrences(of: ",", with: ""))))
                }
            }
        }
        if let m = plain.firstMatch(of: /Ranked\s+#?(\d+)\s+in\s+([^\n]{3,40})/) { d.ranking = "#\(m.1) in \(m.2)" }
        if let h = html.firstMatch(of: /<h1[^>]*>([\s\S]{1,300}?)<\/h1>/) {
            let t = decodeEntities(String(h.1).replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression))
                .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
            if !t.isEmpty, t.count < 80 { d.name = t }
        }
        if let m = html.firstMatch(of: /Release_Years\/(\d{4})/) { d.year = Int(m.1) }
        func lines(after heading: String, until stops: [String], max: Int) -> [String] {
            guard let r = plain.range(of: heading) else { return [] }
            var out: [String] = []
            for l in plain[r.upperBound...].split(separator: "\n") {
                let s = String(l)
                if stops.contains(where: { s.hasPrefix($0) }) || out.count >= max { break }
                if s.count < 32, s.rangeOfCharacter(from: .decimalDigits) == nil, !out.contains(s) { out.append(s) }
            }
            return out
        }
        d.top = lines(after: "Top Notes", until: ["Heart Notes", "Base Notes"], max: 15)
        d.heart = lines(after: "Heart Notes", until: ["Base Notes"], max: 15)
        d.base = lines(after: "Base Notes", until: ["Rating", "Ratings", "Scent", "Perfumer", "Reviews", "Statements", "Videos", "YouTube", "Photos"], max: 15)
        d.accords = lines(after: "Main accords", until: ["Fragrance Pyramid", "Top Notes", "Notes"], max: 6)
        return d
    }
}

// MARK: - Hidden browser fallback (bounded, never hangs)

@MainActor
final class BrowserLoader: NSObject, ObservableObject, WKNavigationDelegate {
    /// Fragrantica pages. The only one that may show a "are you human" check.
    static let shared = BrowserLoader(asks: true)
    /// Parfumo and brand lists, so they never hold up a Fragrantica page.
    static let second = BrowserLoader(asks: false)
    @Published var verifying = false
    let webView: WKWebView
    private let asks: Bool
    private var busy = false
    private var committed = false
    private var light: WKContentRuleList?

    private init(asks: Bool) {
        self.asks = asks
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: config)
        webView.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
        super.init()
        webView.navigationDelegate = self
        // Nobody looks at this page, so pictures, video and fonts aren't downloaded. A human check still gets everything it needs.
        let rules = #"[{"trigger":{"url-filter":".*","resource-type":["image","media","font"]},"action":{"type":"block"}},{"trigger":{"url-filter":"challenges\\.cloudflare\\.com"},"action":{"type":"ignore-previous-rules"}}]"#
        WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "aurae-light", encodedContentRuleList: rules) { [weak self] list, _ in
            guard let self, let list else { return }
            self.light = list
            self.webView.configuration.userContentController.add(list)
        }
    }

    private func setLight(_ on: Bool) {
        webView.configuration.userContentController.removeAllContentRuleLists()
        if on, let light { webView.configuration.userContentController.add(light) }
    }

    /// Waits its turn. An outdated request (you kept typing) gives up its place instead of holding the queue.
    private func enter() async -> Bool {
        while busy {
            if Task.isCancelled { return false }
            try? await Task.sleep(for: .milliseconds(60))
        }
        if Task.isCancelled { return false }
        busy = true
        return true
    }

    private func open(_ url: URL) {
        webView.stopLoading()
        committed = false
        webView.load(URLRequest(url: url))
    }

    /// Runs `js` on a page until it returns something. Stays on the page if it's already the one that's open.
    func rendered(_ url: URL, js: String, seconds: Int = 14) async -> String? {
        guard await enter() else { return nil }
        defer { busy = false }
        if !(committed && webView.url?.absoluteString == url.absoluteString) { open(url) }
        let end = Date().addingTimeInterval(Double(seconds))
        while Date() < end {
            if Task.isCancelled { webView.stopLoading(); return nil }
            if committed, let r = try? await webView.evaluateJavaScript(js) as? String, !r.isEmpty { return r }
            try? await Task.sleep(for: .milliseconds(180))
        }
        return nil
    }

    /// The page's text as soon as it has arrived, without waiting for adverts and widgets to finish.
    func html(_ url: URL) async throws -> String {
        guard await enter() else { throw CancellationError() }
        defer { busy = false }
        open(url)
        let read = "document.readyState === 'loading' ? '' : document.documentElement.outerHTML"
        let start = Date()
        var checked = false
        var arrived: Date?
        while Date().timeIntervalSince(start) < 16 {
            try? await Task.sleep(for: .milliseconds(120))
            guard committed, let h = try? await webView.evaluateJavaScript(read) as? String, h.count > 400 else { continue }
            if !CommunityService.isChallenge(h) {
                if arrived == nil { arrived = Date() }
                let wants = url.path.hasPrefix("/perfume/") && h.range(of: "(top|base) notes? (are|is)|fragrance features", options: [.regularExpression, .caseInsensitive]) == nil
                if !wants || Date().timeIntervalSince(arrived!) > 3 { return h }
                continue
            }
            checked = true
            if Date().timeIntervalSince(start) > 6 { break }      // most checks clear by themselves before this
        }
        guard checked else { throw CommunityError.timeout }
        guard asks else { throw CommunityError.blocked }
        // Give the person up to a minute to pass the check in the sheet.
        setLight(false)
        webView.reload()
        verifying = true
        defer { verifying = false; setLight(true) }
        for _ in 0..<120 where verifying {
            try? await Task.sleep(for: .milliseconds(500))
            if let h = try? await webView.evaluateJavaScript(read) as? String, h.count > 400, !CommunityService.isChallenge(h) { return h }
        }
        throw CommunityError.blocked
    }

    nonisolated func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        MainActor.assumeIsolated { self.committed = true }
    }
}


/// Keeps the fallback browser inside the window (invisible) so pages run normally.
struct BrowserHost: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.isUserInteractionEnabled = false
        v.backgroundColor = .clear
        attach(to: v)
        return v
    }
    func updateUIView(_ uiView: UIView, context: Context) {
        if !BrowserLoader.shared.verifying { attach(to: uiView) }
    }
    private func attach(to v: UIView) {
        let other = BrowserLoader.second.webView
        if other.superview !== v { other.removeFromSuperview(); v.addSubview(other) }
        let wv = BrowserLoader.shared.webView
        guard wv.superview !== v else { return }
        wv.removeFromSuperview()
        wv.frame = v.bounds.isEmpty ? CGRect(x: 0, y: 0, width: 390, height: 844) : v.bounds
        wv.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        v.addSubview(wv)
    }
}

/// Shown only if a site asks for a "verify you're human" check; done once, the cookie is kept.
struct VerificationSheet: View {
    @ObservedObject var loader = BrowserLoader.shared
    var body: some View {
        NavigationStack {
            VisibleWebView(webView: loader.webView)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle("Quick check")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) { Button("Done") { loader.verifying = false } }
                }
                .safeAreaInset(edge: .top) {
                    Text("The site wants to confirm you're a person. Complete it once and Aurae carries on.")
                        .font(Theme.label(13)).foregroundStyle(Theme.muted)
                        .padding(.horizontal, 16).padding(.vertical, 8)
                }
        }
    }
}

private struct VisibleWebView: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        webView.removeFromSuperview()
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        webView.frame = v.bounds
        v.addSubview(webView)
        return v
    }
    func updateUIView(_ uiView: UIView, context: Context) {}
}

// MARK: - Fragrantica wearer votes (seasons, longevity, sillage, gender, value)


extension CommunityService {
    /// Fragrantica fills its voting widgets with scripts after the page loads, so they're read from the
    /// rendered page; if that fails, the figures are read from the site's own summary image instead.
    func fragranticaVotes(_ base: FragranticaData) async -> FragranticaData {
        if base.hasPerformance { return base }
        var d = base
        if let u = URL(string: base.url), let json = await BrowserLoader.shared.rendered(u, js: VotesReader.js, seconds: 9),
           let v = try? JSONDecoder().decode(VotesReader.Result.self, from: Data(json.utf8)) {
            d.seasons = v.seasons.compactMap { s in s.value.map { Weighted(name: s.name, strength: $0) } }
            d.longevity = v.longevity; d.sillage = v.sillage; d.gender = v.gender; d.value = v.value
        }
        if (d.top + d.heart + d.base).isEmpty, let u = URL(string: base.url),
           let page = await BrowserLoader.shared.rendered(u, js: "document.documentElement.outerHTML", seconds: 2) {
            let late = Parse.fragrantica(page, url: base.url)
            d.top = late.top; d.heart = late.heart; d.base = late.base
            Demo.log("late notes \(d.top.count)/\(d.heart.count)/\(d.base.count)")
            if let r = page.range(of: "top notes", options: .caseInsensitive) { Demo.log("seen: " + Parse.text(String(page[r.lowerBound...].prefix(1500))).prefix(300).replacingOccurrences(of: "\n", with: "|")) }
        }
        if !d.hasPerformance { d = await fragranticaSummary(d) }
        if d.hasPerformance { CommunityCache.set("f|" + d.url, d) }
        return d
    }

    /// Seasons, longevity and sillage read from the site's own summary picture: one small download.
    func fragranticaSummary(_ base: FragranticaData) async -> FragranticaData {
        guard let img = base.shareImage, let u = URL(string: img), let (data, _) = try? await URLSession.shared.data(from: u) else { return base }
        var d = base
        let ocr = VotesReader.fromImage(data)
        d.seasons = ocr.seasons
        d.longevitySummary = ocr.longevity
        d.sillageSummary = ocr.sillage
        return d
    }
}

enum VotesReader {
    struct Season: Codable { let name: String; let value: Double? }
    struct Result: Codable {
        var seasons: [Season] = []
        var longevity: [Vote] = []
        var sillage: [Vote] = []
        var gender: [Vote] = []
        var value: [Vote] = []
    }

    /// Reads only labels and their vote numbers/percentages from the rendered page.
    static let js = #"""
    (() => {
      const leaves = [...document.querySelectorAll('body *')].filter(e => e.children.length === 0);
      const txt = e => (e.textContent || '').trim().toLowerCase();
      const after = (a, b) => !!(a.compareDocumentPosition(b) & Node.DOCUMENT_POSITION_FOLLOWING);
      const widthNear = el => {
        let p = el;
        for (let i = 0; i < 4 && p; i++, p = p.parentElement) {
          for (const b of p.querySelectorAll('[style*="width"]')) {
            const m = (b.getAttribute('style') || '').match(/width:\s*([\d.]+)%/);
            if (m) return parseFloat(m[1]);
          }
        }
        return null;
      };
      const countNear = (el, label) => {
        let p = el.parentElement;
        for (let i = 0; i < 3 && p; i++, p = p.parentElement) {
          const t = (p.innerText || '').toLowerCase().replace(label, ' ').replace(/,/g, '');
          const m = t.match(/(\d+)/);
          if (m) return parseInt(m[1]);
        }
        return null;
      };
      const group = (heading, labels) => {
        const h = leaves.find(e => txt(e) === heading);
        if (!h) return [];
        const res = [];
        for (const l of labels) {
          const el = leaves.find(e => txt(e) === l && after(h, e));
          if (!el) continue;
          const c = countNear(el, l);
          if (c !== null) res.push({ label: l, count: c });
        }
        return res.length >= 2 ? res : [];
      };
      const out = {
        seasons: ['winter', 'spring', 'summer', 'fall', 'day', 'night'].map(s => {
          const el = leaves.find(e => txt(e) === s);
          return { name: s, value: el ? widthNear(el) : null };
        }).filter(s => s.value !== null),
        longevity: group('longevity', ['very weak', 'weak', 'moderate', 'long lasting', 'eternal']),
        sillage: group('sillage', ['intimate', 'moderate', 'strong', 'enormous']),
        gender: group('gender', ['female', 'more female', 'unisex', 'more male', 'male']),
        value: group('price value', ['way overpriced', 'overpriced', 'ok', 'good value', 'great value'])
      };
      const any = out.seasons.length || out.longevity.length || out.sillage.length;
      return any ? JSON.stringify(out) : '';
    })()
    """#

    /// Text recognition on Fragrantica's summary image: season percentages, longevity hours, sillage word.
    static func fromImage(_ data: Data) -> (seasons: [Weighted], longevity: String?, sillage: String?) {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return ([], nil, nil) }
        let req = VNRecognizeTextRequest()
        req.recognitionLevel = .accurate
        req.usesLanguageCorrection = false
        try? VNImageRequestHandler(cgImage: img).perform([req])
        let lines = (req.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        let text = lines.joined(separator: "\n")
        var seasons: [Weighted] = []
        for name in ["Winter", "Spring", "Summer", "Autumn", "Fall", "Day", "Night"] {
            if let r = text.range(of: name + #"\s*:?\s*(\d{1,3})\s*%"#, options: [.regularExpression, .caseInsensitive]),
               let n = String(text[r]).firstMatch(of: /(\d{1,3})/), let v = Double(n.1) {
                seasons.append(Weighted(name: name == "Autumn" ? "fall" : name.lowercased(), strength: v))
            }
        }
        var longevity: String?
        if let m = text.firstMatch(of: /(\d+(?:[.,]\d)?)\s*h\b/) { longevity = "\(m.1) h" }
        var sillage: String?
        for w in ["Enormous", "Strong", "Moderate", "Intimate"] where text.localizedCaseInsensitiveContains(w) {
            sillage = w; break
        }
        return (seasons, longevity, sillage)
    }
}
