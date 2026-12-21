import SwiftUI
import SafariServices

// MARK: - Loading helper

enum Loadable<T> {
    case loading, loaded(T), failed(String)
}

struct LoadingView: View {
    @State private var spin = false
    var body: some View {
        VStack(spacing: 14) {
            Circle()
                .trim(from: 0, to: 0.7)
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .frame(width: 34, height: 34)
                .rotationEffect(.degrees(spin ? 360 : 0))
                .animation(.linear(duration: 0.9).repeatForever(autoreverses: false), value: spin)
            Text("Loading from Scento…").font(Theme.label(13)).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
        .onAppear { spin = true }
    }
}

struct ErrorCard: View {
    let message: String
    var retry: () -> Void
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "wifi.exclamationmark").font(.system(size: 30)).foregroundStyle(Theme.gold)
            Text(message).font(Theme.label(14)).foregroundStyle(Theme.cream).multilineTextAlignment(.center)
            Button("Try again", action: retry)
                .font(Theme.label(14, .semibold))
                .padding(.horizontal, 16).padding(.vertical, 8)
                .foregroundStyle(Theme.ink)
                .background(Theme.accent, in: Capsule())
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .card()
        .padding(20)
    }
}

struct ScentoCredit: View {
    var link: ScentoLink? = nil
    @State private var open: URL?
    var body: some View {
        Button {
            open = link?.url ?? URL(string: "https://www.scento.com")
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "info.circle")
                Text("Data from the Scento Perfume API")
                if link != nil { Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .bold)) }
            }
            .font(Theme.label(12))
            .foregroundStyle(Theme.muted)
        }
        .padding(.horizontal, 20)
        .inAppBrowser($open)
    }
}

// MARK: - In-app browser

struct SafariView: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        let config = SFSafariViewController.Configuration()
        config.entersReaderIfAvailable = false
        let vc = SFSafariViewController(url: url, configuration: config)
        vc.preferredControlTintColor = UIColor(Theme.gold)
        vc.preferredBarTintColor = UIColor(Theme.ink)
        vc.dismissButtonStyle = .close
        return vc
    }
    func updateUIViewController(_ vc: SFSafariViewController, context: Context) {}
}

extension URL: @retroactive Identifiable {
    public var id: String { absoluteString }
}

extension View {
    func inAppBrowser(_ url: Binding<URL?>) -> some View {
        sheet(item: url) { u in
            SafariView(url: u).ignoresSafeArea()
        }
    }
}

// MARK: - Community reviews card (opens the real pages on Fragrantica / Parfumo)

struct CommunityLinks: View {
    let name: String
    let house: String
    @State private var open: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Community reviews").font(Theme.display(22)).foregroundStyle(Theme.cream)
                Text("Read live ratings, rankings and thousands of reviews on the big fragrance communities")
                    .font(Theme.label(13)).foregroundStyle(Theme.muted)
            }
            HStack(spacing: 10) {
                siteButton("Fragrantica", symbol: "text.bubble.fill", colors: [Color(red: 0.86, green: 0.36, blue: 0.55), Color(red: 0.62, green: 0.22, blue: 0.45)]) {
                    open = Community.fragrantica(name, house)
                }
                siteButton("Parfumo", symbol: "star.bubble.fill", colors: [Color(red: 0.30, green: 0.55, blue: 0.85), Color(red: 0.20, green: 0.35, blue: 0.70)]) {
                    open = Community.parfumo(name, house)
                }
            }
        }
        .padding(.horizontal, 20)
        .inAppBrowser($open)
    }

    private func siteButton(_ title: String, symbol: String, colors: [Color], action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: symbol).font(.system(size: 22))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(Theme.display(18))
                    HStack(spacing: 3) {
                        Text("Reviews & ratings")
                        Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .bold))
                    }
                    .font(Theme.label(11, .semibold))
                    .opacity(0.85)
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: colors[0].opacity(0.4), radius: 12, y: 6)
        }
        .buttonStyle(PressableStyle())
    }
}

// MARK: - Live perfume

struct LivePerfumeView: View {
    let ref: RemoteRef
    @Environment(UserStore.self) private var store
    @State private var state: Loadable<Folio<ScentoPerfume>> = .loading
    @State private var neighbours: [ScentoRef] = []
    @State private var showReview = false

