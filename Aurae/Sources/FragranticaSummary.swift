import SwiftUI
import WebKit

// Fragrantica integration (with the site's permission, per the app owner).
// Only headline figures are read: score, vote counts, vote breakdowns, accord strengths and note names.
// No review text and no images are copied; every card credits Fragrantica and links to the full page.

struct FragranticaRef: Codable, Hashable, Identifiable {
    let url: String
    let name: String
    let house: String
    var id: String { url }

    /// Builds a reference from a perfume URL like /perfume/Parfums-de-Marly/Layton-39314.html
    init?(url: String) {
        guard let u = URL(string: url), u.host?.contains("fragrantica") == true else { return nil }
        let parts = u.pathComponents.filter { $0 != "/" }
        guard parts.count >= 3, parts[0] == "perfume" else { return nil }
        self.url = u.absoluteString
        house = parts[1].replacingOccurrences(of: "-", with: " ")
        var file = parts[2].replacingOccurrences(of: ".html", with: "")
        if let dash = file.lastIndex(of: "-"), Int(file[file.index(after: dash)...]) != nil { file = String(file[..<dash]) }
        name = file.replacingOccurrences(of: "-", with: " ")
    }

    var asRemote: RemoteRef { RemoteRef(slug: "frag:" + url, name: name, house: house, family: "") }
}

struct FragranticaStats: Codable, Hashable {
    struct Bucket: Codable, Hashable {
        let label: String
        let votes: Int?
    }
    struct AccordValue: Codable, Hashable {
        let name: String
        let strength: Double
    }
    var url: String
    var title: String?
    var year: Int?
    var rating: Double?
    var votes: Int?
    var accords: [AccordValue]?
    var top: [String]?
    var heart: [String]?
    var base: [String]?
    var longevity: [Bucket]?
    var sillage: [Bucket]?
    var gender: [Bucket]?
    var value: [Bucket]?
    var fetched: Date?

    var hasData: Bool { rating != nil || !(accords ?? []).isEmpty }
}

enum FragranticaCache {
    private static let statsKey = "fragrantica.stats.v2"
    private static let urlKey = "fragrantica.urls.v2"
    private static let maxAge: TimeInterval = 7 * 24 * 3600

    private static func load<T: Codable>(_ key: String) -> [String: T] {
        guard let d = UserDefaults.standard.data(forKey: key), let v = try? JSONDecoder().decode([String: T].self, from: d) else { return [:] }
        return v
    }
    private static func store<T: Codable>(_ key: String, _ v: [String: T]) {
        if let d = try? JSONEncoder().encode(v) { UserDefaults.standard.set(d, forKey: key) }
    }

    static func stats(_ url: String) -> FragranticaStats? {
        let all: [String: FragranticaStats] = load(statsKey)
        guard let s = all[url], let f = s.fetched, Date().timeIntervalSince(f) < maxAge else { return nil }
        return s
    }
    static func set(_ s: FragranticaStats) {
        var all: [String: FragranticaStats] = load(statsKey)
        all[s.url] = s
        if all.count > 400 {
            all = Dictionary(uniqueKeysWithValues: all.sorted { ($0.value.fetched ?? .distantPast) > ($1.value.fetched ?? .distantPast) }.prefix(400).map { ($0.key, $0.value) })
        }
        store(statsKey, all)
    }
    static func url(for key: String) -> String? { (load(urlKey) as [String: String])[key] }
    static func setURL(_ url: String, for key: String) {
        var all: [String: String] = load(urlKey)
        all[key] = url
        store(urlKey, all)
    }
}

enum FragranticaError: LocalizedError {
    case needsVerification, notFound, timeout
    var errorDescription: String? {
        switch self {
        case .needsVerification: "Fragrantica wants a quick browser check."
        case .notFound: "This perfume wasn't found on Fragrantica."
        case .timeout: "Fragrantica took too long to respond."
        }
    }
}

// MARK: - Engine: one shared web view, jobs run one at a time

@MainActor
final class FragranticaEngine: NSObject, ObservableObject, WKNavigationDelegate {
    static let shared = FragranticaEngine()

