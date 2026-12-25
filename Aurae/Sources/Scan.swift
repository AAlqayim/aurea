import SwiftUI
import Vision
import VisionKit
import AVFoundation
import PhotosUI

// MARK: - From a barcode or a label to a perfume

/// Turns what a camera sees into perfumes. Pictures are read on the phone; only a barcode's number, or the words read, are looked up.
enum Recognise {
    /// Words shops and boxes add that aren't part of a perfume's name.
    private static let noise: Set<String> = [
        "ml", "oz", "fl", "floz", "g", "spray", "vapo", "vaporisateur", "natural", "naturel", "eau", "de", "parfum", "toilette", "cologne", "edp", "edt", "edc", "extrait",
        "perfume", "perfumes", "parfums", "fragrance", "fragrances", "for", "men", "women", "man", "woman", "mens", "womens", "unisex", "him", "her", "ladies", "pour",
        "by", "the", "of", "and", "a", "an", "with", "in", "at", "from", "new", "tester", "original", "genuine", "authentic", "sealed", "box", "boxed", "bottle", "gift", "set", "size", "brand",
        "buy", "online", "shop", "store", "price", "best", "sale", "offer", "cheap", "free", "shipping", "delivery", "ean", "upc", "gtin", "barcode", "code", "sku", "lookup", "search",
        "amazon", "ebay", "christian", "cologne", "essential", "oil", "ethanol", "ingredients", "batch", "exp", "lot", "collection", "collections", "bahrain", "kuwait", "saudi", "arabia", "oman", "qatar", "dubai", "com", "www", "uk", "usa", "uae", "eu", "ae", "de", "fr", "it", "paris", "london", "made", "france", "italy", "3", "4", "100ml", "50ml", "vol", "alcohol", "alc", "beauty"]

    /// "Eau Sauvage" is a name of its own, not "Sauvage" with a stray word, so such an "eau" stays joined to what follows.
    static func words(_ s: String) -> [String] {
        var out: [String] = [], joining = false
        let w = Normal.words(s).split(separator: " ").map(String.init)
        for (i, x) in w.enumerated() {
            if joining { out.append("eau" + x); joining = false }
            else if x == "eau", i + 1 < w.count, !["de", "parfum", "toilette", "cologne", "spray"].contains(w[i + 1]) { joining = true }
            else { out.append(x) }
        }
        return out
    }
    /// The same words as someone would type them.
    private static func typed(_ w: some Sequence<String>) -> String { w.map { $0.count > 5 && $0.hasPrefix("eau") ? "eau " + $0.dropFirst(3) : $0 }.joined(separator: " ") }
    static func telling(_ s: String) -> [String] {
        words(s).filter { !noise.contains($0) && !($0.first?.isNumber == true && ($0.hasSuffix("ml") || $0.hasSuffix("oz"))) && !($0.count >= 6 && $0.allSatisfy(\.isNumber)) }
    }

    /// Copies often misspell the name ("Savage", "Suavage") and cameras misread letters, so labels get more slack than shop listings.
    private static func same(_ a: String, _ b: String, loose: Bool = false) -> Bool {
        if a == b || Normal.oneLetterApart(a, b) { return true }
        guard loose, min(a.count, b.count) >= 5, abs(a.count - b.count) <= 2 else { return false }
        return distance(Array(a), Array(b)) <= (min(a.count, b.count) >= 8 ? 2 : 1)
    }
    /// Letters to change, add, drop or swap.
    private static func distance(_ a: [Character], _ b: [Character]) -> Int {
        var d = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in 0...a.count { d[i][0] = i }
        for j in 0...b.count { d[0][j] = j }
        for i in 1...a.count { for j in 1...b.count {
            d[i][j] = min(d[i-1][j] + 1, d[i][j-1] + 1, d[i-1][j-1] + (a[i-1] == b[j-1] ? 0 : 1))
            if i > 1, j > 1, a[i-1] == b[j-2], a[i-2] == b[j-1] { d[i][j] = min(d[i][j], d[i-2][j-2] + 1) }
        } }
        return d[a.count][b.count]
    }

    /// What follows "inspired by" and the like: the original a copy is modelled on.
    private static let nods = "(?:inspired by|inspiration of|inspired from|impression of|our version of|version of|alternative to|alternative for|dupe of|dupe for|clone of|copy of|similar to|smells like|compared? to|reminiscent of|reminds (?:me|you|us) of|twin of|versus|vs\\.?)"
    static func originals(in text: String) -> [String] {
        let s = text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        guard let r = try? NSRegularExpression(pattern: nods + "[: ]+([^.;|()!?\\n]{3,60})", options: .caseInsensitive) else { return [] }
        return r.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { Range($0.range(at: 1), in: s).map { String(s[$0]) } }
    }

    /// Houses that mostly make perfumes modelled on famous ones, where the comparison is worth showing.
    private static let inspired: Set<String> = ["lattafa", "alhambra", "armaf", "afnan", "zaafaran", "zimaya", "emper", "khadlaj", "riiffs", "nusuk", "milestone", "rasasi", "haramain", "grandeur", "asdaaf", "volare", "dossier", "oakcha", "rayhaan", "bharara", "ajyad", "vurv", "fragrance", "avenue", "corner", "broca", "orchid", "smart", "rehab", "wataniah", "dua", "alt", "zara"]
    static func isInspiredHouse(_ house: String) -> Bool {
        let w = Set(words(house))
        for (a, b) in [("fragrance", "world"), ("french", "avenue"), ("paris", "corner"), ("rue", "broca"), ("gulf", "orchid"), ("smart", "collection"), ("al", "rehab")] where w.contains(a) && w.contains(b) { return true }
        return !w.isDisjoint(with: inspired.subtracting(["fragrance", "avenue", "corner", "broca", "orchid", "smart"]))
    }

    /// Comparisons that are common knowledge, so they need no search. (words of the copy's name, house word, original, its house)
    private static let wellKnown: [(String, String, String, String)] = [
        ("khamrah", "lattafa", "Angels' Share", "Kilian Paris"), ("asad", "lattafa", "Sauvage Elixir", "Dior"),
        ("fakhar black", "lattafa", "Y Eau de Parfum", "Yves Saint Laurent"), ("badee al oud oud for glory", "lattafa", "Oud for Greatness", "Initio"),
        ("oud for glory", "lattafa", "Oud for Greatness", "Initio"), ("ana abiyedh rouge", "lattafa", "Baccarat Rouge 540", "Maison Francis Kurkdjian"),
        ("club de nuit intense man", "armaf", "Aventus", "Creed"), ("club de nuit sillage", "armaf", "Silver Mountain Water", "Creed"),
        ("club de nuit milestone", "armaf", "Millesime Imperial", "Creed"), ("club de nuit untold", "armaf", "Baccarat Rouge 540", "Maison Francis Kurkdjian"),
        ("9 pm", "afnan", "Ultra Male", "Jean Paul Gaultier"), ("9pm", "afnan", "Ultra Male", "Jean Paul Gaultier"), ("supremacy silver", "afnan", "Aventus", "Creed"),
        ("baroque rouge 540", "alhambra", "Baccarat Rouge 540", "Maison Francis Kurkdjian"), ("kismet angel", "alhambra", "Angels' Share", "Kilian Paris"),
        ("salvo", "alhambra", "Sauvage", "Dior"), ("lovely cherie", "alhambra", "Lost Cherry", "Tom Ford"), ("jean lowe immortel", "alhambra", "L'Immensite", "Louis Vuitton"),
        ("barakkat rouge 540", "world", "Baccarat Rouge 540", "Maison Francis Kurkdjian")]