    private var userId: String { ref.id }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                header
                switch state {
                case .loading:
                    LoadingView()
                case .failed(let msg):
                    ErrorCard(message: msg) { Task { await load() } }
                case .loaded(let folio):
                    details(folio)
                }
                TabBarSpacer()
            }
        }
        .scrollIndicators(.hidden)
        .background(AmbientBackground(colors: liveColors))
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .onAppear { store.register(ref) }
        .sheet(isPresented: $showReview) {
            LiveReviewComposer(id: userId, name: ref.name, house: ref.house)
                .presentationCornerRadius(32)
        }
    }

    private var liveColors: [Color] {
        [Theme.color(forScentoFamily: ref.family), Theme.copper]
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            LiveBottle(name: ref.name, house: ref.house, family: ref.family)
                .frame(height: 240)
                .frame(maxWidth: .infinity)
                .padding(.top, 10)
            if !ref.house.isEmpty {
                NavigationLink(value: Route.liveHouse(ref.house)) {
                    HStack(spacing: 4) {
                        Text(ref.house.uppercased()).tracking(1.6)
                        Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
                    }
                    .font(Theme.label(13, .semibold))
                    .foregroundStyle(Theme.gold)
                }
            }
            Text(ref.name).font(Theme.display(38)).foregroundStyle(Theme.cream)
            shelfRow
            HStack {
                Text("Your rating").font(Theme.label(13, .semibold)).foregroundStyle(Theme.muted)
                Spacer()
                StarRating(value: store.entry(userId).rating, size: 22) { v in
                    withAnimation(Theme.bouncy) { store.setRating(v, userId) }
                }
            }
            .padding(16)
            .card()
        }
        .padding(.horizontal, 20)
        .appearIn()
    }

    private var shelfRow: some View {
        HStack(spacing: 8) {
            ForEach(Shelf.allCases) { shelf in
                let on = store.isOn(shelf, userId)
                Button {
                    withAnimation(Theme.bouncy) { store.toggle(shelf, userId) }
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: shelf.symbol).font(.system(size: 18, weight: .semibold))
                            .symbolEffect(.bounce, value: on)
                        Text(shelf.short).font(Theme.label(11, .semibold))
                    }
                    .foregroundStyle(on ? Theme.ink : Theme.cream)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(on ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.surface), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.line))
                }
                .buttonStyle(PressableStyle(scale: 0.92))
                .sensoryFeedback(.impact(weight: .light), trigger: on)
            }
        }
    }

    @ViewBuilder
    private func details(_ folio: Folio<ScentoPerfume>) -> some View {
        let p = folio.detail
        VStack(alignment: .leading, spacing: 26) {
            FlowLayout(spacing: 6) {
                if let c = p.concentration { Pill(text: c.capitalized, symbol: "drop.fill", color: Theme.cream) }
                if let y = p.year { Pill(text: String(y), symbol: "calendar", color: Theme.cream) }
                if let f = p.family {
                    NavigationLink(value: Route.liveFamily(f.scentoSlug)) {
                        Pill(text: f, symbol: "circle.hexagongrid.fill", color: Theme.color(forScentoFamily: f))
                    }
                }
                if let s = p.subfamily { Pill(text: s, color: Theme.color(forScentoFamily: s)) }
            }
            .padding(.horizontal, 20)

            if let character = p.character ?? folio.lede {
                block("Character") {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(character)
                            .font(.system(size: 16, design: .serif))
                            .foregroundStyle(Theme.cream.opacity(0.9))
                            .lineSpacing(4)
                        if let words = p.character_words, !words.isEmpty {
                            FlowLayout(spacing: 6) {
                                ForEach(words, id: \.self) { Pill(text: $0, color: Theme.gold) }
                            }
                        }
                    }
                }
            }

            if let pyr = p.pyramid {
                block("Fragrance notes") { LivePyramid(pyramid: pyr, signature: p.signature_materials ?? []) }
            } else if let notes = p.notes, !notes.isEmpty {
                block("Notes") {
                    FlowLayout(spacing: 8) { ForEach(notes, id: \.self) { LiveNoteChip(name: $0) } }
                }
            }

            if let perfumer = p.perfumer {
                block("Perfumer") {
                    Label(perfumer, systemImage: "person.crop.circle.fill")
                        .font(Theme.label(16, .semibold)).foregroundStyle(Theme.cream)
                }
            }

            if let wears = p.wears {
                block("When it shines") { WearsRow(wears: wears) }
            }

            CommunityLinks(name: ref.name, house: ref.house)

            block("Your votes", subtitle: "How it performs on you") { VotesPanel(perfumeId: userId) }

            liveReviews

            if !neighbours.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    SectionHeader(title: "Reminds me of", subtitle: "Perfumes that share its structure")
                    LiveShelf(items: neighbours)
                }
            }

            ScentoCredit(link: folio.scento_page)
        }
        .appearIn(0.05)
    }

    private var liveReviews: some View {
        let reviews = store.reviews(for: userId)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Your notes").font(Theme.display(22)).foregroundStyle(Theme.cream)
                Spacer()
                Button { showReview = true } label: {
                    Label("Write", systemImage: "square.and.pencil")
                        .font(Theme.label(14, .semibold))
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .foregroundStyle(Theme.ink)
                        .background(Theme.accent, in: Capsule())
                }
                .buttonStyle(PressableStyle())
            }
            ForEach(reviews) { r in
                ReviewCard(review: r)
                    .contextMenu {
                        Button("Delete", systemImage: "trash", role: .destructive) { withAnimation { store.delete(r) } }
                    }
            }
        }
        .padding(.horizontal, 20)
    }

    private func block<C: View>(_ title: String, subtitle: String? = nil, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.display(22)).foregroundStyle(Theme.cream)
                if let subtitle { Text(subtitle).font(Theme.label(13)).foregroundStyle(Theme.muted) }
            }
            content()
        }
        .padding(.horizontal, 20)
    }

    private func load() async {
        state = .loading
        do {
            let folio = try await ScentoAPI.shared.perfume(ref.slug)
            withAnimation(Theme.spring) { state = .loaded(folio) }
            if let n = try? await ScentoAPI.shared.neighbours(ref.slug) {
                withAnimation(Theme.spring) { neighbours = n.detail.neighbours ?? [] }
            }
        } catch {
            state = .failed(error.localizedDescription)
        }
    }
}

