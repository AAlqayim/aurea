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
        "perfume", "perfumes", "parfums", "fragrance", "fragrances", "for", "men", "women", "man", "woman", "mens", "womens", "unisex", "him", "her", "male", "female", "ladies", "pour",
        "by", "the", "of", "and", "a", "an", "with", "in", "at", "from", "new", "tester", "original", "genuine", "authentic", "sealed", "box", "boxed", "bottle", "gift", "set", "size", "brand",
        "buy", "online", "shop", "store", "price", "best", "sale", "offer", "cheap", "free", "shipping", "delivery", "ean", "upc", "gtin", "barcode", "code", "sku", "lookup", "search",
        "amazon", "ebay", "christian", "cologne", "com", "www", "uk", "usa", "uae", "eu", "ae", "de", "fr", "it", "paris", "london", "made", "france", "italy", "3", "4", "100ml", "50ml", "vol", "alcohol", "alc", "beauty"]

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

    private static func same(_ a: String, _ b: String) -> Bool { a == b || Normal.oneLetterApart(a, b) }

    /// How well a perfume fits some text. Every word of its name must be there; words left over count against it.
    static func score(_ name: String, _ house: String, in text: String, strict: Bool) -> (points: Int, exact: Bool)? {
        let t = words(text), h = Set(telling(house))
        var n = telling(name).filter { !h.contains($0) }
        if n.isEmpty { n = telling(name) }
        if n.isEmpty { n = words(name) }
        guard !n.isEmpty, n.allSatisfy({ w in t.contains { same($0, w) } }) else { return nil }
        var s = min(n.count, 4) * 10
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
        return (s, houseSeen && left.isEmpty)
    }

    /// Perfumes that fit any of the texts, best first. The first text is the cleanest: a perfume that accounts for all of it ends the search.
    @MainActor
    static func perfumes(from texts: [String], queries: [String], strict: Bool, store: UserStore) async -> [SearchHit] {
        var found: [String: (hit: SearchHit, score: Int)] = [:]
        var exact = false
        func consider(_ hit: SearchHit) {
            if let first = texts.first, score(hit.name, hit.house, in: first, strict: true)?.exact == true { exact = true }
            let marks = texts.compactMap { score(hit.name, hit.house, in: $0, strict: strict)?.points }
            guard let best = marks.max() else { return }
            let total = best + min(marks.count, 4) + (hit.local != nil ? 1 : 0)
            // The same perfume from two places is one answer; Aurae's own page comes first.
            if let k = found.first(where: { Normal.match($0.value.hit.name, $0.value.hit.house, want: hit.name, hit.house) >= Normal.certain })?.key {
                if found[k]!.hit.local == nil, hit.local != nil { found[k] = nil } else { found[k]!.score = max(found[k]!.score, total); return }
            }
            found[hit.id] = (hit, total)
        }
        for p in Catalog.shared.perfumes {
            let house = Catalog.shared.brandName(p)
            consider(SearchHit(id: Normal.key(p.name, house), name: p.name, house: house, local: p))
        }
        for q in queries.prefix(4) where q.count >= 3 && !exact {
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
                if waited > 11 { break }
                try? await Task.sleep(for: .milliseconds(80))
            }
            web.cancel(); live.cancel()
            if Task.isCancelled { return [] }
            if (found.values.map(\.score).max() ?? 0) >= 17 { break }
        }
        return found.values.filter { $0.score >= 5 }.sorted { ($0.score, $1.hit.name) > ($1.score, $0.hit.name) }.prefix(8).map(\.hit)
    }

    // MARK: Barcodes

    static func isValid(_ code: String) -> Bool {
        guard [8, 12, 13].contains(code.count), code.allSatisfy({ $0.isASCII && $0.isNumber }) else { return false }
        let d = code.reversed().compactMap(\.wholeNumberValue)
        return d.enumerated().reduce(0) { $0 + $1.element * ($1.offset % 2 == 0 ? 1 : 3) } % 10 == 0
    }

    private static let store = "aurae.barcodes"
    /// Barcodes you have already matched open at once, without the internet.
    static func remembered(_ code: String) -> WebPerfume? {
        guard let d = UserDefaults.standard.data(forKey: store), let m = try? JSONDecoder().decode([String: WebPerfume].self, from: d) else { return nil }
        return m[code]
    }
    static func remember(_ code: String, _ hit: SearchHit) {
        guard !Demo.isOn else { return }
        var m = UserDefaults.standard.data(forKey: store).flatMap { try? JSONDecoder().decode([String: WebPerfume].self, from: $0) } ?? [:]
        m[code] = hit.web ?? WebPerfume(name: hit.name, house: hit.house)
        if let d = try? JSONEncoder().encode(m) { UserDefaults.standard.set(d, forKey: store) }
    }

    @MainActor
    static func perfumes(barcode raw: String, store: UserStore) async -> [SearchHit] {
        let code = raw.count == 13 && raw.hasPrefix("0") ? String(raw.dropFirst()) : raw
        if let w = remembered(code) {
            if let p = Catalog.shared.perfumes.first(where: { Normal.match($0.name, Catalog.shared.brandName($0), want: w.name, w.house) >= Normal.certain }) {
                return [SearchHit(id: w.id, name: p.name, house: Catalog.shared.brandName(p), local: p)]
            }
            return [SearchHit(id: w.id, name: w.name, house: w.house, web: w)]
        }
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
                              queries: queries.filter { seen.insert($0).inserted }, strict: true, store: store)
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
            bars.symbologies = [.ean13, .ean8, .upce, .code128]
            text.recognitionLevel = .accurate
            text.usesLanguageCorrection = false
            let h = VNImageRequestHandler(cgImage: cg, orientation: o)
            try? h.perform([bars])
            try? h.perform([text])
            var s = Seen()
            s.codes = (bars.results ?? []).compactMap(\.payloadStringValue).filter(isValid)
            s.lines = (text.results ?? []).sorted { $0.boundingBox.height > $1.boundingBox.height }
                .compactMap { $0.topCandidates(1).first }.filter { $0.confidence > 0.25 && $0.string.count > 1 }.map(\.string)
            return s
        }.value
    }

    @MainActor
    static func perfumes(label lines: [String], store: UserStore) async -> [SearchHit] {
        let useful = lines.map { typed(telling($0)) }.filter { $0.count >= 2 }.prefix(6)
        guard let a = useful.first else { return [] }
        let rest = useful.dropFirst()
        var queries: [String] = []
        if let b = rest.first { queries.append(a + " " + b) }
        if let c = rest.dropFirst().first { queries.append(a + " " + c) }
        queries.append(a)
        if let b = rest.first { queries.append(b) }
        return await perfumes(from: [useful.prefix(4).joined(separator: " "), lines.joined(separator: " ")], queries: queries, strict: false, store: store)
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
    @ObservationIgnored weak var scanner: DataScannerViewController?
    @ObservationIgnored private var job: Task<Void, Never>?

    func reset() { job?.cancel(); hits = []; code = nil; withAnimation(Theme.spring) { phase = .ready } }

    func saw(barcode c: String, store: UserStore) {
        guard phase == .ready, Recognise.isValid(c), c != unknownCode else { return }
        lookUp(c, store: store)
    }

    func lookUp(_ c: String, store: UserStore) {
        job?.cancel()
        code = c
        withAnimation(Theme.spring) { phase = .working("Looking up \(c)") }
        job = Task {
            let r = await Recognise.perfumes(barcode: c, store: store)
            guard !Task.isCancelled else { return }
            if r.isEmpty { unknownCode = c }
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
        if let c = s.codes.first(where: { $0 != unknownCode }) {
            let r = await Recognise.perfumes(barcode: c, store: store)
            guard !Task.isCancelled else { return }
            if !r.isEmpty { code = c; show(r, otherwise: ""); return }
            unknownCode = c
        }
        let r = await Recognise.perfumes(label: s.lines, store: store)
        guard !Task.isCancelled else { return }
        show(r, otherwise: s.lines.isEmpty ? "No lettering could be read. Move closer and keep the name in the frame."
                                           : "Read \u{201C}\(s.lines.prefix(2).joined(separator: " "))\u{201D}, but no perfume matches it. Try the name and house together in the frame.")
    }

    private func show(_ r: [SearchHit], otherwise: String) {
        withAnimation(Theme.spring) { hits = r; phase = r.isEmpty ? .nothing(otherwise) : .found }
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
                if Recognise.isValid(c) { model.lookUp(c, store: store) }
                else { withAnimation(Theme.spring) { model.phase = .nothing("That number isn't a full barcode. Check the digits under the bars and type them all.") } }
            }
            Button("Cancel", role: .cancel) { typed = "" }
        }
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
                Text(model.unknownCode == nil ? "Point at the barcode, or frame the name on the box or bottle and tap the button."
                                              : "Now frame the name on the box and tap the button.")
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
            HStack(spacing: 10) {
                ForEach([Shelf.have, .want]) { shelf in
                    let on = store.isOn(shelf, id)
                    Button {
                        let i = store.id(for: hit)
                        model.confirm(hit)
                        withAnimation(Theme.bouncy) { store.toggle(shelf, i) }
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
            Button("Scan another") { model.reset() }.font(Theme.label(14)).foregroundStyle(Theme.gold).frame(maxWidth: .infinity)
        }
        .padding(18).background(card)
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
        for c in ["3348901250146", "6290362342373", "3348901250147"] {
            let r = Recognise.isValid(c) ? await Recognise.perfumes(barcode: c, store: store) : []
            Demo.log("scan \(c) valid \(Recognise.isValid(c)) -> \(r.prefix(4).map { $0.name + " / " + $0.house })")
        }
        let label = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 1200)).image { c in
            UIColor(white: 0.1, alpha: 1).setFill(); c.fill(CGRect(x: 0, y: 0, width: 900, height: 1200))
            func put(_ s: String, _ size: CGFloat, _ y: CGFloat) {
                (s as NSString).draw(at: CGPoint(x: 90, y: y), withAttributes: [.font: UIFont(name: "Georgia", size: size)!, .foregroundColor: UIColor.white])
            }
            put("SAUVAGE", 130, 300); put("Dior", 90, 520); put("ELIXIR", 70, 700); put("60 ml 2.0 fl.oz.", 34, 980)
        }
        let s = await Recognise.read(label)
        let r = await Recognise.perfumes(label: s.lines, store: store)
        Demo.log("label \(s.lines) -> \(r.prefix(4).map { $0.name + " / " + $0.house })")
        // Your two Sauvages, rated low, must not drag unrelated perfumes down.
        let mine = UserStore()
        func rate(_ k: String, _ v: Double) { if let p = Catalog.shared.perfumes.first(where: { $0.id.contains(k) }) { mine.setRating(v, p.id, toggles: false) } }
        func average() -> String {
            let t = Taste.learn(from: mine), all = Catalog.shared.perfumes.compactMap { p in FactsStore.shared.facts(p.id).flatMap { t.match($0) }?.percent }
            let few = ["bleu-de", "oud-wood", "khamrah", "aventus"].map { k in "\(k) " + (Catalog.shared.perfumes.first { $0.id.contains(k) }.flatMap { FactsStore.shared.facts($0.id) }.flatMap { t.match($0) }.map { "\($0.percent)" } ?? "-") }
            return "average \(all.reduce(0, +) / max(1, all.count)) " + few.joined(separator: ", ")
        }
        rate("1-million", 4); rate("y-edp", 4); rate("silver-mountain", 4); Demo.log("taste without Sauvage: " + average())
        rate("dior-sauvage", 2); Demo.log("taste with Sauvage 2 stars: " + average())
        rate("dior-sauvage", 2.5); Demo.log("taste with Sauvage 2.5 stars: " + average())
        rate("dior-sauvage", 5); Demo.log("taste with Sauvage 5 stars: " + average())
        model.lookUp("6291108737194", store: store)
        while case .working = model.phase { try? await Task.sleep(for: .milliseconds(200)) }
        Demo.log("scan 6291108737194 -> \(model.hits.prefix(4).map { $0.name + " / " + $0.house })")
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
        let v = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce, .code128])], qualityLevel: .balanced,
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