    /// The famous perfume shops and reviewers most often compare this one to. Needs at least two of them to agree.
    @MainActor
    static func comparedTo(_ name: String, _ house: String) async -> SearchHit? {
        let key = "compared|" + Normal.key(name, house)
        var w = CommunityCache.get(key, WebPerfume.self, maxAge: 60 * 24 * 3600)
        let n = [" eau de parfum", " eau de toilette", " edp", " edt", " perfume"].reduce(Normal.words(name)) { $0.replacingOccurrences(of: $1, with: "") }
        if let k = wellKnown.first(where: { $0.0 == n && words(house).contains($0.1) }) { w = WebPerfume(name: k.2, house: k.3) }
        if w == nil {
            let own = Set(telling(name) + telling(house))
            async let one = CommunityService.shared.talk(about: "\(name) \(house) inspired by which perfume")
            async let two = CommunityService.shared.talk(about: "\(name) \(house) dupe of")
            let text = await one + " | " + two
            // First, the well-known perfumes named beside it: several results naming the same one settle it.
            let pieces = Set(text.components(separatedBy: " | ").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { $0.count > 12 })
            var named: [(Perfume, Int)] = []
            for p in Catalog.shared.perfumes {
                let h = Catalog.shared.brandName(p), n = telling(p.name)
                guard !isInspiredHouse(h), Normal.match(p.name, h, want: name, house) < Normal.accept, !Set(n).isSubset(of: own) else { continue }
                let hits = pieces.filter { t in
                    guard let s = score(p.name, h, in: t, strict: false) else { return false }
                    return n.count >= 2 || s.points >= 14      // one-word names need their house beside them
                }.count
                if hits >= 3 { named.append((p, hits)) }
            }
            named.sort { $0.1 > $1.1 }
            Demo.log("talk \(name): \(text.count) letters, \(pieces.count) pieces, named \(named.prefix(3).map { "\($0.0.name) \($0.1)" }), said \(originals(in: text).prefix(8))")
            if let top = named.first, named.count == 1 || top.1 >= named[1].1 * 2 {
                let w = WebPerfume(name: top.0.name, house: Catalog.shared.brandName(top.0))
                CommunityCache.set(key, w)
                return SearchHit(id: w.id, name: w.name, house: w.house, local: top.0)
            }
            let said = originals(in: text).filter { !$0.localizedCaseInsensitiveContains("which perfume") && !$0.localizedCaseInsensitiveContains("DuckDuckGo") && !telling($0).filter { $0 != "search" }.isEmpty && !Set(telling($0)).isSubset(of: own) }
            guard said.count >= 2 else { return nil }
            var counts: [String: Int] = [:]
            for t in said { for x in Set(telling(t)) where !own.contains(x) { counts[x, default: 0] += 1 } }
            let popular = said.map { t in telling(t).filter { (counts[$0] ?? 0) >= 2 } }.filter { !$0.isEmpty }
                .max { a, b in a.prefix(5).reduce(0) { $0 + (counts[$1] ?? 0) } < b.prefix(5).reduce(0) { $0 + (counts[$1] ?? 0) } }
            guard let popular else { return nil }
            let q = typed(popular.prefix(5))
            let found = await perfumes(from: [q] + said, queries: [q, typed(popular.prefix(3))], strict: false, loose: false)
            func votes(_ h: SearchHit) -> Int { said.filter { score(h.name, h.house, in: $0, strict: false) != nil }.count }
            let best = found.filter { !isInspiredHouse($0.house) && Normal.match($0.name, $0.house, want: name, house) < Normal.accept }
                .map { ($0, votes($0)) }.filter { $0.1 >= 2 }.max { $0.1 < $1.1 }
            guard let best else { return nil }
            w = best.0.web ?? WebPerfume(name: best.0.name, house: best.0.house)
            CommunityCache.set(key, w!)
        }
        guard let w else { return nil }
        if let p = Catalog.shared.perfumes.first(where: { Normal.match($0.name, Catalog.shared.brandName($0), want: w.name, w.house) >= Normal.certain }) {
            return SearchHit(id: w.id, name: p.name, house: Catalog.shared.brandName(p), local: p)
        }
        return SearchHit(id: w.id, name: w.name, house: w.house, web: w)
    }

    /// How well a perfume fits some text. Every word of its name must be there; words left over count against it.
    static func score(_ name: String, _ house: String, in text: String, strict: Bool, loose: Bool = false) -> (points: Int, exact: Bool)? {
        func same(_ a: String, _ b: String) -> Bool { Self.same(a, b, loose: loose) }
        let t = words(text), h = Set(telling(house))
        var n = telling(name).filter { !h.contains($0) }
        if n.isEmpty { n = telling(name) }
        if n.isEmpty { n = words(name) }
        guard !n.isEmpty, n.allSatisfy({ w in t.contains { same($0, w) } }) else { return nil }
        var s = min(n.count, 4) * 10 - n.filter { !t.contains($0) }.count      // a perfect spelling beats a near one
        let houseSeen = h.contains { w in t.contains { same($0, w) } }
        s += houseSeen ? 8 : -5
        let left = Set(telling(text)).filter { w in !w.allSatisfy(\.isNumber) && !n.contains { same($0, w) } && !h.contains(w) }
        s -= (strict ? min(left.count, 4) * 3 : 0) + left.filter { Normal.flankers.contains($0) }.count * 4
        // Eau de Parfum and Eau de Toilette can be listed separately.
        let full = " " + t.joined(separator: " ") + " ", own = " " + words(name).joined(separator: " ") + " "
        for (long, short) in [("eau de parfum", "edp"), ("eau de toilette", "edt"), ("extrait", "extrait")] {
            let inText = full.contains(" \(long) ") || full.contains(" \(short) "), inName = own.contains(" \(long) ") || own.contains(" \(short) ")
            if inName { s += inText ? 3 : -4 }
        }
        // "For men" on a label rules out the women's version of the same name.
        let w = Set(words(name)), men: Set<String> = ["men", "man", "homme", "him"], women: Set<String> = ["women", "woman", "femme", "her"], tw = Set(t)
        if !w.isDisjoint(with: men), !tw.isDisjoint(with: women), tw.isDisjoint(with: men) { s -= 5 }
        if !w.isDisjoint(with: women), !tw.isDisjoint(with: men), tw.isDisjoint(with: women) { s -= 5 }
        // Shops that fill their own bottles leave the house out; a full name of two words or more still settles it.
        return (s, left.isEmpty && (houseSeen || n.count >= 2))
    }