struct LivePyramid: View {
    let pyramid: ScentoPerfume.Pyramid
    let signature: [String]
    @State private var revealed = 0

    var body: some View {
        let tiers: [(String, String, [String])] = [
            ("Top notes", "First impression · minutes", pyramid.top ?? []),
            ("Heart notes", "The character · hours", pyramid.heart ?? []),
            ("Base notes", "The trail · all day", pyramid.base ?? []),
        ]
        VStack(alignment: .leading, spacing: 18) {
            ForEach(Array(tiers.enumerated()), id: \.offset) { index, tier in
                if !tier.2.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 10) {
                            PyramidGlyph(level: index)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(tier.0).font(Theme.label(15, .semibold)).foregroundStyle(Theme.cream)
                                Text(tier.1).font(Theme.label(12)).foregroundStyle(Theme.muted)
                            }
                        }
                        FlowLayout(spacing: 8) {
                            ForEach(tier.2, id: \.self) { LiveNoteChip(name: $0, signature: signature.contains($0)) }
                        }
                    }
                    .opacity(revealed > index ? 1 : 0)
                    .offset(x: revealed > index ? 0 : -24)
                }
            }
            if !signature.isEmpty {
                Label("Signature materials are outlined in gold", systemImage: "sparkles")
                    .font(Theme.label(12)).foregroundStyle(Theme.muted)
            }
        }
        .onAppear {
            for i in 0..<3 {
                withAnimation(Theme.spring.delay(0.15 + Double(i) * 0.18)) { revealed = max(revealed, i + 1) }
            }
        }
    }
}

/// A note chip for live data: links to the bundled note page when known, else to the live note page.
struct LiveNoteChip: View {
    let name: String
    var signature = false

    var body: some View {
        let local = Catalog.shared.notes.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }
        let family = local?.family ?? "Other"
        NavigationLink(value: local.map { Route.note($0.id) } ?? Route.liveNote(name)) {
            HStack(spacing: 8) {
                ZStack {
                    Circle().fill(Theme.color(forFamily: family).gradient)
                    Image(systemName: Theme.symbol(forFamily: family))
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.black.opacity(0.6))
                }
                .frame(width: 24, height: 24)
                Text(name).font(Theme.label(13, .medium)).foregroundStyle(Theme.cream)
            }
            .padding(.leading, 5).padding(.trailing, 12).padding(.vertical, 5)
            .background(Theme.surfaceHigh, in: Capsule())
            .overlay(Capsule().strokeBorder(signature ? Theme.gold : .clear, lineWidth: 1.5))
        }
        .buttonStyle(PressableStyle())
    }
}

struct WearsRow: View {
    let wears: ScentoPerfume.Wears
    var body: some View {
        let all: [(String, String, Bool)] = [
            ("Spring", "leaf.fill", has(wears.seasons, "spring")),
            ("Summer", "sun.max.fill", has(wears.seasons, "summer")),
            ("Autumn", "wind", has(wears.seasons, "autumn") || has(wears.seasons, "fall")),
            ("Winter", "snowflake", has(wears.seasons, "winter")),
            ("Day", "sun.horizon.fill", has(wears.hours, "day")),
            ("Evening", "moon.stars.fill", has(wears.hours, "evening") || has(wears.hours, "night")),
        ]
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(Array(all.enumerated()), id: \.offset) { i, item in
                VStack(spacing: 6) {
                    Image(systemName: item.1).font(.system(size: 20))
                    Text(item.0).font(Theme.label(12, .semibold))
                }
                .foregroundStyle(item.2 ? Theme.ink : Theme.muted.opacity(0.6))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(item.2 ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.surface), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .appearIn(Double(i) * 0.05)
            }
        }
    }
    private func has(_ list: [String]?, _ v: String) -> Bool { list?.contains { $0.lowercased() == v } ?? false }
}

