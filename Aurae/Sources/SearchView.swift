import SwiftUI

/// One result, merged across Aurae's catalogue, Scento, Fragrantica and Parfumo.
struct SearchHit: Identifiable, Hashable {
    let id: String
    var name: String
    var house: String
    var order = Int.max
    var local: Perfume?
    var scento: ScentoRef?
    var web: WebPerfume?

    var sources: [String] {
        var s: [String] = []
        if local != nil { s.append("Aurae") }
        if scento != nil { s.append("Scento") }
        if web?.fragrantica != nil { s.append("Fragrantica") }
        if web?.parfumo != nil { s.append("Parfumo") }
        return s
    }

    var route: Route {
        if let local { return .perfume(local.id) }
        if let scento { return .live(scento.asRemote) }
        return .web(web ?? WebPerfume(name: name, house: house))
    }

    var gender: String? {
        local?.gender ?? web?.gender
    }

    @MainActor var palette: BottlePalette? { PaletteStore.get(name, house) }

    @MainActor var liquid: [Color] {
        if let p = palette { return p.liquid }
        if let local { return Theme.gradient(for: local) }
        if let f = scento?.family { return [Theme.color(forScentoFamily: f), Theme.copper] }
        return [Theme.gold, Theme.copper]
    }
}

@MainActor
@Observable
final class SearchModel {
    var hits: [SearchHit] = []
    var houses: [String] = []
    var notes: [String] = []
    var webLoading = false
    var scentoLoading = false
    var gender: String? = nil
    var canLoadMore = false
    private var current = ""
    private var page = 0

    var visible: [SearchHit] {
        guard let gender else { return hits }
        // Unknown gender stays visible so nothing is hidden by mistake.
        return hits.filter { $0.gender == nil || $0.gender == gender }
    }

    func loadMore() async {
        guard !current.isEmpty, !webLoading else { return }
        page += 1
        webLoading = true
        let w = await CommunityService.shared.webSearch(current, page: page)
        webLoading = false
        canLoadMore = !w.isEmpty && page < 4
        merge(local: [], scento: [], web: w, query: current, reset: false)
    }

    func run(_ raw: String) async {
        let q = raw.trimmingCharacters(in: .whitespaces)
        current = q
        page = 0
        canLoadMore = false
        guard q.count >= 2 else {
            scentoLoading = false
            webLoading = false
            withAnimation(.smooth) { hits = []; houses = []; notes = [] }
            return
        }
        // Instant: our own catalogue.
        merge(local: localMatches(q), scento: [], web: [], query: q, reset: true)
        try? await Task.sleep(for: .milliseconds(320))
        guard !Task.isCancelled, current == q else { return }

        scentoLoading = true
        webLoading = q.count >= 3
        // Independent sources: each one fills in as soon as it answers.
        async let a: Void = runScento(q)
        async let b: Void = runWeb(q)
        _ = await (a, b)
    }

    private func runScento(_ q: String) async {
        let s = (try? await ScentoAPI.shared.search(q, kind: "any").detail.matches) ?? []
        guard !Task.isCancelled, current == q else { return }
        scentoLoading = false
        merge(local: [], scento: s, web: [], query: q, reset: false)
    }

    private func runWeb(_ q: String) async {
        guard q.count >= 3 else { return }
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled, current == q else { return }
        let w = await CommunityService.shared.webSearch(q) { [weak self] partial in
            guard let self, self.current == q else { return }
            self.merge(local: [], scento: [], web: partial, query: q, reset: false)
        }
        guard !Task.isCancelled, current == q else { return }
        webLoading = false
        canLoadMore = !w.isEmpty
        merge(local: [], scento: [], web: w, query: q, reset: false)
    }

    private func localMatches(_ q: String) -> [Perfume] {
        let c = Catalog.shared
        return c.perfumes.filter {
            $0.name.localizedCaseInsensitiveContains(q) || c.brandName($0).localizedCaseInsensitiveContains(q)
        }
    }