    /// Set when the site shows a browser check; the root view presents the web view so the user can pass it once.
    @Published var verifying = false

    let webView: WKWebView
    private var busy = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var loadContinuation: CheckedContinuation<Void, Never>?

    private override init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.suppressesIncrementalRendering = false
        webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: config)
        webView.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
        super.init()
        webView.navigationDelegate = self
    }

    // Serialise jobs on the single web view.
    private func acquire() async {
        if !busy { busy = true; return }
        await withCheckedContinuation { waiters.append($0) }
    }
    private func release() {
        if waiters.isEmpty { busy = false } else { waiters.removeFirst().resume() }
    }

    private func open(_ url: URL) async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            loadContinuation?.resume()
            loadContinuation = c
            webView.load(URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 20))
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in self.loadContinuation?.resume(); self.loadContinuation = nil }
    }
    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor in self.loadContinuation?.resume(); self.loadContinuation = nil }
    }
    nonisolated func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor in self.loadContinuation?.resume(); self.loadContinuation = nil }
    }

    private func eval(_ js: String) async -> String? {
        await withCheckedContinuation { c in
            webView.evaluateJavaScript(js) { r, _ in c.resume(returning: r as? String) }
        }
    }

    private var isChallenge: Bool {
        get async {
            let t = await eval("document.title + '|' + (document.body ? document.body.innerText.slice(0, 300) : '')") ?? ""
            return t.localizedCaseInsensitiveContains("just a moment") || t.localizedCaseInsensitiveContains("verify you are human")
                || t.localizedCaseInsensitiveContains("checking your browser")
        }
    }

    /// Polls a JS expression until it returns a non-empty string.
    private func poll(_ js: String, seconds: Int) async throws -> String {
        for i in 0..<(seconds * 2) {
            if let r = await eval(js), !r.isEmpty, r != "[]", r != "null" { return r }
            if i == 4, await isChallenge {
                verifying = true
                // Wait (up to 2 minutes) for the user to pass the check in the sheet.
                for _ in 0..<240 {
                    try? await Task.sleep(for: .milliseconds(500))
                    if !verifying { break }
                    if !(await isChallenge) { verifying = false; break }
                }
                if await isChallenge { throw FragranticaError.needsVerification }
            }
            try? await Task.sleep(for: .milliseconds(500))
        }
        throw FragranticaError.timeout
    }

    // MARK: Public API

    func search(_ query: String) async throws -> [FragranticaRef] {
        await acquire()
        defer { release() }
        var c = URLComponents(string: "https://www.fragrantica.com/search/")!
        c.queryItems = [URLQueryItem(name: "query", value: query)]
        await open(c.url!)
        let json = try await poll(Self.searchJS, seconds: 14)
        let urls = (try? JSONDecoder().decode([String].self, from: Data(json.utf8))) ?? []
        var seen = Set<String>()
        return urls.compactMap(FragranticaRef.init(url:)).filter { seen.insert($0.url).inserted }
    }

    /// Finds the best Fragrantica page for a perfume and reads its figures.
    func stats(name: String, house: String) async throws -> FragranticaStats {
        let key = (name + "|" + house).lowercased()
        let url: String
        if let known = FragranticaCache.url(for: key) {
            url = known
        } else {
            let results = try await search("\(name) \(house)")
            guard let best = Self.bestMatch(results, name: name, house: house) else { throw FragranticaError.notFound }
            FragranticaCache.setURL(best.url, for: key)
            url = best.url
        }
        return try await stats(url: url)
    }

    func stats(url: String) async throws -> FragranticaStats {
        if let cached = FragranticaCache.stats(url) { return cached }
        await acquire()
        defer { release() }
        guard let u = URL(string: url) else { throw FragranticaError.notFound }
        await open(u)
        let json = try await poll(Self.pageJS, seconds: 16)
        guard var s = try? JSONDecoder().decode(FragranticaStats.self, from: Data(json.utf8)), s.hasData else {
            throw FragranticaError.timeout
        }
        s.url = url
        s.fetched = Date()
        FragranticaCache.set(s)
        return s
    }

    static func bestMatch(_ refs: [FragranticaRef], name: String, house: String) -> FragranticaRef? {
        func norm(_ s: String) -> String {
            s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .init(identifier: "en"))
                .lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
        }
        let n = norm(name), h = norm(house)
        let hWords = Set(h.split(separator: " "))
        return refs.max { score($0) < score($1) }.flatMap { score($0) > 0 ? $0 : nil }

        func score(_ r: FragranticaRef) -> Int {
            let rn = norm(r.name), rh = norm(r.house)
            var s = 0
            if rn == n { s += 10 } else if rn.hasPrefix(n) || n.hasPrefix(rn) { s += 6 } else if rn.contains(n) { s += 3 }
            if rh == h { s += 6 } else if !hWords.isDisjoint(with: Set(rh.split(separator: " "))) { s += 3 }
            if rn.contains("extrait") != n.contains("extrait") { s -= 2 }
            if rn.contains("intense") != n.contains("intense") { s -= 2 }
            return s
        }
    }

    // MARK: Page scripts

    /// Collects perfume page links from the search results (only URLs; names come from the URL itself).
    static let searchJS = #"""
    (() => {
      const links = [...document.querySelectorAll('a[href*="/perfume/"]')]
        .map(a => a.href)
        .filter(h => /\/perfume\/[^/]+\/[^/]+-\d+\.html/.test(h));
      return links.length ? JSON.stringify([...new Set(links)].slice(0, 30)) : '';
    })()
    """#

    /// Reads headline figures and note names from a perfume page.
    static let pageJS = #"""
    (() => {
      const out = {};
      const num = s => { const n = parseFloat(String(s || '').replace(/,/g, '')); return isNaN(n) ? undefined : n; };
      for (const s of document.querySelectorAll('script[type="application/ld+json"]')) {
        try {
          const j = JSON.parse(s.textContent);
          for (const o of (Array.isArray(j) ? j : [j])) {
            if (o && o.aggregateRating) {
              out.rating = num(o.aggregateRating.ratingValue);
              out.votes = num(o.aggregateRating.ratingCount || o.aggregateRating.reviewCount);
            }
            if (o && o.name && !out.title) out.title = String(o.name);
          }
        } catch (e) {}
      }
      const q = sel => document.querySelector(sel);
      if (out.rating === undefined && q('[itemprop="ratingValue"]')) out.rating = num(q('[itemprop="ratingValue"]').textContent);
      if (out.votes === undefined && q('[itemprop="ratingCount"]')) out.votes = num(q('[itemprop="ratingCount"]').textContent);
      if (!out.title && q('h1')) out.title = q('h1').textContent.trim();
      const y = (document.title || '').match(/(19|20)\d\d/); if (y) out.year = parseInt(y[0]);

      out.accords = [...document.querySelectorAll('.accord-bar')].map(e => ({
        name: (e.textContent || '').trim(),
        strength: num(String(e.style.width || '').replace('%', '')) || 0
      })).filter(a => a.name && a.strength > 0).slice(0, 8);

      // Note pyramid: headings followed by note links.
      const tiers = { top: /top notes/i, heart: /middle notes|heart notes/i, base: /base notes/i };
      const heads = [...document.querySelectorAll('h4, h3, b, strong, p')];
      for (const [k, re] of Object.entries(tiers)) {
        const h = heads.find(e => re.test(e.textContent || '') && (e.textContent || '').length < 40);
        if (!h) continue;
        let el = h.nextElementSibling, names = [];
        for (let i = 0; el && i < 3 && names.length === 0; i++, el = el.nextElementSibling) {
          names = [...el.querySelectorAll('a')].map(a => (a.textContent || '').trim()).filter(t => t && t.length < 40);
        }
        if (names.length) out[k] = [...new Set(names)].slice(0, 20);
      }
      if (!out.top && !out.heart && !out.base) {
        const flat = [...document.querySelectorAll('a[href*="/notes/"]')].map(a => (a.textContent || '').trim()).filter(Boolean);
        if (flat.length) out.heart = [...new Set(flat)].slice(0, 20);
      }

      const text = (document.body && document.body.innerText) || '';
      const grab = (heading, labels) => {
        const m = text.match(new RegExp(heading + '[\\s\\S]{0,300}?' + labels[0].replace(/ /g, '\\s+') + '[\\s\\S]{0,500}', 'i'));
        if (!m) return undefined;
        const sub = m[0];
        const res = labels.map(l => {
          const re = new RegExp('(?:^|\\n)\\s*' + l.replace(/ /g, '\\s+') + '\\s*[:\\n\\t ]\\s*([0-9][0-9,]*)', 'i');
          const mm = sub.match(re);
          return { label: l, votes: mm ? parseInt(mm[1].replace(/,/g, '')) : null };
        });
        return res.some(r => r.votes !== null) ? res : undefined;
      };
      out.longevity = grab('longevity', ['very weak', 'weak', 'moderate', 'long lasting', 'eternal']);
      out.sillage = grab('sillage', ['intimate', 'moderate', 'strong', 'enormous']);
      out.gender = grab('gender', ['female', 'more female', 'unisex', 'more male', 'male']);
      out.value = grab('price value', ['way overpriced', 'overpriced', 'ok', 'good value', 'great value']);
      out.url = location.href;
      return (out.rating !== undefined || out.accords.length) ? JSON.stringify(out) : '';
    })()
    """#
}

/// Hosts the engine's web view inside the window (invisible) so pages load and run normally.
struct FragranticaHost: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let v = UIView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        v.isUserInteractionEnabled = false
        v.alpha = 0.011
        v.clipsToBounds = true
        let wv = FragranticaEngine.shared.webView
        wv.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        v.addSubview(wv)
        return v
    }
    func updateUIView(_ uiView: UIView, context: Context) {
        let wv = FragranticaEngine.shared.webView
        if wv.superview !== uiView, !FragranticaEngine.shared.verifying {
            wv.removeFromSuperview()
            wv.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
            uiView.addSubview(wv)
        }
    }
}

/// Shown when Fragrantica asks for a browser check: the user taps through it once and the cookie is kept.
struct VerificationSheet: View {
    @ObservedObject var engine = FragranticaEngine.shared
    var body: some View {
        NavigationStack {
            VisibleWebView(webView: engine.webView)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle("Quick check")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { engine.verifying = false }.fontWeight(.semibold)
                    }
                }
                .safeAreaInset(edge: .top) {
                    Text("Fragrantica wants to confirm you're a person. Complete the check once and Aurae will continue.")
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
        webView.translatesAutoresizingMaskIntoConstraints = true
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        webView.frame = v.bounds
        v.addSubview(webView)
        return v
    }
    func updateUIView(_ uiView: UIView, context: Context) {}
}

// MARK: - Community verdict card

struct FragranticaSummary: View {
    let name: String
    let house: String
    var url: String? = nil
    var onLoaded: ((FragranticaStats) -> Void)? = nil

    enum Phase { case loading, done(FragranticaStats), failed(String) }
    @State private var phase: Phase = .loading
    @State private var open: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Community verdict").font(Theme.display(22)).foregroundStyle(Theme.cream)
                    Text("From Fragrantica voters").font(Theme.label(13)).foregroundStyle(Theme.muted)
                }
                Spacer()
                if case .done(let s) = phase, let u = URL(string: s.url) {
                    Button { open = u } label: {
                        HStack(spacing: 3) {
                            Text("Full page")
                            Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .bold))
                        }
                        .font(Theme.label(13, .semibold)).foregroundStyle(Theme.gold)
                    }
                }
            }
            switch phase {
            case .loading:
                SkeletonCard()
            case .failed(let msg):
                VStack(alignment: .leading, spacing: 10) {
                    Text(msg).font(Theme.label(14)).foregroundStyle(Theme.muted)
                    HStack(spacing: 16) {
                        Button("Try again") { Task { await load() } }
                        Button("Open Fragrantica") { open = Community.fragrantica(name, house) }
                    }
                    .font(Theme.label(14, .semibold)).foregroundStyle(Theme.gold)
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading).card()
            case .done(let s):
                StatsCard(stats: s)
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
            }
        }
        .padding(.horizontal, 20)
        .task { await load() }
        .inAppBrowser($open)
    }

    private func load() async {
        phase = .loading
        do {
            let s: FragranticaStats
            if let url { s = try await FragranticaEngine.shared.stats(url: url) }
            else { s = try await FragranticaEngine.shared.stats(name: name, house: house) }
            withAnimation(Theme.spring) { phase = .done(s) }
            onLoaded?(s)
        } catch {
            withAnimation(Theme.spring) { phase = .failed(error.localizedDescription) }
        }
    }
}

struct SkeletonCard: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let phase = CGFloat(t.truncatingRemainder(dividingBy: 1.4) / 1.4)
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 16) {
                    Circle().fill(Theme.surfaceHigh).frame(width: 70, height: 70)
                    VStack(alignment: .leading, spacing: 8) {
                        RoundedRectangle(cornerRadius: 6).fill(Theme.surfaceHigh).frame(width: 150, height: 16)
                        RoundedRectangle(cornerRadius: 6).fill(Theme.surfaceHigh).frame(width: 110, height: 12)
                    }
                }
                ForEach(0..<3, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 8).fill(Theme.surfaceHigh)
                        .frame(width: CGFloat(260 - i * 40), height: 22)
                }
            }
            .overlay {
                GeometryReader { g in
                    LinearGradient(colors: [.clear, .white.opacity(0.07), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: g.size.width * 0.5)
                        .offset(x: -g.size.width * 0.5 + g.size.width * 1.5 * phase)
                }
                .allowsHitTesting(false)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }
}

struct StatsCard: View {
    let stats: FragranticaStats
    @State private var shown = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let r = stats.rating {
                HStack(spacing: 18) {
                    ZStack {
                        Circle().stroke(Theme.surfaceHigh, lineWidth: 8)
                        Circle()
                            .trim(from: 0, to: shown ? r / 5 : 0)
                            .stroke(AngularGradient(colors: [Theme.copper, Theme.gold, Theme.copper], center: .center), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text(String(format: "%.2f", r))
                            .font(Theme.display(22)).foregroundStyle(Theme.cream)
                    }
                    .frame(width: 82, height: 82)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Self.verdict(r)).font(Theme.display(20)).foregroundStyle(Theme.cream)
                        if let v = stats.votes {
                            Text("\(Int(v).formatted()) ratings · out of 5").font(Theme.label(13)).foregroundStyle(Theme.muted)
                        }
                    }
                }
            }

            if let acc = stats.accords, !acc.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Main accords").font(Theme.label(13, .semibold)).foregroundStyle(Theme.muted)
                    ForEach(Array(acc.prefix(6).enumerated()), id: \.offset) { i, a in
                        bar(label: a.name, fraction: a.strength / 100, color: Theme.color(forAccord: a.name.capitalized), index: i)
                    }
                }
            }

            distribution("Longevity", "hourglass", stats.longevity)
            distribution("Sillage", "wind", stats.sillage)
            distribution("Gender", "person.2.fill", stats.gender)
            distribution("Price value", "tag.fill", stats.value)

            Text("Figures from fragrantica.com, refreshed weekly.")
                .font(Theme.label(11)).foregroundStyle(Theme.muted)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .onAppear { withAnimation(.spring(response: 1.0, dampingFraction: 0.8).delay(0.1)) { shown = true } }
    }

    static func verdict(_ r: Double) -> String {
        switch r {
        case 4.3...: "Widely loved"
        case 4.0..<4.3: "Very well liked"
        case 3.6..<4.0: "Liked"
        case 3.0..<3.6: "Divisive"
        default: "Polarising"
        }
    }

    @ViewBuilder
    private func distribution(_ title: String, _ symbol: String, _ buckets: [FragranticaStats.Bucket]?) -> some View {
        if let buckets, buckets.contains(where: { ($0.votes ?? 0) > 0 }) {
            let total = Double(buckets.compactMap(\.votes).reduce(0, +))
            let top = buckets.max { ($0.votes ?? 0) < ($1.votes ?? 0) }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(title, systemImage: symbol).font(Theme.label(14, .semibold)).foregroundStyle(Theme.cream)
                    Spacer()
                    if let top { Text(top.label.capitalized).font(Theme.label(13, .semibold)).foregroundStyle(Theme.gold) }
                }
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(Array(buckets.enumerated()), id: \.offset) { i, b in
                        let f = total > 0 ? Double(b.votes ?? 0) / total : 0
                        VStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(b.label == top?.label ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.gold.opacity(0.35)))
                                .frame(height: shown ? max(4, 56 * f) : 4)
                                .animation(.spring(response: 0.8, dampingFraction: 0.75).delay(Double(i) * 0.05), value: shown)
                            Text(b.label).font(Theme.label(9)).foregroundStyle(Theme.muted)
                                .lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.8)
                            Text("\(Int((f * 100).rounded()))%").font(Theme.label(10, .semibold)).foregroundStyle(Theme.cream)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 100, alignment: .bottom)
            }
        }
    }

    private func bar(label: String, fraction: Double, color: Color, index: Int) -> some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.surfaceHigh)
                Capsule().fill(color.gradient)
                    .frame(width: shown ? max(20, g.size.width * min(1, fraction)) : 20)
                Text(label.lowercased()).font(Theme.label(12, .semibold)).foregroundStyle(.black.opacity(0.75)).padding(.leading, 10)
            }
        }
        .frame(height: 26)
        .animation(.spring(response: 0.8, dampingFraction: 0.75).delay(Double(index) * 0.06), value: shown)
    }
}

// MARK: - A perfume found only on Fragrantica

struct FragranticaPerfumeView: View {
    let ref: FragranticaRef
    @Environment(UserStore.self) private var store
    @State private var stats: FragranticaStats?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                FlaconView(seed: ref.url.stableSeed, liquid: liquid, title: ref.name, subtitle: ref.house, interactive: true)
                    .frame(height: 300)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 10)
                VStack(alignment: .leading, spacing: 12) {
                    NavigationLink(value: Route.liveHouse(ref.house)) {
                        HStack(spacing: 4) {
                            Text(ref.house.uppercased()).tracking(1.6)
                            Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
                        }
                        .font(Theme.label(13, .semibold)).foregroundStyle(Theme.gold)
                    }
                    Text(ref.name).font(Theme.display(36)).foregroundStyle(Theme.cream)
                    if let y = stats?.year { Pill(text: String(y), symbol: "calendar", color: Theme.cream) }
                    ShelfButtons(perfumeId: ref.asRemote.id)
                    LikeRating(perfumeId: ref.asRemote.id)
                }
                .padding(.horizontal, 20)
                .appearIn()

                FragranticaSummary(name: ref.name, house: ref.house, url: ref.url) { s in
                    withAnimation(Theme.spring) { stats = s }
                }

                if let s = stats, (s.top ?? []).count + (s.heart ?? []).count + (s.base ?? []).count > 0 {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Fragrance notes").font(Theme.display(22)).foregroundStyle(Theme.cream)
                        LivePyramid(pyramid: ScentoPerfume.Pyramid(top: s.top, heart: s.heart, base: s.base), signature: [])
                    }
                    .padding(.horizontal, 20)
                    .transition(.opacity)
                }

                CommunityLinks(name: ref.name, house: ref.house)
                TabBarSpacer()
            }
        }
        .scrollIndicators(.hidden)
        .background(AmbientBackground(colors: liquid))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { store.register(ref.asRemote) }
    }

    private var liquid: [Color] {
        let accs = stats?.accords?.prefix(3).map { Theme.color(forAccord: $0.name.capitalized) } ?? []
        return accs.isEmpty ? [Theme.gold, Theme.copper] : accs
    }
}