/// Procedural bottle for live perfumes, coloured by Scento family.
struct LiveBottle: View {
    let name: String
    let house: String
    let family: String
    @State private var float = false
    var body: some View {
        let c = Theme.color(forScentoFamily: family)
        let seed = (name + house).stableSeed
        VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 5)
                .fill(LinearGradient(colors: [Theme.gold, Theme.copper, Theme.gold.opacity(0.7)], startPoint: .leading, endPoint: .trailing))
                .frame(width: 54, height: 34)
            Rectangle().fill(.white.opacity(0.25)).frame(width: 26, height: 12)
            ZStack {
                RoundedRectangle(cornerRadius: seed % 2 == 0 ? 22 : 60, style: .continuous)
                    .fill(LinearGradient(colors: [c.opacity(0.9), c.opacity(0.55)], startPoint: .top, endPoint: .bottom))
                RoundedRectangle(cornerRadius: seed % 2 == 0 ? 22 : 60, style: .continuous)
                    .fill(LinearGradient(colors: [.white.opacity(0.35), .clear, .black.opacity(0.2)], startPoint: .leading, endPoint: .trailing))
                VStack(spacing: 2) {
                    Text(house.uppercased()).font(.system(size: 8, weight: .semibold)).tracking(1.2).lineLimit(1)
                    Text(name).font(.system(size: 14, weight: .semibold, design: .serif)).lineLimit(2).multilineTextAlignment(.center)
                }
                .foregroundStyle(.black.opacity(0.72))
                .padding(6)
                .frame(width: 110)
                .background(.white.opacity(0.75), in: RoundedRectangle(cornerRadius: 4))
            }
            .frame(width: 150, height: 170)
        }
        .shadow(color: c.opacity(0.45), radius: 24, y: 14)
        .offset(y: float ? -5 : 5)
        .onAppear { withAnimation(.easeInOut(duration: 3).repeatForever(autoreverses: true)) { float = true } }
    }
}

// MARK: - Live lists

struct LiveRow: View {
    let item: ScentoRef
    var subtitle: String? = nil
    var body: some View {
        NavigationLink(value: Route.live(item.asRemote)) {
            HStack(spacing: 14) {
                let c = Theme.color(forScentoFamily: item.family ?? "")
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(c.opacity(0.25))
                    Image(systemName: "drop.fill").font(.system(size: 22)).foregroundStyle(c.gradient)
                }
                .frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.name).font(Theme.display(17)).foregroundStyle(Theme.cream).lineLimit(1)
                    Text([item.house, item.family].compactMap { $0 }.joined(separator: " · "))
                        .font(Theme.label(13)).foregroundStyle(Theme.muted).lineLimit(1)
                    if let subtitle {
                        Text(subtitle).font(Theme.label(11)).foregroundStyle(Theme.gold).lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.muted)
            }
            .padding(10)
            .card(18)
        }
        .buttonStyle(PressableStyle(scale: 0.98))
    }
}

struct LiveCard: View {
    let ref: RemoteRef
    var width: CGFloat = 158
    var body: some View {
        NavigationLink(value: Route.live(ref)) {
            VStack(alignment: .leading, spacing: 10) {
                ZStack {
                    RadialGradient(colors: [Theme.color(forScentoFamily: ref.family).opacity(0.35), .clear], center: .center, startRadius: 4, endRadius: width * 0.7)
                    LiveBottle(name: ref.name, house: ref.house, family: ref.family)
                        .scaleEffect(width / 260)
                }
                .frame(width: width, height: width * 1.12)
                .clipped()
                VStack(alignment: .leading, spacing: 2) {
                    Text(ref.house.uppercased()).font(Theme.label(10, .semibold)).tracking(1.2).foregroundStyle(Theme.gold).lineLimit(1)
                    Text(ref.name).font(Theme.display(16)).foregroundStyle(Theme.cream).lineLimit(1)
                    Text(ref.family.isEmpty ? "Live" : ref.family).font(Theme.label(12)).foregroundStyle(Theme.muted).lineLimit(1)
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
            }
            .frame(width: width)
            .card()
        }
        .buttonStyle(PressableStyle())
    }
}

struct LiveShelf: View {
    let items: [ScentoRef]
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 14) {
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        LiveCard(ref: item.asRemote)
                        if let diff = item.difference {
                            Text(diff).font(Theme.label(11)).foregroundStyle(Theme.muted).lineLimit(3).frame(width: 158, alignment: .leading)
                        }
                    }
                    .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                        content.scaleEffect(phase.isIdentity ? 1 : 0.9).opacity(phase.isIdentity ? 1 : 0.6)
                    }
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal, 20)
        }
        .scrollTargetBehavior(.viewAligned)
    }
}