    /// Houses that shops usually copy, to choose between perfumes that share a name.
    private static let copied: Set<String> = ["dior", "chanel", "vuitton", "gaultier", "creed", "xerjoff", "kilian", "ford", "kurkdjian", "marly", "initio", "armani", "versace", "gucci", "hermes", "laurent", "rabanne", "givenchy", "valentino", "prada", "burberry", "guerlain", "lancome", "mancera", "montale", "nishane", "amouage", "byredo", "labo", "margiela", "roja", "tiziana", "bvlgari", "cartier", "boss", "azzaro", "mugler", "viktor", "narciso", "carolina", "dolce", "malle", "penhaligon", "memo", "parma", "kayali", "bdk", "sospiro", "malone"]
    private static func famous(_ house: String) -> Bool { !copied.isDisjoint(with: words(house)) }

    /// Perfumes that fit any of the texts, best first. The first text is the cleanest: a perfume that accounts for all of it ends the search.
    @MainActor
    static func perfumes(from texts: [String], queries: [String], strict: Bool, loose: Bool, exactly: [String]? = nil, sure: Int = 0) async -> [SearchHit] {
        var found: [String: (hit: SearchHit, score: Int)] = [:]
        var order: [String: Int] = [:]      // search engines list the best known first, which settles ties
        var exact = false
        func consider(_ hit: SearchHit) {
            if (exactly ?? Array(texts.prefix(1))).contains(where: { score(hit.name, hit.house, in: $0, strict: true, loose: loose)?.exact == true }) { exact = true }
            let marks = texts.compactMap { score(hit.name, hit.house, in: $0, strict: strict, loose: loose)?.points }
            guard let best = marks.max() else { return }
            let total = best + min(marks.count, 4) + (hit.local != nil ? 1 : 0)
            // The same perfume from two places is one answer; Aurae's own page comes first.
            if let k = found.first(where: { Normal.match($0.value.hit.name, $0.value.hit.house, want: hit.name, hit.house) >= Normal.certain })?.key {
                if found[k]!.hit.local == nil, hit.local != nil { found[k] = nil } else { found[k]!.score = max(found[k]!.score, total); return }
            }
            found[hit.id] = (hit, total + (loose && famous(hit.house) ? 2 : 0))
            order[hit.id] = order[hit.id] ?? order.count
        }
        for p in Catalog.shared.perfumes {
            let house = Catalog.shared.brandName(p)
            consider(SearchHit(id: Normal.key(p.name, house), name: p.name, house: house, local: p))
        }
        for (i, q) in queries.prefix(5).enumerated() where q.count >= 3 && !exact {
            var done = false
            func add(_ list: [WebPerfume]) { for w in list { consider(SearchHit(id: w.id, name: w.name, house: w.house, web: w)) } }
            let web = Task { @MainActor in
                add(await CommunityService.shared.webSearch(q) { partial in add(partial) })
                done = true
            }
            let live = Task { @MainActor in
                for r in (try? await ScentoAPI.shared.search(q, kind: "any").detail.matches) ?? [] where (r.kind ?? "perfume") == "perfume" {
                    consider(SearchHit(id: Normal.key(r.name, r.house ?? ""), name: r.name, house: r.house ?? "", scento: r))
                }
            }
            // Stop as soon as the answer is clear. "Khamrah" alone isn't clear when the box says "Khamrah Dukhan".
            let start = Date()
            while !done, !exact, !Task.isCancelled {
                let waited = Date().timeIntervalSince(start)
                if waited > (loose ? 7 : 11) { break }
                try? await Task.sleep(for: .milliseconds(80))
            }
            web.cancel(); live.cancel()
            // A misspelled name finds nothing by exact words; the site's own search forgives spelling.
            if loose, !exact, (found.values.map(\.score).max() ?? 0) < 17 { add(await CommunityService.shared.fragranticaSiteSearch(q)) }
            if Task.isCancelled { return [] }
            // A line that is surely the name needs no second opinion from the shop's own wording.
            if (found.values.map(\.score).max() ?? 0) >= (i < sure ? 5 : 17) { break }
        }
        return found.values.filter { $0.score >= 5 }.sorted { ($0.score, order[$1.hit.id] ?? 0) > ($1.score, order[$0.hit.id] ?? 0) }.prefix(8).map(\.hit)
    }

    /// The name as printed, when it is close to the perfume's name but not the same.
    static func oddSpelling(of hit: SearchHit, in lines: [String]) -> String? {
        let t = lines.flatMap(words)
        for w in telling(hit.name) where w.count >= 5 && !t.contains(w) {
            if let odd = t.first(where: { same($0, w, loose: true) }) { return odd.capitalized }
        }
        return nil
    }

    // MARK: Barcodes

