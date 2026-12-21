import SwiftUI
import WebKit

/// Headline community figures for one perfume, read from its Fragrantica page.
/// Only aggregate numbers are kept (score, vote counts, vote breakdowns, accord strengths). No review text or images.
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
    var rating: Double?
    var votes: Int?
    var accords: [AccordValue]?
    var longevity: [Bucket]?
    var sillage: [Bucket]?
    var gender: [Bucket]?
    var value: [Bucket]?
    var fetched: Date?

    var hasData: Bool { rating != nil || !(accords ?? []).isEmpty || (longevity ?? []).contains { $0.votes != nil } }
}

enum FragranticaCache {
    private static let key = "fragrantica.stats.v1"
    private static let maxAge: TimeInterval = 7 * 24 * 3600

    static func get(_ id: String) -> FragranticaStats? {
        guard let data = UserDefaults.standard.data(forKey: key),
              let all = try? JSONDecoder().decode([String: FragranticaStats].self, from: data),
              let s = all[id], let f = s.fetched, Date().timeIntervalSince(f) < maxAge else { return nil }
        return s
    }

    static func set(_ id: String, _ stats: FragranticaStats) {
        var all: [String: FragranticaStats] = [:]
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([String: FragranticaStats].self, from: data) { all = decoded }
        all[id] = stats
        if all.count > 300 { all = Dictionary(uniqueKeysWithValues: all.sorted { ($0.value.fetched ?? .distantPast) > ($1.value.fetched ?? .distantPast) }.prefix(300).map { ($0.key, $0.value) }) }
        if let data = try? JSONEncoder().encode(all) { UserDefaults.standard.set(data, forKey: key) }
    }
}

// MARK: - Page reader (hidden web view, so the site loads exactly as it does in a browser)

@MainActor
final class FragranticaReader: NSObject, ObservableObject, WKNavigationDelegate {
    enum Phase: Equatable { case idle, loading, done(FragranticaStats), failed }
    @Published var phase: Phase = .idle

    let webView: WKWebView
    private var attempts = 0
    private var key = ""