// MARK: - Live house

struct LiveHouseView: View {
    let name: String
    @State private var state: Loadable<Folio<ScentoHouse>> = .loading
    @State private var more: [ScentoRef] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(name).font(Theme.display(38)).foregroundStyle(Theme.cream).padding(.horizontal, 20)
                switch state {
                case .loading: LoadingView()
                case .failed(let m): ErrorCard(message: m) { Task { await load() } }
                case .loaded(let folio): content(folio)
                }
                TabBarSpacer()
            }
            .padding(.top, 10)
        }
        .background(AmbientBackground())
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    @ViewBuilder
    private func content(_ folio: Folio<ScentoHouse>) -> some View {
        let h = folio.detail
        VStack(alignment: .leading, spacing: 20) {
            FlowLayout(spacing: 6) {
                if let c = h.country { Pill(text: c, symbol: "globe", color: Theme.cream) }
                if let t = h.type { Pill(text: t.capitalized, symbol: "building.columns.fill", color: Theme.cream) }
                if let f = h.founded?.value { Pill(text: "Founded \(String(f))", symbol: "calendar", color: Theme.cream) }
                if let n = h.perfumes_in_database { Pill(text: "\(n) perfumes", symbol: "drop.fill", color: Theme.gold) }
            }
            .padding(.horizontal, 20)
            if let style = h.style ?? folio.lede {
                Text(style).font(.system(size: 16, design: .serif)).foregroundStyle(Theme.cream.opacity(0.88)).padding(.horizontal, 20)
            }
            if let spread = h.families_spread, !spread.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Style spread").font(Theme.display(20)).foregroundStyle(Theme.cream)
                    let maxV = Double(spread.values.max() ?? 1)
                    AccordBarsLive(items: spread.sorted { $0.value > $1.value }.map { ($0.key, Double($0.value) / maxV) })
                }
                .padding(.horizontal, 20)
            }
            let list = (h.signatures ?? []) + more
            if !list.isEmpty {
                SectionHeader(title: "Perfumes")
                LazyVStack(spacing: 10) { ForEach(list) { LiveRow(item: $0) } }
                    .padding(.horizontal, 20)
            }
            ScentoCredit(link: folio.scento_page)
        }
        .appearIn()
    }

    private func load() async {
        state = .loading
        do {
            var folio = try await ScentoAPI.shared.house(name.scentoSlug)
            if folio.detail.found == false {
                folio = try await ScentoAPI.shared.house(name)
            }
            withAnimation(Theme.spring) { state = .loaded(folio) }
            // Fill in the rest of the house's perfumes through search.
            if let s = try? await ScentoAPI.shared.search(name, kind: "perfume") {
                let known = Set((folio.detail.signatures ?? []).map(\.name))
                let extra = (s.detail.matches ?? []).filter { ($0.house ?? "").caseInsensitiveCompare(name) == .orderedSame && !known.contains($0.name) }
                withAnimation(Theme.spring) { more = extra }
            }
        } catch {
            state = .failed(error.localizedDescription)
        }
    }
}

struct AccordBarsLive: View {
    let items: [(String, Double)]
    @State private var grown = false
    var body: some View {
        VStack(spacing: 8) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                GeometryReader { geo in
                    let c = Theme.color(forScentoFamily: item.0)
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.surfaceHigh)
                        Capsule().fill(c.gradient)
                            .frame(width: grown ? max(24, geo.size.width * item.1) : 18)
                        Text(item.0).font(Theme.label(12, .semibold)).foregroundStyle(.black.opacity(0.75)).padding(.leading, 12)
                            .opacity(grown ? 1 : 0)
                    }
                }
                .frame(height: 28)
                .animation(.spring(response: 0.8, dampingFraction: 0.75).delay(Double(i) * 0.06), value: grown)
            }
        }
        .onAppear { grown = true }
    }
}

// MARK: - Live family