    /// A number a shop printed for itself. It means nothing elsewhere, but Aurae can learn it.
    static func isShopCode(_ c: String) -> Bool { !isValid(c) && (5...20).contains(c.count) && c.contains(where: \.isNumber) && c.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") } }
    static func isValid(_ code: String) -> Bool {
        guard [8, 12, 13].contains(code.count), code.allSatisfy({ $0.isASCII && $0.isNumber }) else { return false }
        let d = code.reversed().compactMap(\.wholeNumberValue)
        return d.enumerated().reduce(0) { $0 + $1.element * ($1.offset % 2 == 0 ? 1 : 3) } % 10 == 0
    }

    private static let store = "aurae.barcodes"
    private static func memory() -> [String: [WebPerfume]] {
        guard let d = UserDefaults.standard.data(forKey: store) else { return [:] }
        if let m = try? JSONDecoder().decode([String: [WebPerfume]].self, from: d) { return m }
        return ((try? JSONDecoder().decode([String: WebPerfume].self, from: d)) ?? [:]).mapValues { [$0] }      // saved by 2.3
    }
    /// Barcodes you have already matched open at once, without the internet. Copies can share one barcode, so each keeps a few.
    static func remembered(_ code: String) -> [WebPerfume] { memory()[code] ?? [] }
    static func remember(_ code: String, _ hit: SearchHit) {
        var m = memory()
        let w = hit.web ?? WebPerfume(name: hit.name, house: hit.house)
        m[code] = Array(([w] + (m[code] ?? []).filter { $0.id != w.id }).prefix(6))
        if let d = try? JSONEncoder().encode(m) { UserDefaults.standard.set(d, forKey: store) }
    }

    @MainActor
    static func perfumes(barcode raw: String, store: UserStore) async -> [SearchHit] {
        let code = raw.count == 13 && raw.hasPrefix("0") ? String(raw.dropFirst()) : raw
        let known = remembered(code)
        if !known.isEmpty {
            return known.map { w in
                if let p = Catalog.shared.perfumes.first(where: { Normal.match($0.name, Catalog.shared.brandName($0), want: w.name, w.house) >= Normal.certain }) {
                    return SearchHit(id: w.id, name: p.name, house: Catalog.shared.brandName(p), local: p)
                }
                return SearchHit(id: w.id, name: w.name, house: w.house, web: w)
            }
        }
        guard isValid(code) else { return [] }
        let titles = await BarcodeNames.titles(code)
        Demo.log("barcode \(code) titles \(titles.count): \(titles.prefix(4).joined(separator: " | "))")
        guard !titles.isEmpty else { return [] }
        // The words most listings agree on are the name; the rest is each shop's own wording.
        var counts: [String: Int] = [:]
        for t in titles { for w in Set(telling(t)) { counts[w, default: 0] += 1 } }
        let need = titles.count >= 3 ? Int((Double(titles.count) * 0.5).rounded(.up)) : 1
        var agreed: [String] = []
        for w in titles.flatMap(telling) where counts[w, default: 0] >= need && !agreed.contains(w) { agreed.append(w) }
        var queries = [typed(agreed.prefix(6))]
        queries += titles.prefix(2).map { typed(telling($0).prefix(5)) }
        if agreed.count > 2 { queries.append(typed(agreed.prefix(2))) }
        var seen = Set<String>()
        let agreedText = typed(agreed)
        var r = await perfumes(from: [agreedText + (titles.contains { $0.localizedCaseInsensitiveContains("eau de toilette") || $0.localizedCaseInsensitiveContains("edt") } ? " eau de toilette" : "")] + titles,
                              queries: queries.filter { seen.insert($0).inserted }, strict: true, loose: false)
        // Only a sister perfume was found: offer the one the shops name, and let its page look for the rest.
        if let near = r.first, !r.contains(where: { score($0.name, $0.house, in: agreedText, strict: true)?.exact == true }) {
            let house = Set(telling(near.house)), own = agreed.filter { !house.contains($0) }
            let extra = own.filter { !telling(near.name).contains($0) }
            if own.count <= 4, extra.contains(where: { Normal.flankers.contains($0) }) {
                let w = WebPerfume(name: Normal.title(typed(own)), house: near.house)
                r.insert(SearchHit(id: w.id, name: w.name, house: w.house, web: w), at: 0)
            }
        }
        return r
    }

    // MARK: Pictures

    struct Seen { var codes: [String] = []; var lines: [String] = [] }      // lines: largest lettering first

    static func read(_ image: UIImage) async -> Seen {
        guard let cg = image.cgImage else { return Seen() }
        let o = CGImagePropertyOrientation(image.imageOrientation)
        return await Task.detached(priority: .userInitiated) {
            let bars = VNDetectBarcodesRequest(), text = VNRecognizeTextRequest()
            #if targetEnvironment(simulator)
            bars.revision = VNDetectBarcodesRequestRevision1      // the newer readers need a real phone
            #endif
            bars.symbologies = [.ean13, .ean8, .upce, .code128, .code39, .itf14, .i2of5]
            text.recognitionLevel = .accurate
            text.usesLanguageCorrection = false
            let h = VNImageRequestHandler(cgImage: cg, orientation: o)
            try? h.perform([bars])
            try? h.perform([text])
            var s = Seen()
            s.codes = (bars.results ?? []).compactMap(\.payloadStringValue).filter { isValid($0) || isShopCode($0) }
            s.lines = (text.results ?? []).sorted { $0.boundingBox.height > $1.boundingBox.height }
                .compactMap { $0.topCandidates(1).first }.filter { $0.confidence > 0.25 && $0.string.count > 1 }.map(\.string)
            return s
        }.value
    }

    @MainActor
    static func perfumes(label all: [String], store: UserStore) async -> [SearchHit] {
        // "Inspired by Aventus": everything else on the box is the copy's own wording, so look for that perfume.
        if let o = originals(in: all.joined(separator: " ")).first {
            let r = await perfumes(from: [o], queries: [typed(telling(o).prefix(5))], strict: false, loose: true)
            if !r.isEmpty { return r }
        }
        // Arabic lettering read as Latin letters, batch numbers and the like would only confuse the search.
        let lines = all.filter { l in l.unicodeScalars.filter { $0.properties.isAlphabetic }.count * 2 >= l.count }
        var useful = lines.map { typed(telling($0).filter { w in w.allSatisfy(\.isASCII) && !(w.contains(where: \.isNumber) && w.contains(where: \.isLetter) && w.count > 4) }) }
            .filter { $0.count >= 2 }
        guard !useful.isEmpty else { return [] }
        // A shop's own label prints its name big and the perfume's small, so a line that reads like a full name goes first.
        // "Imagination Men" is a name too: shops add who it's for to the perfume, never to their own name.
        func words3(_ l: String) -> Int { l.split(separator: " ").count }
        let genders: Set<String> = ["men", "women", "man", "woman", "unisex", "ladies", "gents"]
        let meant = Set(lines.filter { l in words(l).last.map(genders.contains) == true }.map { typed(telling($0)) })
        let shopWords: Set<String> = ["collection", "collections", "perfumes", "perfumery", "ethanol", "trading", "essential"]
        let isShop = lines.contains { !shopWords.isDisjoint(with: words($0)) }
        if isShop, useful.count > 1, let i = useful.firstIndex(where: { words3($0) < 3 && !meant.contains($0) && !famous($0) }) { useful.append(useful.remove(at: i)) }
        let named = useful.filter { meant.contains($0) || words3($0) >= 3 || (words3($0) == 2 && $0.split(separator: " ").contains { Normal.flankers.contains(String($0)) }) }
            .sorted { (meant.contains($0) ? 9 : min(words3($0), 5)) > (meant.contains($1) ? 9 : min(words3($1), 5)) }
        let short = useful.filter { !named.contains($0) }
        var queries = Array(named.prefix(2))
        if short.count > 1 { queries.append(short[0] + " " + short[1]) }
        if short.count > 2 { queries.append(short[0] + " " + short[2]) }
        queries += useful.prefix(3)
        let whole = lines.joined(separator: " ")
        let loud = Set(useful.flatMap { $0.split(separator: " ").map(String.init) }.filter { Normal.flankers.contains($0) })
        // One line can settle it only if no other line adds a word like "Intense".
        let settling = named.filter { l in loud.isSubset(of: Set(l.split(separator: " ").map(String.init))) } + [useful.prefix(4).joined(separator: " ")]
        var seen = Set<String>()
        return await perfumes(from: settling + [whole], queries: queries.filter { seen.insert($0).inserted }, strict: false, loose: true, exactly: settling, sure: min(2, named.count))
    }

    /// True when the label never names the perfume's house: a shop's own bottling, not the brand's.
    static func houseMissing(_ hit: SearchHit, in lines: [String]) -> Bool {
        let h = telling(hit.house), t = lines.flatMap(words)
        return !lines.isEmpty && !h.isEmpty && !h.contains { w in t.contains { same($0, w, loose: true) } }
    }
}

private extension CGImagePropertyOrientation {
    init(_ o: UIImage.Orientation) {
        switch o {
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        case .upMirrored: self = .upMirrored
        case .downMirrored: self = .downMirrored
        case .leftMirrored: self = .leftMirrored
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}

/// What shops and open databases call the product behind a barcode.
enum BarcodeNames {
    static func titles(_ code: String) async -> [String] {
        async let a = beautyFacts(code)
        async let b = itemDB(code)
        async let c = CommunityService.shared.listings(barcode: code)
        var seen = Set<String>()
        return await (a + b + c).filter { !$0.isEmpty && seen.insert(Normal.words($0)).inserted }
    }

    private static func get<T: Decodable>(_ address: String, _ type: T.Type) async -> T? {
        guard let u = URL(string: address) else { return nil }
        var r = URLRequest(url: u, timeoutInterval: 7)
        r.setValue("Aurae/2.3 (iPhone app)", forHTTPHeaderField: "User-Agent")
        guard let (d, _) = try? await URLSession.shared.data(for: r) else { return nil }
        return try? JSONDecoder().decode(T.self, from: d)
    }

    private struct Beauty: Decodable { struct P: Decodable { let product_name: String?; let brands: String? }; let product: P? }
    private static func beautyFacts(_ code: String) async -> [String] {
        guard let p = await get("https://world.openbeautyfacts.org/api/v2/product/\(code).json?fields=product_name,brands", Beauty.self)?.product,
              let n = p.product_name, !n.isEmpty else { return [] }
        return [[p.brands?.split(separator: ",").first.map(String.init) ?? "", n].joined(separator: " ").trimmingCharacters(in: .whitespaces)]
    }

    private struct Items: Decodable { struct I: Decodable { let title: String?; let brand: String? }; let items: [I]? }
    private static func itemDB(_ code: String) async -> [String] {
        (await get("https://api.upcitemdb.com/prod/trial/lookup?upc=\(code)", Items.self)?.items ?? []).prefix(2).compactMap { i in
            guard let t = i.title, !t.isEmpty else { return nil }
            guard let b = i.brand, !t.localizedCaseInsensitiveContains(b) else { return t }
            return b + " " + t
        }
    }
}

extension CommunityService {
    /// The text of a web search's results, to see what people compare a perfume to.
    func talk(about q: String) async -> String {
        guard let e = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return "" }
        async let a = page("https://html.duckduckgo.com/html/?q=\(e)")
        async let b = page("https://www.bing.com/search?setlang=en&count=20&q=\(e)")
        return await a + " | " + b
    }
    private func page(_ address: String) async -> String {
        guard let u = URL(string: address), let h = try? await html(u, allowBrowser: false) else { return "" }
        // Result titles and snippets are separate blocks; keep them apart so one doesn't run into the next.
        return Parse.text(h.replacingOccurrences(of: "</(?:a|h2|p|li|div)>", with: " | ", options: .regularExpression))
    }
    /// Titles of the pages a web search returns for a barcode number.
    func listings(barcode: String) async -> [String] {
        async let a = resultTitles("https://html.duckduckgo.com/html/?q=\(barcode)", #/<a[^>]*class="[^"]*result__a[^"]*"[^>]*>([\s\S]{1,400}?)<\/a>/#)
        async let b = resultTitles("https://www.bing.com/search?setlang=en&count=20&q=%22\(barcode)%22", #/<h2[^>]*>\s*<a[^>]*>([\s\S]{1,400}?)<\/a>/#)
        return await Array(a.prefix(8)) + Array(b.prefix(8))
    }
    private func resultTitles(_ address: String, _ pattern: Regex<(Substring, Substring)>) async -> [String] {
        guard let u = URL(string: address), let page = try? await html(u, allowBrowser: false) else { return [] }
        return page.matches(of: pattern).map {
            Parse.decodeEntities(String($0.1).replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        // A page of unrelated numbers says nothing about a perfume.
        .filter { Recognise.telling($0).count >= 1 && $0.count < 200 }
    }
}

extension UserStore {
    /// The shelf id of a search result, saving a live one so it can sit on a shelf.
    func id(for hit: SearchHit) -> String {
        if let l = hit.local { return l.id }
        let ref = hit.scento?.asRemote ?? (hit.web ?? WebPerfume(name: hit.name, house: hit.house)).asRemote
        register(ref)
        return ref.id
    }
}

// MARK: - The scanner

@MainActor
@Observable
final class ScanModel {
    enum Phase: Equatable { case ready, working(String), found, nothing(String) }
    var phase: Phase = .ready
    var hits: [SearchHit] = []
    /// A barcode nobody lists, waiting for its perfume to be picked by name.
    var unknownCode: String?
    private(set) var code: String?
    /// What the box adds to the answer: a clash with the barcode, or an odd spelling.
    var note: String?
    /// What the barcode said, while its box is being checked.
    private(set) var claimed: SearchHit?
    var fromBarcode = false
    /// The label leaves out the house, as shops that fill their own bottles do.
    var shopBottled = false
    @ObservationIgnored weak var scanner: DataScannerViewController?
    @ObservationIgnored private var job: Task<Void, Never>?

    func reset() { job?.cancel(); hits = []; code = nil; claimed = nil; note = nil; fromBarcode = false; shopBottled = false; withAnimation(Theme.spring) { phase = .ready } }

    /// The barcode gave an answer; now see whether the name on the box agrees.
    func checkBox() {
        claimed = hits.first; hits = []; note = nil; fromBarcode = false
        withAnimation(Theme.spring) { phase = .ready }
    }

    func saw(barcode c: String, store: UserStore) {
        guard phase == .ready, claimed == nil, c != unknownCode else { return }
        if Recognise.isValid(c) || !Recognise.remembered(c).isEmpty { lookUp(c, store: store) }
        else if Recognise.isShopCode(c) { withAnimation(Theme.spring) { unknownCode = c } }      // the hint now asks for the name
    }

    func lookUp(_ c: String, store: UserStore) {
        job?.cancel()
        code = c
        withAnimation(Theme.spring) { phase = .working("Looking up \(c)") }
        job = Task {
            let r = await Recognise.perfumes(barcode: c, store: store)
            guard !Task.isCancelled else { return }
            if r.isEmpty { unknownCode = c }
            note = nil; fromBarcode = !r.isEmpty; shopBottled = false
            show(r, otherwise: "No shop lists this barcode. Turn the box to its name and tap the button, and Aurae will know this barcode next time.")
        }
    }

    func readLabel(store: UserStore) {
        guard let scanner else { return }
        job?.cancel()
        withAnimation(Theme.spring) { phase = .working("Reading the label") }
        job = Task {
            guard let photo = try? await scanner.capturePhoto() else { show([], otherwise: "The camera didn't answer. Try again."); return }
            await read(photo, store: store)
        }
    }

    func use(_ photo: UIImage, store: UserStore) {
        job?.cancel()
        withAnimation(Theme.spring) { phase = .working("Reading your photo") }
        job = Task { await read(photo, store: store) }
    }

    private func read(_ photo: UIImage, store: UserStore) async {
        let s = await Recognise.read(photo)
        Demo.log("read codes \(s.codes) lines \(s.lines.prefix(6))")
        guard !Task.isCancelled else { return }
        // Read both: on copies the barcode is often borrowed from another perfume, so the name on the box decides.
        async let named = Recognise.perfumes(label: s.lines, store: store)
        if claimed == nil, let c = s.codes.first(where: { $0 != unknownCode }) {
            let r = await Recognise.perfumes(barcode: c, store: store)
            guard !Task.isCancelled else { return }
            if let f = r.first { code = c; claimed = f } else { unknownCode = c }
        }
        var r = await named
        guard !Task.isCancelled else { return }
        note = nil; fromBarcode = false
        if let c = claimed {
            if let n = r.first {
                if Normal.match(n.name, n.house, want: c.name, c.house) >= Normal.accept {
                    note = "The name and the barcode agree. Good copies match on both, so this doesn't prove it's an original."
                } else {
                    note = "The box says \(n.name), but its barcode belongs to \(c.name). Copies often borrow a barcode, so Aurae went with the box."
                    if !r.contains(where: { $0.id == c.id }) { r.append(c) }
                }
            } else { r = [c]; note = "Only the barcode could be read. Check that the name matches your box." }
        }
        if note == nil || note!.hasPrefix("The name"), let n = r.first, let odd = Recognise.oddSpelling(of: n, in: s.lines) {
            note = "The box seems to say \u{201C}\(odd)\u{201D}. That can mean a copy, or just a letter the camera misread."
        }
        shopBottled = false
        if note == nil || note!.hasPrefix("Only"), !s.lines.isEmpty, let n = r.first, Recognise.houseMissing(n, in: s.lines) {
            shopBottled = true
            if note == nil { note = "The label doesn't mention \(n.house), so this looks like a shop's own version of \(n.name)." }
        }
        claimed = nil
        show(r, otherwise: s.lines.isEmpty ? "No lettering could be read. Move closer and keep the name in the frame."
                                           : "Read \u{201C}\(s.lines.prefix(2).joined(separator: " "))\u{201D}, but no perfume matches it. Try the name and house together in the frame.")
    }

    private func show(_ r: [SearchHit], otherwise: String) {
        withAnimation(Theme.spring) { hits = r; phase = r.isEmpty ? .nothing(otherwise) : .found }
    }

    /// The perfume a copy is modelled on, looked up once the answer is on screen.
    var original: SearchHit?
    func findOriginal() async {
        original = nil
        guard let h = hits.first, Recognise.isInspiredHouse(h.house) else { return }
        let o = await Recognise.comparedTo(h.name, h.house)
        if hits.first?.id == h.id { withAnimation(Theme.spring) { original = o } }
    }

    /// You opened or shelved it, so the barcode is confirmed.
    func confirm(_ hit: SearchHit) {
        if let c = code ?? unknownCode { Recognise.remember(c.count == 13 && c.hasPrefix("0") ? String(c.dropFirst()) : c, hit); unknownCode = nil }
    }
}

struct ScanView: View {
    /// Called with the perfume's page when the person wants to see it.
    var onOpen: (Route) -> Void
    @Environment(UserStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var model = ScanModel()
    @State private var allowed: Bool?
    @State private var photo: PhotosPickerItem?
    @State private var typing = false
    @State private var typed = ""
    /// Remembers your last answer, so scanning a row of copies doesn't mean choosing each time.
    @AppStorage("aurae.scan.copy") private var copy = false

    private var cameraWorks: Bool { allowed == true && DataScannerViewController.isSupported }

    var body: some View {
        ZStack {
            Theme.ink.ignoresSafeArea()
            if cameraWorks {
                CameraFeed(model: model) { model.saw(barcode: $0, store: store) }
                    .ignoresSafeArea()
                LinearGradient(stops: [.init(color: Theme.ink.opacity(0.75), location: 0), .init(color: .clear, location: 0.22),
                                       .init(color: .clear, location: 0.55), .init(color: Theme.ink.opacity(0.9), location: 1)], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea().allowsHitTesting(false)
                if model.phase == .ready { ScanFrame().allowsHitTesting(false).transition(.opacity) }
            } else if allowed != nil {
                noCamera
            }
            VStack(spacing: 0) {
                HStack {
                    Text("Scan a perfume").font(Theme.display(24)).foregroundStyle(Theme.cream)
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.cream)
                            .frame(width: 44, height: 44).background(.ultraThinMaterial, in: Circle())
                    }
                    .accessibilityLabel("Close")
                }
                .padding(.horizontal, 20).padding(.top, 8)
                Spacer(minLength: 0)
                panel.padding(.horizontal, 14).padding(.bottom, 12)
            }
        }
        .preferredColorScheme(.dark)
        .task {
            allowed = await AVCaptureDevice.requestAccess(for: .video)
            await demo()
        }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task {
                if let d = try? await item.loadTransferable(type: Data.self), let i = UIImage(data: d) { model.use(i, store: store) }
                photo = nil
            }
        }
        .alert("Type the barcode", isPresented: $typing) {
            TextField("Numbers under the bars", text: $typed).keyboardType(.numberPad)
            Button("Look up") {
                let c = typed.filter(\.isNumber); typed = ""
                if Recognise.isValid(c) || !Recognise.remembered(c).isEmpty { model.lookUp(c, store: store) }
                else { withAnimation(Theme.spring) { model.phase = .nothing("That number isn't a full barcode. Check the digits under the bars and type them all.") } }
            }
            Button("Cancel", role: .cancel) { typed = "" }
        }
        .onChange(of: model.phase) { _, p in if p == .found, model.shopBottled { copy = true } }
        .sensoryFeedback(.success, trigger: model.phase) { _, new in new == .found }
    }

    private var noCamera: some View {
        VStack(spacing: 14) {
            Image(systemName: "camera").font(.system(size: 34, weight: .ultraLight)).foregroundStyle(Theme.gold)
            Text(allowed == false ? "Aurae can't use the camera" : "Live scanning isn't available here").font(Theme.display(22)).foregroundStyle(Theme.cream)
            Text(allowed == false ? "Allow it in Settings, or choose a photo of the box instead." : "Choose a photo of the box or type the barcode instead.")
                .font(Theme.label(14)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
            if allowed == false, let u = URL(string: UIApplication.openSettingsURLString) {
                Link("Open Settings", destination: u).font(Theme.label(15, .medium)).foregroundStyle(Theme.gold)
            }
        }
        .padding(.horizontal, 40).padding(.bottom, 200)
        .opacity(model.phase == .ready ? 1 : 0)
    }

    // MARK: Bottom panel

    @ViewBuilder private var panel: some View {
        switch model.phase {
        case .ready:
            VStack(spacing: 16) {
                Text(model.unknownCode == nil && model.claimed == nil ? "Point at the barcode, or frame the name on the box or bottle and tap the button."
                                              : (model.unknownCode.map { !Recognise.isValid($0) } == true ? "That's the shop's own barcode. Frame the perfume's name and tap the button; Aurae will know this barcode next time."
                                                 : "Now frame the name on the box and tap the button."))
                    .font(Theme.label(14)).foregroundStyle(Theme.cream.opacity(0.85)).multilineTextAlignment(.center).padding(.horizontal, 24)
                HStack {
                    PhotosPicker(selection: $photo, matching: .images) { small("photo", "Photo") }
                    Spacer()
                    if cameraWorks {
                        Button { model.readLabel(store: store) } label: {
                            ZStack {
                                Circle().strokeBorder(Theme.cream, lineWidth: 3).frame(width: 74, height: 74)
                                Circle().fill(Theme.gold).frame(width: 60, height: 60)
                                Image(systemName: "text.viewfinder").font(.system(size: 22)).foregroundStyle(Theme.ink)
                            }
                        }
                        .buttonStyle(PressableStyle(scale: 0.92)).accessibilityLabel("Read the name")
                    }
                    Spacer()
                    Button { typing = true } label: { small("number", "Type") }
                }
                .padding(.horizontal, 26)
            }
            .padding(.bottom, 10)
            .transition(.opacity)
        case .working(let what):
            HStack(spacing: 14) {
                ProgressView().tint(Theme.gold)
                Text(what).font(Theme.label(15)).foregroundStyle(Theme.cream).lineLimit(1)
                Spacer()
                Button("Cancel") { model.reset() }.font(Theme.label(14)).foregroundStyle(Theme.gold)
            }
            .padding(18).background(card).transition(.move(edge: .bottom).combined(with: .opacity))
        case .nothing(let why):
            VStack(alignment: .leading, spacing: 14) {
                Text("Not found yet").font(Theme.display(22)).foregroundStyle(Theme.cream)
                Text(why).font(Theme.label(14)).foregroundStyle(Theme.muted)
                Button { model.reset() } label: { wide("Try again", filled: true) }.buttonStyle(PressableStyle(scale: 0.97))
            }
            .padding(18).background(card).transition(.move(edge: .bottom).combined(with: .opacity))
        case .found:
            if let hit = model.hits.first { result(hit).transition(.move(edge: .bottom).combined(with: .opacity)) }
        }
    }

    private func result(_ hit: SearchHit) -> some View {
        let id = hit.local?.id ?? hit.scento?.asRemote.id ?? (hit.web ?? WebPerfume(name: hit.name, house: hit.house)).asRemote.id
        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                FlaconView(liquid: hit.liquid, title: hit.name, subtitle: hit.house, animated: false, cap: hit.palette?.cap)
                    .frame(width: 70, height: 104)
                VStack(alignment: .leading, spacing: 4) {
                    Text(hit.house).font(Theme.label(13)).foregroundStyle(Theme.gold).lineLimit(1)
                    Text(hit.name).font(Theme.display(24)).foregroundStyle(Theme.cream).lineLimit(2).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
            }
            if let n = model.note { Text(n).font(Theme.label(13)).foregroundStyle(Theme.cream.opacity(0.8)).fixedSize(horizontal: false, vertical: true) }
            if let o = model.original {
                Button { onOpen(o.route); dismiss() } label: {
                    HStack(spacing: 6) {
                        Text("Often compared to \(o.name), \(o.house)").lineLimit(2).multilineTextAlignment(.leading)
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                    }
                    .font(Theme.label(14)).foregroundStyle(Theme.gold)
                }
                .buttonStyle(.plain).transition(.opacity)
            }
            OriginalOrCopy(copy: Binding(get: { store.isOn(.have, id) ? store.isCopy(id) : copy }, set: { v in
                withAnimation(Theme.spring) { copy = v; if store.isOn(.have, id) { store.setCopy(v, id) } }
            }))
            HStack(spacing: 10) {
                ForEach([Shelf.have, .want]) { shelf in
                    let on = store.isOn(shelf, id)
                    Button {
                        let i = store.id(for: hit)
                        model.confirm(hit)
                        withAnimation(Theme.bouncy) {
                            store.toggle(shelf, i)
                            if shelf == .have, store.isOn(.have, i) { store.setCopy(copy, i) }
                        }
                    } label: {
                        Label(on ? "On your shelf" : (shelf == .have ? "I have it" : "I want it"), systemImage: on ? "checkmark" : (shelf == .have ? "checkmark.seal" : "heart"))
                            .font(Theme.label(14, .medium)).foregroundStyle(on ? Theme.gold : Theme.cream).lineLimit(1).minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity).frame(height: 46)
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(on ? Theme.gold.opacity(0.6) : Theme.cream.opacity(0.16)))
                    }
                    .buttonStyle(PressableStyle(scale: 0.96))
                }
            }
            Button { model.confirm(hit); onOpen(hit.route); dismiss() } label: { wide("Open its page", filled: true) }.buttonStyle(PressableStyle(scale: 0.97))
            if model.hits.count > 1 {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Not this one?").font(Theme.label(13)).foregroundStyle(Theme.muted)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(model.hits.dropFirst()) { h in
                                Button {
                                    withAnimation(Theme.spring) { model.hits.removeAll { $0.id == h.id }; model.hits.insert(h, at: 0) }
                                } label: { Tag(text: h.name + ", " + h.house) }.buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            HStack {
                if model.fromBarcode && cameraWorks {
                    Button("Check the box name") { model.checkBox() }.frame(maxWidth: .infinity)
                }
                Button("Scan another") { model.reset() }.frame(maxWidth: .infinity)
            }
            .font(Theme.label(14)).foregroundStyle(Theme.gold)
        }
        .padding(18).background(card)
        .task(id: hit.id) { await model.findOriginal() }
    }

    private var card: some View {
        RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Theme.surface)
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Theme.line))
    }
    private func wide(_ t: String, filled: Bool) -> some View {
        Text(t).font(Theme.label(16, .medium)).foregroundStyle(Theme.ink).frame(maxWidth: .infinity).frame(height: 50)
            .background(Theme.gold, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
    private func small(_ symbol: String, _ t: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 18)).frame(width: 48, height: 48).background(.ultraThinMaterial, in: Circle())
            Text(t).font(Theme.label(12))
        }
        .foregroundStyle(Theme.cream)
    }