    private func merge(local: [Perfume], scento: [ScentoRef], web: [WebPerfume], query: String, reset: Bool) {
        var byKey: [String: SearchHit] = reset ? [:] : Dictionary(uniqueKeysWithValues: hits.map { ($0.id, $0) })
        var newHouses = reset ? [] : houses
        var newNotes = reset ? [] : notes

        func upsert(_ name: String, _ house: String, _ apply: (inout SearchHit) -> Void) {
            // Merge with an existing hit for the same perfume (same name, overlapping house).
            let key = existingKey(name, house, in: byKey) ?? Normal.key(name, house)
            var hit = byKey[key] ?? SearchHit(id: key, name: name, house: house, order: byKey.count)
            apply(&hit)
            byKey[key] = hit
        }

        for p in local {
            upsert(p.name, Catalog.shared.brandName(p)) { $0.local = p }
        }
        for s in scento {
            switch s.kind ?? "perfume" {
            case "house": if !newHouses.contains(s.name) { newHouses.append(s.name) }
            case "material", "note": if !newNotes.contains(s.name) { newNotes.append(s.name) }
            default: upsert(s.name, s.house ?? "") { $0.scento = s }
            }
        }
        for w in web {
            upsert(w.name, w.house) { h in
                var merged = h.web ?? w
                merged.fragrantica = merged.fragrantica ?? w.fragrantica
                merged.parfumo = merged.parfumo ?? w.parfumo
                merged.gender = merged.gender ?? w.gender
                h.web = merged
            }
        }
        for b in Catalog.shared.brands where b.name.localizedCaseInsensitiveContains(query) && !newHouses.contains(b.name) {
            newHouses.insert(b.name, at: 0)
        }

        let q = Normal.words(query)
        let ranked = byKey.values.sorted { a, b in
            let ra = rank(a, q), rb = rank(b, q)
            return ra == rb ? a.order < b.order : ra > rb
        }
        withAnimation(.smooth(duration: 0.35)) {
            hits = Array(ranked.prefix(120))
            houses = Array(newHouses.prefix(8))
            notes = Array(newNotes.prefix(8))
        }
    }

    private func existingKey(_ name: String, _ house: String, in dict: [String: SearchHit]) -> String? {
        let n = Normal.words(name)
        let hw = Set(Normal.words(house).split(separator: " "))
        return dict.first { _, hit in
            Normal.words(hit.name) == n && (hw.isEmpty || !hw.isDisjoint(with: Set(Normal.words(hit.house).split(separator: " "))))
        }?.key
    }

    private func rank(_ h: SearchHit, _ q: String) -> Int {
        let n = Normal.words(h.name), full = n + " " + Normal.words(h.house)
        var s = h.sources.count * 3
        if n == q { s += 30 } else if n.hasPrefix(q) { s += 20 } else if full.contains(q) { s += 10 } else { s -= 25 }
        if n.split(separator: " ").contains(Substring(q)) { s += 8 }   // whole-word match
        if h.web?.fragrantica != nil { s += 2 }
        if h.local != nil { s += 2 }
        return s
    }
}