struct LiveFamilyView: View {
    let familyId: String
    @State private var state: Loadable<Folio<ScentoFamily>> = .loading

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                switch state {
                case .loading: LoadingView()
                case .failed(let m): ErrorCard(message: m) { Task { await load() } }
                case .loaded(let folio):
                    let f = folio.detail
                    let name = f.family ?? familyId
                    VStack(alignment: .leading, spacing: 10) {
                        Circle().fill(Theme.color(forScentoFamily: name).gradient).frame(width: 56, height: 56)
                            .shadow(color: Theme.color(forScentoFamily: name).opacity(0.7), radius: 20)
                        Text(name).font(Theme.display(36)).foregroundStyle(Theme.cream)
                        if let d = f.definition { Text(d).font(.system(size: 16, design: .serif)).foregroundStyle(Theme.cream.opacity(0.88)) }
                        if let n = f.perfumes { Pill(text: "\(n) perfumes", symbol: "drop.fill", color: Theme.gold) }
                    }
                    .padding(.horizontal, 20)
                    .appearIn()
                    if let ex = f.exemplars, !ex.isEmpty {
                        SectionHeader(title: "Defining perfumes")
                        LazyVStack(spacing: 10) { ForEach(ex) { LiveRow(item: $0) } }.padding(.horizontal, 20)
                    }
                    if let nb = f.neighbouring_families, !nb.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Neighbouring families").font(Theme.display(20)).foregroundStyle(Theme.cream)
                            FlowLayout(spacing: 8) {
                                ForEach(nb, id: \.self) { n in
                                    NavigationLink(value: Route.liveFamily(n.scentoSlug)) { Pill(text: n, color: Theme.color(forScentoFamily: n)) }
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                    ScentoCredit(link: folio.scento_page)
                }
                TabBarSpacer()
            }
            .padding(.top, 10)
        }
        .background(AmbientBackground())
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        state = .loading
        do {
            let f = try await ScentoAPI.shared.family(familyId)
            withAnimation(Theme.spring) { state = .loaded(f) }
        } catch { state = .failed(error.localizedDescription) }
    }
}

// MARK: - Live note

struct LiveNoteView: View {
    let name: String
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(name).font(Theme.display(38)).foregroundStyle(Theme.cream).padding(.horizontal, 20)
                LiveNoteSection(name: name)
                TabBarSpacer()
            }
            .padding(.top, 10)
        }
        .background(AmbientBackground())
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Live material info plus every perfume in Scento that uses the note. Used on note pages.
struct LiveNoteSection: View {
    let name: String
    @State private var material: Folio<ScentoMaterial>?
    @State private var matches: [ScentoRef] = []
    @State private var total = 0
    @State private var next: String?
    @State private var loading = true
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let m = material?.detail, m.found != false {
                VStack(alignment: .leading, spacing: 10) {
                    if let s = m.smells_like {
                        Label { Text(s) } icon: { Image(systemName: "nose.fill") }
                            .font(Theme.label(14)).foregroundStyle(Theme.cream.opacity(0.9))
                    }
                    FlowLayout(spacing: 6) {
                        if let n = m.natural_or_synthetic { Pill(text: n.capitalized, symbol: "flask.fill", color: Theme.cream) }
                        if let f = m.scento_family {
                            NavigationLink(value: Route.liveFamily(f.scentoSlug)) { Pill(text: f, color: Theme.color(forScentoFamily: f)) }
                        }
                    }
                    if let pairs = m.pairs_well_with, !pairs.isEmpty {
                        Text("Pairs well with").font(Theme.label(13, .semibold)).foregroundStyle(Theme.muted)
                        FlowLayout(spacing: 8) { ForEach(pairs, id: \.self) { LiveNoteChip(name: $0) } }
                    }
                }
                .padding(16)
                .card()
                .padding(.horizontal, 20)
                .appearIn()
            }

            if !matches.isEmpty {
                SectionHeader(title: "All perfumes with \(name)", subtitle: "\(total) in the live database")
                LazyVStack(spacing: 10) {
                    ForEach(matches) { item in
                        LiveRow(item: item, subtitle: item.tier_hits?.values.first.map { "\($0.capitalized) note" })
                    }
                    if next != nil {
                        Button("Load more") { Task { await loadMore() } }
                            .font(Theme.label(14, .semibold)).foregroundStyle(Theme.gold)
                            .padding(.vertical, 10)
                    }
                }
                .padding(.horizontal, 20)
                ScentoCredit(link: material?.scento_page)
            } else if loading {
                LoadingView()
            } else if let error {
                ErrorCard(message: error) { Task { await load() } }
            }
        }
        .task { await load() }
    }

    private func load() async {
        loading = true
        error = nil
        material = try? await ScentoAPI.shared.material(name)
        do {
            let m = try await ScentoAPI.shared.match(materials: [name])
            withAnimation(Theme.spring) {
                matches = m.detail.perfumes ?? []
                total = m.detail.total ?? matches.count
                next = m.continuation
            }
        } catch let e {
            error = e.localizedDescription
        }
        loading = false
    }

    private func loadMore() async {
        guard let token = next else { return }
        if let m = try? await ScentoAPI.shared.match(materials: [name], continuation: token) {
            withAnimation(Theme.spring) {
                matches += m.detail.perfumes ?? []
                next = m.continuation
            }
        }
    }
}