    /// Automated check: real barcodes and a drawn label, since a simulator has no camera.
    private func demo() async {
        guard Demo.screen == "scan" else { return }
        func drawn(_ rows: [(String, CGFloat)]) -> UIImage {
            UIGraphicsImageRenderer(size: CGSize(width: 1000, height: 1200)).image { c in
                UIColor(white: 0.1, alpha: 1).setFill(); c.fill(CGRect(x: 0, y: 0, width: 1000, height: 1200))
                var y: CGFloat = 200
                for (t, size) in rows {
                    (t as NSString).draw(at: CGPoint(x: 80, y: y), withAttributes: [.font: UIFont(name: "Georgia", size: size)!, .foregroundColor: UIColor.white])
                    y += size * 1.7
                }
            }
        }
        // A local shop's label: its own name in big letters, the perfume's in small ones, its own barcode.
        let shop = UIGraphicsImageRenderer(size: CGSize(width: 1512, height: 1100)).image { c in
            UIColor(white: 0.45, alpha: 1).setFill(); c.fill(CGRect(x: 0, y: 0, width: 1512, height: 1100))
            UIColor(red: 0.8, green: 0.8, blue: 0.9, alpha: 1).setFill(); c.fill(CGRect(x: 520, y: 300, width: 500, height: 470))
            func put(_ s: String, _ size: CGFloat, _ x: CGFloat, _ y: CGFloat) {
                (s as NSString).draw(at: CGPoint(x: x, y: y), withAttributes: [.font: UIFont.systemFont(ofSize: size, weight: .bold), .foregroundColor: UIColor(white: 0.2, alpha: 1)])
            }
            put("GOLDEN", 34, 790, 350); put("COLLECTIONS", 24, 760, 388); put("PERFUME", 18, 850, 416)
            put("LE MALE ELIXIR ABSOLU MEN", 29, 552, 442); put("\u{0644}\u{0648} \u{0645}\u{064A}\u{0644} \u{0627}\u{0644}\u{0643}\u{0633}\u{064A}\u{0631}", 26, 640, 482)
            put("33ML", 18, 540, 560); put("ESSENTIAL OIL", 20, 540, 590); put("ETHANOL", 20, 540, 618); put("QC2BINV5", 20, 540, 646)
            if let f = CIFilter(name: "CICode128BarcodeGenerator", parameters: ["inputMessage": Data("00110770".utf8)]), let o = f.outputImage,
               let g = CIContext().createCGImage(o, from: o.extent) { c.cgContext.interpolationQuality = .none; UIImage(cgImage: g).draw(in: CGRect(x: 715, y: 565, width: 270, height: 120)) }
            put("00110770", 18, 800, 690)
        }
        func rowsLabel(_ rows: [(String, CGFloat)]) -> UIImage { drawn(rows) }
        for (i, image) in [shop, rowsLabel([("SAUVAGE", 130), ("Dior", 90), ("ELIXIR", 70), ("60 ml 2.0 fl.oz.", 34)]), rowsLabel([("SUAVAGE", 130), ("Dior", 90), ("Eau de Parfum", 40)]),
                           rowsLabel([("CLUB DE NUIT", 100), ("INTENSE MAN", 80), ("ARMAF", 70)]), rowsLabel([("AL HAYAT PERFUMES", 90), ("BACCARAT ROUGE 540 WOMEN", 44), ("30 ML", 30)]),
                           rowsLabel([("GOLDEN", 90), ("COLLECTIONS", 60), ("IMAGINATION MEN", 44), ("ETHANOL", 30)]),
                           rowsLabel([("GOLDEN", 90), ("COLLECTIONS", 60), ("ERBA PURA UNISEX", 44), ("ETHANOL", 30)]), rowsLabel([("GOLDEN", 90), ("PERFUME", 60), ("BLACK OPIUM WOMEN", 44)]), rowsLabel([("GOLDEN", 90), ("COLLECTIONS", 60), ("SAUVAGE MEN", 44)])].enumerated() {
            let s = await Recognise.read(image)
            let t = Date(), r = await Recognise.perfumes(label: s.lines, store: store)
            Demo.log("label \(i) codes \(s.codes) \(s.lines) -> \(r.prefix(4).map { $0.name + " / " + $0.house }) in \(Int(Date().timeIntervalSince(t)))s odd \(r.first.flatMap { Recognise.oddSpelling(of: $0, in: s.lines) } ?? "-") shop \(r.first.map { Recognise.houseMissing($0, in: s.lines) } ?? false)")
        }
        for (n, h) in [("Club de Nuit Intense Man", "Armaf")] {
            let o = Recognise.isInspiredHouse(h) ? await Recognise.comparedTo(n, h) : nil
            Demo.log("compared \(n) / \(h) -> \(o.map { $0.name + " / " + $0.house } ?? "none")")
        }
        for c in ["3348901250146", "6290362342373"] {
            Demo.log("scan \(c) -> \(await Recognise.perfumes(barcode: c, store: store).prefix(4).map { $0.name + " / " + $0.house })")
        }
        model.use(shop, store: store)
        while case .working = model.phase { try? await Task.sleep(for: .milliseconds(200)) }
        Demo.log("shop label -> \(model.hits.prefix(4).map { $0.name + " / " + $0.house }) note \(model.note ?? "-") waiting code \(model.unknownCode ?? "-")")
        if let h = model.hits.first, let c = model.unknownCode {
            model.confirm(h)
            Demo.log("shop barcode \(c) next time -> \(await Recognise.perfumes(barcode: c, store: store).map { $0.name + " / " + $0.house })")
        }
    }
}