struct SearchView: View {
    @State private var query = Demo.query ?? ""
    @State private var model = SearchModel()
    @State private var showNoteFinder = false
    @State private var showSimilarPicker = false
    @Environment(\.navigate) private var navigate
    @State private var pendingRoute: Route?
    @State private var scanning = Demo.screen == "scan"
    @Environment(UserStore.self) private var store
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Search").font(Theme.display(34)).foregroundStyle(Theme.cream)
                    .padding(.horizontal, 20)
                searchBar
                if query.trimmingCharacters(in: .whitespaces).count < 2 {
                    idle
                } else {
                    results
                }
                TabBarSpacer()
            }
            .padding(.top, 8)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(AmbientBackground())
        .modifier(StatusFade())
        .toolbar(.hidden, for: .navigationBar)
        .task(id: query) { await model.run(query) }
        .fullScreenCover(isPresented: $scanning, onDismiss: { if let r = pendingRoute { pendingRoute = nil; navigate(r) } }) {
            ScanView { pendingRoute = $0 }
        }
        .sheet(isPresented: $showNoteFinder) {
            NoteFinderSheet().presentationCornerRadius(28)
        }
        .sheet(isPresented: $showSimilarPicker, onDismiss: {
            if let p = pendingRoute { pendingRoute = nil; navigate(p) }
        }) {
            SimilarPicker { hit in
                if let w = hit.web {
                    CommunityCache.set("links|" + Normal.key(hit.name, hit.house),
                                       CommunityLinksFound(fragrantica: w.fragrantica, parfumo: w.parfumo))
                }
                pendingRoute = .similar(hit.name, hit.house)
                showSimilarPicker = false
            }
            .presentationCornerRadius(28)
        }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted)
            TextField("", text: $query, prompt: Text("Perfume, house or note").foregroundStyle(Theme.muted))
                .focused($focused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .foregroundStyle(Theme.cream)
                .onSubmit { store.remember(search: query) }
            if model.webLoading || model.scentoLoading {
                ProgressView().controlSize(.small).tint(Theme.muted)
            }
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.muted)
                }
            } else {
                Button { focused = false; scanning = true } label: {
                    Image(systemName: "barcode.viewfinder").font(.system(size: 19, weight: .light)).foregroundStyle(Theme.gold).frame(width: 36, height: 44)
                }
                .accessibilityLabel("Scan a barcode or label")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 48)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(focused ? Theme.gold.opacity(0.5) : Theme.line))
        .animation(.smooth(duration: 0.2), value: focused)
        .padding(.horizontal, 20)
    }

    // MARK: Idle state

    private var idle: some View {
        VStack(alignment: .leading, spacing: 30) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Explore").font(Theme.eyebrow).foregroundStyle(Theme.muted)
                Button { scanning = true } label: {
                    EntryRow(symbol: "barcode.viewfinder", title: "Scan a perfume", caption: "A barcode, or the name on the box or bottle")
                }
                .buttonStyle(PressableStyle(scale: 0.98))
                NavigationLink(value: Route.top) {
                    EntryRow(symbol: "chart.bar", title: "Top charts", caption: "Highest-rated worldwide, by gender and year")
                }
                .buttonStyle(PressableStyle(scale: 0.98))
                Button { showSimilarPicker = true } label: {
                    EntryRow(symbol: "arrow.triangle.branch", title: "Similar to\u{2026}", caption: "Pick a perfume, find ones like it")
                }
                .buttonStyle(PressableStyle(scale: 0.98))
                Button { showNoteFinder = true } label: {
                    EntryRow(symbol: "line.3.horizontal.decrease", title: "Find by notes", caption: "Pick up to four ingredients")
                }
                .buttonStyle(PressableStyle(scale: 0.98))
            }
            .padding(.horizontal, 20)

            if !recentlyViewed.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Recently viewed").font(Theme.eyebrow).foregroundStyle(Theme.muted)
                        .padding(.horizontal, 20)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(recentlyViewed, id: \.0) { id, route, name, house in
                                NavigationLink(value: route) {
                                    VStack(alignment: .leading, spacing: 8) {
                                        FlaconView(liquid: PaletteStore.get(name, house)?.liquid ?? [Theme.gold, Theme.copper],
                                                   title: name, subtitle: house, animated: false, cap: PaletteStore.get(name, house)?.cap)
                                            .frame(width: 60, height: 86)
                                            .frame(maxWidth: .infinity)
                                        Text(name).font(Theme.label(13, .medium)).foregroundStyle(Theme.cream).lineLimit(1)
                                        Text(house).font(Theme.label(11)).foregroundStyle(Theme.muted).lineLimit(1)
                                    }
                                    .frame(width: 104)
                                }
                                .buttonStyle(PressableStyle())
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                }
            }

            if !store.searches.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("Recent searches").font(Theme.eyebrow).foregroundStyle(Theme.muted)
                        Spacer()
                        Button("Clear") { withAnimation(.smooth) { store.clearSearches() } }
                            .font(Theme.label(12)).foregroundStyle(Theme.gold)
                    }
                    .padding(.bottom, 4)
                    ForEach(store.searches, id: \.self) { s in
                        Button { query = s } label: {
                            HStack {
                                Image(systemName: "clock").font(.system(size: 13)).foregroundStyle(Theme.muted)
                                Text(s).font(Theme.label(15)).foregroundStyle(Theme.cream)
                                Spacer()
                                Image(systemName: "arrow.up.left").font(.system(size: 11)).foregroundStyle(Theme.muted)
                            }
                            .padding(.vertical, 11)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Rectangle().fill(Theme.line).frame(height: 0.5)
                    }
                }
                .padding(.horizontal, 20)
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("Try").font(Theme.eyebrow).foregroundStyle(Theme.muted)
                FlowLayout(spacing: 8) {
                    ForEach(["Oud", "Vanilla", "Creed", "Rose", "Tom Ford", "Amber", "Iris", "Xerjoff"], id: \.self) { s in
                        Button { query = s } label: { Tag(text: s) }.buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 20)
        }
        .transition(.opacity)
    }

    /// Everything you opened recently, curated or live.
    private var recentlyViewed: [(String, Route, String, String)] {
        store.recent.prefix(10).compactMap { id in
            if let p = Catalog.shared.perfume(id) { return (id, Route.perfume(id), p.name, Catalog.shared.brandName(p)) }
            if let r = store.remoteRef(id) { return (id, Route.live(r), r.name, r.house) }
            return nil
        }
    }

    // MARK: Results

    private var results: some View {
        VStack(alignment: .leading, spacing: 26) {
            if !model.houses.isEmpty || !model.notes.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(model.houses, id: \.self) { h in
                            NavigationLink(value: localBrandRoute(h) ?? Route.liveHouse(h)) {
                                Tag(text: h, symbol: "building.columns")
                            }
                        }
                        ForEach(model.notes, id: \.self) { n in
                            NavigationLink(value: localNoteRoute(n) ?? Route.liveNote(n)) {
                                Tag(text: n, symbol: "leaf")
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .transition(.opacity)
            }

            GenderFilter(selection: $model.gender).padding(.horizontal, 20)

            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Perfumes").font(Theme.eyebrow).foregroundStyle(Theme.muted)
                    Spacer()
                    Text(statusText).font(Theme.label(12)).foregroundStyle(Theme.muted)
                        .contentTransition(.opacity)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 8)

                VStack(spacing: 0) {
                    ForEach(model.visible) { hit in
                        NavigationLink(value: hit.route) { HitRow(hit: hit) }
                            .buttonStyle(PressableStyle(scale: 0.985))
                            .contextMenu {
                                Button("Want it", systemImage: "heart") { shelve(hit, .want) }
                                Button("I have it", systemImage: "checkmark.seal") { shelve(hit, .have) }
                                Button("Find similar", systemImage: "arrow.triangle.branch") { navigate(.similar(hit.name, hit.house)) }
                            } preview: {
                                HitPreview(hit: hit)
                            }
                            .simultaneousGesture(TapGesture().onEnded { store.remember(search: query) })
                    }
                }
                if model.canLoadMore && !model.visible.isEmpty {
                    Button { Task { await model.loadMore() } } label: {
                        HStack(spacing: 8) {
                            if model.webLoading { ProgressView().controlSize(.small).tint(Theme.muted) }
                            Text(model.webLoading ? "Searching further…" : "Show more results")
                        }
                        .font(Theme.label(14)).foregroundStyle(Theme.gold)
                        .frame(maxWidth: .infinity).padding(.vertical, 16)
                    }
                    .disabled(model.webLoading)
                }
                if model.visible.isEmpty && !model.webLoading && !model.scentoLoading {
                    Text("No perfumes found. Try the house name or a shorter search.")
                        .font(Theme.label(14)).foregroundStyle(Theme.muted)
                        .padding(20)
                }
            }
        }
        .transition(.opacity)
    }

    private var statusText: String {
        if model.scentoLoading || model.webLoading { return "Searching Scento, Fragrantica and Parfumo…" }
        return "\(model.visible.count) found"
    }

    private func shelve(_ hit: SearchHit, _ shelf: Shelf) {
        let id = store.id(for: hit)
        if !store.isOn(shelf, id) { store.toggle(shelf, id) }
    }

    private func localBrandRoute(_ name: String) -> Route? {
        Catalog.shared.brands.first { $0.name == name }.map { Route.brand($0.id) }
    }
    private func localNoteRoute(_ name: String) -> Route? {
        Catalog.shared.notes.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }.map { Route.note($0.id) }
    }
}