// MARK: - Families strip for Discover

struct LiveFamiliesStrip: View {
    @State private var families: [ScentoFamilyNode] = []
    var body: some View {
        Group {
            if families.isEmpty {
                Color.clear.frame(height: 1)
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    SectionHeader(title: "Scent families", subtitle: "Live from Scento's database")
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(families) { f in
                                NavigationLink(value: Route.liveFamily(f.id)) {
                                    let c = Theme.color(forScentoFamily: f.name)
                                    VStack(alignment: .leading, spacing: 8) {
                                        Circle().fill(c.gradient).frame(width: 30, height: 30).shadow(color: c.opacity(0.6), radius: 8)
                                        Text(f.name).font(Theme.display(17)).foregroundStyle(Theme.cream)
                                        Text(f.definition ?? "").font(Theme.label(11)).foregroundStyle(Theme.muted).lineLimit(3)
                                        Spacer(minLength: 0)
                                        Text("\(f.perfumes ?? 0) perfumes").font(Theme.label(11, .semibold)).foregroundStyle(c)
                                    }
                                    .padding(14)
                                    .frame(width: 170, height: 170, alignment: .leading)
                                    .background(LinearGradient(colors: [c.opacity(0.2), Theme.surface], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.line))
                                }
                                .buttonStyle(PressableStyle())
                                .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                                    content.scaleEffect(phase.isIdentity ? 1 : 0.9).opacity(phase.isIdentity ? 1 : 0.6)
                                }
                            }
                        }
                        .scrollTargetLayout()
                        .padding(.horizontal, 20)
                    }
                    .scrollTargetBehavior(.viewAligned)
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .task {
            guard families.isEmpty, let f = try? await ScentoAPI.shared.families() else { return }
            withAnimation(Theme.spring) { families = f.detail.tree ?? [] }
        }
    }
}

// MARK: - Review composer for live perfumes

struct LiveReviewComposer: View {
    let id: String
    let name: String
    let house: String
    @Environment(UserStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var rating = 0
    @State private var title = ""
    @State private var text = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading) {
                        Text(name).font(Theme.display(24)).foregroundStyle(Theme.cream)
                        Text(house).font(Theme.label(13)).foregroundStyle(Theme.muted)
                    }
                    StarRating(value: rating, size: 32) { v in withAnimation(Theme.bouncy) { rating = v } }
                    TextField("Headline (optional)", text: $title)
                        .font(Theme.display(18)).padding(14)
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14))
                    TextField("How does it smell on you?", text: $text, axis: .vertical)
                        .lineLimit(6...14).padding(14)
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14))
                }
                .padding(20)
            }
            .background(Theme.ink)
            .navigationTitle("New review")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
                        store.add(Review(perfumeId: id, rating: rating, title: title, body: text))
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear { rating = store.entry(id).rating }
        }
    }
}

extension Theme {
    static func color(forScentoFamily name: String) -> Color {
        let n = name.lowercased()
        if n.contains("citrus") { return color(forAccord: "Citrus") }
        if n.contains("fruit") { return color(forAccord: "Fruity") }
        if n.contains("petal") || n.contains("rose") { return color(forAccord: "Floral") }
        if n.contains("white") || n.contains("bloom") { return color(forAccord: "White Floral") }
        if n.contains("green") || n.contains("leaf") { return color(forAccord: "Green") }
        if n.contains("wood") || n.contains("root") { return color(forAccord: "Woody") }
        if n.contains("amber") || n.contains("resin") { return color(forAccord: "Amber") }
        if n.contains("spice") { return color(forAccord: "Warm Spicy") }
        if n.contains("sweet") || n.contains("gourmand") { return color(forAccord: "Sweet") }
        if n.contains("sea") || n.contains("aqua") || n.contains("marine") || n.contains("water") { return color(forAccord: "Marine") }
        if n.contains("musk") || n.contains("skin") || n.contains("clean") { return color(forAccord: "Musky") }
        if n.contains("leather") || n.contains("smoke") { return color(forAccord: "Leather") }
        if n.contains("herb") || n.contains("aromatic") || n.contains("fougère") || n.contains("fougere") { return color(forAccord: "Aromatic") }
        if n.contains("powder") || n.contains("iris") { return color(forAccord: "Powdery") }
        return Theme.gold
    }
}