/// Whether the bottle you own is the real thing. Only you can say: a scan can't prove it.
struct OriginalOrCopy: View {
    @Binding var copy: Bool
    var body: some View {
        HStack(spacing: 12) {
            Text("Mine is").font(Theme.label(14)).foregroundStyle(Theme.muted)
            HStack(spacing: 0) {
                ForEach([false, true], id: \.self) { v in
                    Button { copy = v } label: {
                        Text(v ? "a copy" : "original").font(Theme.label(14, .medium)).foregroundStyle(copy == v ? Theme.ink : Theme.cream.opacity(0.8))
                            .frame(maxWidth: .infinity).frame(height: 34)
                            .background { if copy == v { Capsule().fill(Theme.gold) } }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain).accessibilityAddTraits(copy == v ? .isSelected : [])
                }
            }
            .padding(3).overlay(Capsule().strokeBorder(Theme.cream.opacity(0.14)))
        }
        .sensoryFeedback(.selection, trigger: copy)
    }
}

/// On perfumes from houses that model theirs on famous ones: which one people compare it to.
struct ComparedTo: View {
    let name: String
    let house: String
    @State private var hit: SearchHit?
    var body: some View {
        Group {
            if let hit {
                NavigationLink(value: hit.route) {
                    HStack(spacing: 14) {
                        FlaconView(liquid: hit.liquid, title: hit.name, subtitle: hit.house, animated: false, cap: hit.palette?.cap).frame(width: 40, height: 58)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Often compared to").font(Theme.label(13)).foregroundStyle(Theme.muted)
                            Text(hit.name).font(Theme.display(19)).foregroundStyle(Theme.cream).lineLimit(1)
                            Text(hit.house).font(Theme.label(13)).foregroundStyle(Theme.muted).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.muted)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle(scale: 0.98)).transition(.opacity)
            }
        }
        .task(id: name) {
            guard hit == nil, Recognise.isInspiredHouse(house) else { return }
            let h = await Recognise.comparedTo(name, house)
            withAnimation(.smooth) { hit = h }
        }
    }
}