    override init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 800), configuration: config)
        webView.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"
        super.init()
        webView.navigationDelegate = self
    }

    func load(id: String, name: String, house: String) {
        if let cached = FragranticaCache.get(id) {
            phase = .done(cached)
            return
        }
        key = id
        attempts = 0
        phase = .loading
        webView.load(URLRequest(url: Community.fragrantica(name, house)))
        // Give up after 25 seconds.
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(25))
            guard let self, self.phase == .loading else { return }
            self.webView.stopLoading()
            self.phase = .failed
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in self.tryExtract() }
    }

    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor in if self.phase == .loading { self.phase = .failed } }
    }

    private func tryExtract() {
        guard phase == .loading, let url = webView.url else { return }
        // Wait until the redirect lands on an actual perfume page.
        guard url.host?.contains("fragrantica") == true, url.path.contains("/perfume/") else { return }
        attempts += 1
        webView.evaluateJavaScript(Self.extractor) { [weak self] result, _ in
            guard let self else { return }
            Task { @MainActor in
                guard self.phase == .loading else { return }
                if let json = result as? String, let data = json.data(using: .utf8),
                   var stats = try? JSONDecoder().decode(FragranticaStats.self, from: data), stats.hasData {
                    stats.fetched = Date()
                    FragranticaCache.set(self.key, stats)
                    withAnimation(Theme.spring) { self.phase = .done(stats) }
                    self.webView.stopLoading()
                } else if self.attempts < 6 {
                    // Page may still be rendering (or passing a browser check); retry shortly.
                    try? await Task.sleep(for: .seconds(2))
                    self.tryExtract()
                } else {
                    self.phase = .failed
                }
            }
        }
    }

    /// Reads only aggregate figures from the page.
    static let extractor = #"""
    (() => {
      const out = { url: location.href };
      for (const s of document.querySelectorAll('script[type="application/ld+json"]')) {
        try {
          const j = JSON.parse(s.textContent);
          for (const o of (Array.isArray(j) ? j : [j])) {
            const r = o && o.aggregateRating;
            if (r) {
              out.rating = parseFloat(r.ratingValue);
              out.votes = parseInt(String(r.ratingCount || r.reviewCount || '').replace(/[^0-9]/g, '')) || undefined;
            }
          }
        } catch (e) {}
      }
      const rv = document.querySelector('[itemprop="ratingValue"]');
      if (out.rating === undefined && rv) out.rating = parseFloat(rv.textContent);
      const rc = document.querySelector('[itemprop="ratingCount"]');
      if (out.votes === undefined && rc) out.votes = parseInt(rc.textContent.replace(/[^0-9]/g, '')) || undefined;
      if (isNaN(out.rating)) delete out.rating;

      out.accords = [...document.querySelectorAll('.accord-bar')].map(e => ({
        name: (e.textContent || '').trim(),
        strength: parseFloat(String(e.style.width || '0').replace('%', '')) || 0
      })).filter(a => a.name && a.strength > 0).slice(0, 8);

      const text = (document.body && document.body.innerText) || '';
      const section = (heading) => {
        const i = text.search(new RegExp(heading, 'i'));
        return i < 0 ? '' : text.slice(i, i + 500);
      };
      const grab = (heading, labels) => {
        const sub = section(heading);
        if (!sub) return undefined;
        return labels.map(l => {
          const re = new RegExp('(?:^|\\n)\\s*' + l.replace(/ /g, '\\s+') + '\\s*[:\\n\\t ]\\s*([0-9][0-9,]*)', 'i');
          const m = sub.match(re);
          return { label: l, votes: m ? parseInt(m[1].replace(/,/g, '')) : null };
        });
      };
      out.longevity = grab('longevity', ['very weak', 'weak', 'moderate', 'long lasting', 'eternal']);
      out.sillage = grab('sillage', ['intimate', 'moderate', 'strong', 'enormous']);
      out.gender = grab('gender', ['female', 'more female', 'unisex', 'more male', 'male']);
      out.value = grab('price value', ['way overpriced', 'overpriced', 'ok', 'good value', 'great value']);
      return JSON.stringify(out);
    })()
    """#
}

/// Keeps the hidden web view inside the window so it can load normally.
private struct HiddenWebView: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> UIView {
        let container = UIView(frame: .zero)
        container.isUserInteractionEnabled = false
        container.alpha = 0.01
        container.clipsToBounds = true
        webView.frame = CGRect(x: 0, y: 0, width: 390, height: 800)
        container.addSubview(webView)
        return container
    }
    func updateUIView(_ uiView: UIView, context: Context) {}
}

// MARK: - Card

struct FragranticaSummary: View {
    let id: String
    let name: String
    let house: String
    @StateObject private var reader = FragranticaReader()
    @State private var open: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Community verdict").font(Theme.display(22)).foregroundStyle(Theme.cream)
                    Text("From Fragrantica voters").font(Theme.label(13)).foregroundStyle(Theme.muted)
                }
                Spacer()
                if case .done(let s) = reader.phase, let u = URL(string: s.url) {
                    Button { open = u } label: {
                        HStack(spacing: 3) {
                            Text("Open")
                            Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .bold))
                        }
                        .font(Theme.label(13, .semibold)).foregroundStyle(Theme.gold)
                    }
                }
            }

            Group {
                switch reader.phase {
                case .idle, .loading:
                    shimmer
                case .failed:
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Couldn't read the community figures right now.")
                            .font(Theme.label(14)).foregroundStyle(Theme.muted)
                        Button("Try again") { reader.load(id: id, name: name, house: house) }
                            .font(Theme.label(14, .semibold)).foregroundStyle(Theme.gold)
                    }
                    .padding(16).frame(maxWidth: .infinity, alignment: .leading).card()
                case .done(let s):
                    StatsCard(stats: s)
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                }
            }
        }
        .padding(.horizontal, 20)
        .background(HiddenWebView(webView: reader.webView).frame(width: 1, height: 1))
        .onAppear { if reader.phase == .idle { reader.load(id: id, name: name, house: house) } }
        .inAppBrowser($open)
    }

    private var shimmer: some View {
        TimelineView(.animation(minimumInterval: 1 / 20)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let phase = CGFloat((t.truncatingRemainder(dividingBy: 1.4)) / 1.4)
            VStack(alignment: .leading, spacing: 12) {
                ForEach(0..<4, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 8).fill(Theme.surfaceHigh)
                        .frame(height: i == 0 ? 54 : 14)
                        .frame(maxWidth: i == 0 ? .infinity : CGFloat(220 - i * 30), alignment: .leading)
                }
            }
            .overlay {
                GeometryReader { g in
                    LinearGradient(colors: [.clear, .white.opacity(0.08), .clear], startPoint: .leading, endPoint: .trailing)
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

private struct StatsCard: View {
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
                            .stroke(Theme.accent, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text(String(format: "%.2f", r))
                            .font(Theme.display(22)).foregroundStyle(Theme.cream)
                    }
                    .frame(width: 82, height: 82)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verdict(r)).font(Theme.display(20)).foregroundStyle(Theme.cream)
                        if let v = stats.votes {
                            Text("\(v.formatted()) ratings · out of 5").font(Theme.label(13)).foregroundStyle(Theme.muted)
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

    private func verdict(_ r: Double) -> String {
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
