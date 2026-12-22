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

    /// How well a found (name, house) matches the one we want. 0 = no match.
    static func match(_ name: String, _ house: String, want wn: String, _ wh: String) -> Int {
        let n = words(name), h = words(house), a = words(wn), b = words(wh)
        var s = 0
        if n == a { s += 10 } else if n.hasPrefix(a) || a.hasPrefix(n) { s += 6 } else if n.contains(a) || a.contains(n) { s += 3 }
        let hw = Set(h.split(separator: " ")), bw = Set(b.split(separator: " "))
        if h == b { s += 6 } else if !hw.isDisjoint(with: bw) { s += 3 }
        for flanker in ["intense", "extrait", "parfum", "elixir", "absolu", "sport", "night", "noir", "eau fraiche", "privee"] {
            if n.contains(flanker) != a.contains(flanker) { s -= 2 }
        }
        return n.isEmpty ? 0 : max(0, s)
    }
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
    private static let maxAge: TimeInterval = 7 * 24 * 3600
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
    static func get<T: Codable>(_ key: String, _ type: T.Type) -> T? {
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

    /// Page HTML, directly or (if the site blocks plain requests) through the hidden browser.
    func html(_ url: URL, allowBrowser: Bool = true) async throws -> String {
        let key = url.absoluteString
        if let t = inflight[key] { return try await t.value }
        let task = Task<String, Error> {
            do {
                let (data, resp) = try await session.data(from: url)
                let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
                let body = String(decoding: data, as: UTF8.self)
                if (200..<300).contains(code), !Self.isChallenge(body) { return body }
                if code == 404 { throw CommunityError.notFound }
            } catch let e as CommunityError {
                throw e
            } catch {
                // fall through to the browser
            }
            guard allowBrowser, !Background.quiet else { throw CommunityError.blocked }
            return try await BrowserLoader.shared.html(url)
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
            if CommunityCache.get(k, CommunityLinksFound.self) == nil {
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
                  let page = try? await html(u) else { continue }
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
        let h = Self.underscored(house)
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
            if let hit = r.perfumes.first(where: { Normal.match($0.name, house, want: name, house) >= 10 }) { return hit.parfumo }
            if r.perfumes.count < 20 { return nil }
        }
        return nil
    }

    /// Finds the two site pages for a known perfume.
    func links(name: String, house: String) async -> CommunityLinksFound {
        let key = "links|" + Normal.key(name, house)
        if let c = CommunityCache.get(key, CommunityLinksFound.self), c.fragrantica != nil, c.parfumo != nil { return c }
        var cached = CommunityCache.get(key, CommunityLinksFound.self) ?? CommunityLinksFound()

        // 1. Brand pages: direct, complete, no search engine.
        if cached.fragrantica == nil {
            let index = await fragranticaIndex(house: house)
            if let best = index.map({ ($0, Normal.match($0.name, house, want: name, house)) }).filter({ $0.1 >= 10 }).max(by: { $0.1 < $1.1 })?.0 {
                cached.fragrantica = best.fragrantica
            }
        }
        if cached.parfumo == nil {
            if let p = await parfumoDirect(name: name, house: house) {
                cached.parfumo = p
            } else if let p = await parfumoFromRange(name: name, house: house) {
                cached.parfumo = p
            }
        }
        if cached.fragrantica != nil && cached.parfumo != nil {
            CommunityCache.set(key, cached)
            return cached
        }

        // 2. Search engines for whatever is still missing.
        var hits = await webSearch("\(name) \(house)")
        if !hits.contains(where: { $0.fragrantica != nil && Normal.match($0.name, $0.house, want: name, house) >= 9 }) {
            hits += await fallbackEngines("\(name) \(house) site:fragrantica.com/perfume")
            hits += await fragranticaSiteSearch("\(name) \(house)")
        }
        if !hits.contains(where: { $0.parfumo != nil && Normal.match($0.name, $0.house, want: name, house) >= 9 }) {
            hits += await fallbackEngines("\(name) \(house) site:parfumo.com/Perfumes")
        }
        func best(_ list: [WebPerfume]) -> WebPerfume? {
            list.map { ($0, Normal.match($0.name, $0.house, want: name, house)) }
                .filter { $0.1 >= 9 }
                .max { $0.1 < $1.1 }?.0
        }
        var result = CommunityLinksFound(
            fragrantica: cached.fragrantica ?? best(hits.filter { $0.fragrantica != nil })?.fragrantica,
            parfumo: cached.parfumo ?? best(hits.filter { $0.parfumo != nil })?.parfumo
        )
        if let f = result.fragrantica { learn(fromFragranticaURL: f) }
        // Parfumo addresses are predictable; try the direct one if search missed it.

        let old = CommunityCache.get(key, CommunityLinksFound.self)
        result.fragrantica = result.fragrantica ?? old?.fragrantica
        result.parfumo = result.parfumo ?? old?.parfumo
        if result.fragrantica != nil || result.parfumo != nil { CommunityCache.set(key, result) }
        return result
    }

    /// Saves a page the person picked by hand.
    func setLink(name: String, house: String, fragrantica: String? = nil, parfumo: String? = nil) {
        let key = "links|" + Normal.key(name, house)
        var l = CommunityCache.get(key, CommunityLinksFound.self) ?? CommunityLinksFound()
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

    func fragrantica(_ url: String) async throws -> FragranticaData {
        if let c = CommunityCache.get("f|" + url, FragranticaData.self), c.name != nil { return c }
        guard let u = URL(string: url) else { throw CommunityError.notFound }
        let html = try await html(u)
        let d = Parse.fragrantica(html, url: url)
        guard d.rating != nil || !d.accords.isEmpty else { throw CommunityError.unreadable }
        CommunityCache.set("f|" + url, d)
        return d
    }

    func parfumo(_ url: String) async throws -> ParfumoData {
        if let c = CommunityCache.get("p|" + url, ParfumoData.self), c.name != nil { return c }
        guard let u = URL(string: url) else { throw CommunityError.notFound }
        let html = try await html(u)
        let d = Parse.parfumo(html, url: url)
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
        d.top = notes(html, from: "Top Notes", to: ["Middle Notes", "Base Notes"])
        d.heart = notes(html, from: "Middle Notes", to: ["Base Notes"])
        d.base = notes(html, from: "Base Notes", to: ["Vote for Ingredients", "Rating", "Performance", "Perfume Rating"])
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
        d.base = lines(after: "Base Notes", until: ["Rating", "Ratings", "Scent", "Perfumer", "Reviews", "Statements"], max: 15)
        d.accords = lines(after: "Main accords", until: ["Fragrance Pyramid", "Top Notes", "Notes"], max: 6)
        return d
    }
}

// MARK: - Hidden browser fallback (bounded, never hangs)

@MainActor
final class BrowserLoader: NSObject, ObservableObject, WKNavigationDelegate {
    static let shared = BrowserLoader()
    @Published var verifying = false
    let webView: WKWebView
    private var finish: CheckedContinuation<Void, Never>?
    private var busy = false

    private override init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: config)
        webView.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
        super.init()
        webView.navigationDelegate = self
    }

    /// Loads a page with scripts running and polls `js` until it returns a non-empty string.
    func rendered(_ url: URL, js: String, seconds: Int = 14) async -> String? {
        // An outdated request (you kept typing) gives up its place instead of holding the queue.
        while busy {
            if Task.isCancelled { return nil }
            try? await Task.sleep(for: .milliseconds(100))
        }
        if Task.isCancelled { return nil }
        busy = true
        defer { busy = false }
        webView.stopLoading()
        webView.load(URLRequest(url: url))
        for _ in 0..<(seconds * 3) {
            try? await Task.sleep(for: .milliseconds(333))
            if Task.isCancelled { webView.stopLoading(); return nil }
            if let r = try? await webView.evaluateJavaScript(js) as? String, !r.isEmpty { return r }
        }
        return nil
    }

    func html(_ url: URL) async throws -> String {
        while busy { try await Task.sleep(for: .milliseconds(200)) }
        busy = true
        defer { busy = false }
        webView.load(URLRequest(url: url))
        await withTaskGroup(of: Void.self) { g in
            g.addTask { @MainActor in await withCheckedContinuation { self.finish = $0 } }
            g.addTask { @MainActor in
                try? await Task.sleep(for: .seconds(12))
                self.resumeFinish()
            }
            await g.next()
            self.resumeFinish()
            g.cancelAll()
        }
        for i in 0..<16 {
            let h = (try? await webView.evaluateJavaScript("document.documentElement.outerHTML") as? String) ?? ""
            if !h.isEmpty && !CommunityService.isChallenge(h) { return h }
            if i == 3 { verifying = true }
            if i > 3 && !verifying { break }
            try await Task.sleep(for: .seconds(1))
        }
        // Give the person up to a minute to pass the check in the sheet.
        for _ in 0..<60 where verifying {
            try await Task.sleep(for: .seconds(1))
            let h = (try? await webView.evaluateJavaScript("document.documentElement.outerHTML") as? String) ?? ""
            if !h.isEmpty && !CommunityService.isChallenge(h) { verifying = false; return h }
        }
        verifying = false
        throw CommunityError.blocked
    }

    private func resumeFinish() {
        finish?.resume()
        finish = nil
    }

    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in self.resumeFinish() }
    }
    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor in self.resumeFinish() }
    }
    nonisolated func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor in self.resumeFinish() }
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
        if let u = URL(string: base.url), let json = await BrowserLoader.shared.rendered(u, js: VotesReader.js),
           let v = try? JSONDecoder().decode(VotesReader.Result.self, from: Data(json.utf8)) {
            d.seasons = v.seasons.compactMap { s in s.value.map { Weighted(name: s.name, strength: $0) } }
            d.longevity = v.longevity; d.sillage = v.sillage; d.gender = v.gender; d.value = v.value
        }
        if !d.hasPerformance, let img = base.shareImage, let u = URL(string: img) {
            if let (data, _) = try? await URLSession.shared.data(from: u) {
                let ocr = VotesReader.fromImage(data)
                d.seasons = ocr.seasons
                d.longevitySummary = ocr.longevity
                d.sillageSummary = ocr.sillage
            }
        }
        if d.hasPerformance { CommunityCache.set("f|" + d.url, d) }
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