/// Four quiet corners showing where to aim.
private struct ScanFrame: View {
    var body: some View {
        GeometryReader { g in
            let w = g.size.width * 0.78, h = w * 0.62, l = 26.0
            Path { p in
                for (x, y, dx, dy) in [(0.0, 0.0, 1.0, 1.0), (w, 0, -1, 1), (0, h, 1, -1), (w, h, -1, -1)] {
                    p.move(to: CGPoint(x: x, y: y + dy * l)); p.addLine(to: CGPoint(x: x, y: y)); p.addLine(to: CGPoint(x: x + dx * l, y: y))
                }
            }
            .stroke(Theme.gold, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            .frame(width: w, height: h)
            .position(x: g.size.width / 2, y: g.size.height * 0.4)
        }
    }
}

private struct CameraFeed: UIViewControllerRepresentable {
    let model: ScanModel
    let onCode: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onCode) }
    func makeUIViewController(context: Context) -> DataScannerViewController {
        let v = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce, .code128, .code39, .itf14, .i2of5])], qualityLevel: .balanced,
                                          recognizesMultipleItems: false, isHighFrameRateTrackingEnabled: false, isPinchToZoomEnabled: true,
                                          isGuidanceEnabled: false, isHighlightingEnabled: true)
        v.delegate = context.coordinator
        model.scanner = v
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(150))      // after the screen has slid in
            try? v.startScanning()
        }
        return v
    }
    func updateUIViewController(_ v: DataScannerViewController, context: Context) { context.coordinator.onCode = onCode }
    static func dismantleUIViewController(_ v: DataScannerViewController, coordinator: Coordinator) { v.stopScanning() }

    @MainActor final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var onCode: (String) -> Void
        init(_ f: @escaping (String) -> Void) { onCode = f }
        func dataScanner(_ s: DataScannerViewController, didAdd added: [RecognizedItem], allItems: [RecognizedItem]) { pass(added) }
        func dataScanner(_ s: DataScannerViewController, didUpdate updated: [RecognizedItem], allItems: [RecognizedItem]) { pass(updated) }
        private func pass(_ items: [RecognizedItem]) {
            for case .barcode(let b) in items { if let c = b.payloadStringValue { onCode(c); return } }
        }
    }
}