// MARK: - Note finder (up to 4 notes, any tier)

struct NoteFinderSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var picked: [String] = []
    @State private var tier = "any"
    @State private var noteQuery = ""
    @State private var results: [ScentoRef] = []
    @State private var total = 0
    @State private var next: String?
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Pick up to 4 notes and find every perfume that contains them all.")
                        .font(Theme.label(14)).foregroundStyle(Theme.muted)

                    if !picked.isEmpty {
                        FlowLayout(spacing: 6) {
                            ForEach(picked, id: \.self) { n in
                                Button { withAnimation(Theme.bouncy) { picked.removeAll { $0 == n } } } label: {
                                    HStack(spacing: 4) { Text(n); Image(systemName: "xmark").font(.system(size: 9, weight: .bold)) }
                                        .font(Theme.label(13, .semibold))
                                        .padding(.horizontal, 12).padding(.vertical, 7)
                                        .foregroundStyle(Theme.ink)
                                        .background(Theme.accent, in: Capsule())
                                }
                                .transition(.scale.combined(with: .opacity))
                            }
                        }
                    }

                    Picker("Tier", selection: $tier) {
                        Text("Anywhere").tag("any")
                        Text("Top").tag("top")
                        Text("Heart").tag("heart")
                        Text("Base").tag("base")
                    }
                    .pickerStyle(.segmented)

                    TextField("Type a note (e.g. oud, iris, vanilla)", text: $noteQuery)
                        .padding(12)
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12))
                        .onSubmit { addTyped() }

                    FlowLayout(spacing: 6) {
                        ForEach(suggestions, id: \.self) { n in
                            Button { add(n) } label: {
                                Text(n).font(Theme.label(13))
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .foregroundStyle(Theme.cream)
                                    .background(Theme.surfaceHigh, in: Capsule())
                            }
                            .buttonStyle(PressableStyle())
                        }
                    }

                    if loading { LoadingView() }
                    if let error { Text(error).font(Theme.label(13)).foregroundStyle(Theme.muted) }
                    if !results.isEmpty {
                        Text("\(total) perfumes").font(Theme.display(20)).foregroundStyle(Theme.cream).contentTransition(.numericText())
                        LazyVStack(spacing: 10) {
                            ForEach(results) { r in
                                NavigationLink(value: Route.live(r.asRemote)) {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(r.name).font(Theme.display(17)).foregroundStyle(Theme.cream)
                                            Text([r.house, r.family].compactMap { $0 }.joined(separator: " · "))
                                                .font(Theme.label(12)).foregroundStyle(Theme.muted)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right").foregroundStyle(Theme.muted)
                                    }
                                    .padding(12).card(16)
                                }
                                .buttonStyle(PressableStyle(scale: 0.98))
                            }
                            if next != nil {
                                Button("Load more") { Task { await more() } }
                                    .font(Theme.label(14, .semibold)).foregroundStyle(Theme.gold)
                            }
                        }
                    }
                }
                .padding(20)
            }
            .navigationTitle("Note finder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
            .navigationDestination(for: Route.self) { RouteDestination(route: $0) }
            .task(id: picked.joined(separator: ",") + tier) { await run() }
        }
    }

    private var suggestions: [String] {
        let q = noteQuery.lowercased()
        let names = Catalog.shared.notes.map(\.name).filter { !picked.contains($0) }
        return Array((q.isEmpty ? names : names.filter { $0.lowercased().contains(q) }).prefix(q.isEmpty ? 24 : 40))
    }

    private func add(_ n: String) {
        guard picked.count < 4, !picked.contains(n) else { return }
        withAnimation(Theme.bouncy) { picked.append(n) }
        noteQuery = ""
    }

    private func addTyped() {
        let t = noteQuery.trimmingCharacters(in: .whitespaces)
        if !t.isEmpty { add(t.capitalized) }
    }

    private func run() async {
        guard !picked.isEmpty else { results = []; total = 0; return }
        loading = true
        defer { loading = false }
        do {
            let r = try await ScentoAPI.shared.match(materials: picked, tier: tier)
            withAnimation(Theme.spring) {
                results = r.detail.perfumes ?? []
                total = r.detail.total ?? results.count
                next = r.continuation
                error = nil
            }
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func more() async {
        guard let token = next else { return }
        if let r = try? await ScentoAPI.shared.match(materials: picked, tier: tier, continuation: token) {
            withAnimation(Theme.spring) { results += r.detail.perfumes ?? []; next = r.continuation }
        }
    }
}