struct HitRow: View {
    let hit: SearchHit
    var body: some View {
        HStack(spacing: 14) {
            FlaconView(liquid: hit.liquid, title: hit.name, subtitle: hit.house, animated: false, cap: hit.palette?.cap)
                .frame(width: 40, height: 58)
            VStack(alignment: .leading, spacing: 3) {
                Text(hit.name).font(Theme.label(16, .medium)).foregroundStyle(Theme.cream).lineLimit(1)
                Text(hit.house).font(Theme.label(13)).foregroundStyle(Theme.muted).lineLimit(1)
                Text(hit.sources.joined(separator: " · "))
                    .font(Theme.label(11)).foregroundStyle(Theme.gold.opacity(0.85))
                    .contentTransition(.opacity)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.muted)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 0.5).padding(.leading, 74) }
    }
}

/// Long-press preview of a search result.
struct HitPreview: View {
    let hit: SearchHit
    var body: some View {
        VStack(spacing: 14) {
            FlaconView(liquid: hit.liquid, title: hit.name, subtitle: hit.house, animated: false, cap: hit.palette?.cap)
                .frame(height: 200)
            Text(hit.house).font(Theme.eyebrow).foregroundStyle(Theme.gold)
            Text(hit.name).font(Theme.display(26)).foregroundStyle(Theme.cream).multilineTextAlignment(.center)
            Text(hit.sources.joined(separator: " \u{00B7} ")).font(Theme.label(12)).foregroundStyle(Theme.muted)
        }
        .padding(28)
        .frame(width: 300)
        .background(Theme.ink)
    }
}

/// Quiet outlined tag used across the app.
struct Tag: View {
    let text: String
    var symbol: String? = nil
    var body: some View {
        HStack(spacing: 6) {
            if let symbol { Image(systemName: symbol).font(.system(size: 11)) }
            Text(text)
        }
        .font(Theme.label(13))
        .foregroundStyle(Theme.cream.opacity(0.9))
        .padding(.horizontal, 12).padding(.vertical, 7)
        .overlay(Capsule().strokeBorder(Theme.cream.opacity(0.18)))
    }
}
