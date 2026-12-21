import SwiftUI

struct SearchFilters: Equatable {
    var genders: Set<String> = []
    var accords: Set<String> = []
    var includeNotes: Set<String> = []
    var excludeNotes: Set<String> = []
    var concentrations: Set<String> = []
    var minYear: Double = 1900
    var maxYear: Double = 2026
    var sort: Sort = .relevance

    enum Sort: String, CaseIterable, Identifiable {
        case relevance = "Relevance", newest = "Newest", oldest = "Oldest", name = "A–Z"
        var id: String { rawValue }
    }

    var activeCount: Int {
        genders.count + accords.count + includeNotes.count + excludeNotes.count + concentrations.count
            + ((minYear > 1900 || maxYear < 2026) ? 1 : 0)
    }
}

struct SearchView: View {
    @State private var query = ""
    @State private var filters = SearchFilters()
    @State private var showFilters = false
    @State private var showNoteFinder = false
    @State private var live: [ScentoRef] = []
    @State private var liveTotal = 0
    @State private var liveNext: String?
    @State private var liveLoading = false
    @State private var liveError: String?
    @State private var kind = "any"
    @State private var frag: [FragranticaRef] = []
    @State private var fragLoading = false
    @State private var fragError: String?
    @Environment(UserStore.self) private var store
    @FocusState private var focused: Bool
    private let catalog = Catalog.shared

    private var results: [Perfume] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        var list = catalog.perfumes.filter { p in
            if !filters.genders.isEmpty && !filters.genders.contains(p.gender) { return false }
            if !filters.concentrations.isEmpty && !filters.concentrations.contains(p.concentration) { return false }
            if !filters.accords.isEmpty && !filters.accords.isSubset(of: Set(p.accords.map(\.name))) { return false }
            let notes = Set(p.allNotes)
            if !filters.includeNotes.isSubset(of: notes) { return false }
            if !filters.excludeNotes.isDisjoint(with: notes) { return false }
            if Double(p.year) < filters.minYear || Double(p.year) > filters.maxYear { return false }
            if q.isEmpty { return true }
            let brand = catalog.brandName(p).lowercased()
            let noteNames = p.allNotes.compactMap { catalog.note($0)?.name.lowercased() }
            return p.name.lowercased().contains(q) || brand.contains(q)
                || noteNames.contains { $0.contains(q) } || p.accords.contains { $0.name.lowercased().contains(q) }
        }
        switch filters.sort {
        case .relevance:
            if !q.isEmpty {
                list.sort { score($0, q) > score($1, q) }
            }
        case .newest: list.sort { $0.year > $1.year }
        case .oldest: list.sort { $0.year < $1.year }
        case .name: list.sort { $0.name < $1.name }
        }
        return list
    }

    private func score(_ p: Perfume, _ q: String) -> Int {
        var s = 0
        if p.name.lowercased().hasPrefix(q) { s += 10 }
        if p.name.lowercased().contains(q) { s += 5 }
        if catalog.brandName(p).lowercased().contains(q) { s += 3 }
        return s
    }

    private var matchingNotes: [Note] {
        let q = query.lowercased()
        guard q.count >= 2 else { return [] }
        return catalog.notes.filter { $0.name.lowercased().contains(q) }.prefix(8).map { $0 }
    }

    private var matchingBrands: [Brand] {
        let q = query.lowercased()
        guard q.count >= 2 else { return [] }
        return catalog.brands.filter { $0.name.lowercased().contains(q) }
    }

    var body: some View {
        let results = self.results
        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Search").font(Theme.display(34)).foregroundStyle(Theme.cream).padding(.horizontal, 20)
                searchBar
                if filters.activeCount > 0 { activeFilterChips }

                if !matchingBrands.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("HOUSES").font(Theme.label(11, .semibold)).tracking(1.5).foregroundStyle(Theme.muted)
                        FlowLayout {
                            ForEach(matchingBrands) { b in
                                NavigationLink(value: Route.brand(b.id)) { Pill(text: b.name, symbol: "building.columns.fill") }
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
                if !matchingNotes.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("NOTES").font(Theme.label(11, .semibold)).tracking(1.5).foregroundStyle(Theme.muted)
                        FlowLayout { ForEach(matchingNotes) { NoteChip(note: $0) } }
                    }
                    .padding(.horizontal, 20)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }

                kindPicker
                if query.trimmingCharacters(in: .whitespaces).isEmpty && !store.searches.isEmpty { recentSearches }
                fragranticaSection
                liveSection

                HStack {
                    Text(query.isEmpty ? "Curated · \(results.count) fragrances" : "In Aurae's curated catalogue · \(results.count)")
                        .font(Theme.label(13, .semibold)).foregroundStyle(Theme.muted)
                        .contentTransition(.numericText())
                    Spacer()
                    Menu {
                        Picker("Sort", selection: $filters.sort) {
                            ForEach(SearchFilters.Sort.allCases) { Text($0.rawValue).tag($0) }
                        }
                    } label: {
                        Label(filters.sort.rawValue, systemImage: "arrow.up.arrow.down")
                            .font(Theme.label(13, .semibold))
                    }
                }
                .padding(.horizontal, 20)

                LazyVStack(spacing: 10) {
                    ForEach(results) { p in
                        PerfumeRow(perfume: p)
                            .transition(.opacity)
                    }
                }
                .padding(.horizontal, 20)
                if results.isEmpty {
                    EmptyState(symbol: "sparkle.magnifyingglass", title: "No matches", message: "Try fewer filters or a different note.")
                }
                TabBarSpacer()
            }
            .padding(.top, 8)
            .animation(Theme.spring, value: results.count)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(AmbientBackground())
        .toolbar(.hidden, for: .navigationBar)
        .task(id: query + "|" + kind) { await runLiveSearch() }
        .task(id: query) { await runFragranticaSearch() }
        .sheet(isPresented: $showNoteFinder) {
            NoteFinderSheet()
                .presentationDetents([.large])
                .presentationCornerRadius(32)
        }
        .sheet(isPresented: $showFilters) {
            FilterSheet(filters: $filters)
                .presentationDetents([.medium, .large])
                .presentationCornerRadius(32)
                .presentationBackground(.ultraThinMaterial)
        }
    }

    private var recentSearches: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("RECENT").font(Theme.label(11, .semibold)).tracking(1.5).foregroundStyle(Theme.muted)
                Spacer()
                Button("Clear") { withAnimation { store.clearSearches() } }
                    .font(Theme.label(12, .semibold)).foregroundStyle(Theme.gold)
            }
            FlowLayout(spacing: 6) {
                ForEach(store.searches, id: \.self) { s in
                    Button { query = s } label: {
                        Label(s, systemImage: "clock.arrow.circlepath")
                            .font(Theme.label(13))
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .foregroundStyle(Theme.cream)
                            .background(Theme.surface, in: Capsule())
                    }
                    .buttonStyle(PressableStyle())
                }
            }
        }
        .padding(.horizontal, 20)
        .transition(.opacity)
    }

    @ViewBuilder
    private var fragranticaSection: some View {
        if query.trimmingCharacters(in: .whitespaces).count >= 3 && (kind == "any" || kind == "perfume") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Fragrantica", systemImage: "text.bubble.fill")
                        .font(Theme.label(13, .semibold)).foregroundStyle(Theme.muted)
                    Spacer()
                    if fragLoading { ProgressView().tint(Theme.gold) }
                    else if !frag.isEmpty { Text("\(frag.count) matches").font(Theme.label(12, .semibold)).foregroundStyle(Theme.gold) }
                }
                if let fragError, frag.isEmpty, !fragLoading {
                    Text(fragError).font(Theme.label(13)).foregroundStyle(Theme.muted)
                }
                LazyVStack(spacing: 10) {
                    ForEach(frag.prefix(8)) { r in
                        NavigationLink(value: Route.fragrantica(r)) {
                            HStack(spacing: 14) {
                                FlaconView(seed: r.url.stableSeed, liquid: [Theme.gold, Theme.copper], title: r.name, subtitle: r.house, animated: false)
                                    .frame(width: 44, height: 62)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(r.name).font(Theme.display(17)).foregroundStyle(Theme.cream).lineLimit(1)
                                    Text(r.house).font(Theme.label(13)).foregroundStyle(Theme.muted).lineLimit(1)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.muted)
                            }
                            .padding(10)
                            .card(18)
                        }
                        .buttonStyle(PressableStyle(scale: 0.98))
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private func runFragranticaSearch() async {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard q.count >= 3 else { frag = []; fragError = nil; return }
        try? await Task.sleep(for: .milliseconds(700))
        guard !Task.isCancelled else { return }
        fragLoading = true
        defer { fragLoading = false }
        do {
            let r = try await FragranticaEngine.shared.search(q)
            guard !Task.isCancelled else { return }
            withAnimation(Theme.spring) { frag = r; fragError = r.isEmpty ? "No matches on Fragrantica." : nil }
            store.remember(search: q)
        } catch {
            guard !Task.isCancelled else { return }
            fragError = error.localizedDescription
        }
    }

    private var kindPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 8) {
            ForEach([("any", "All"), ("perfume", "Perfumes"), ("house", "Houses"), ("material", "Notes")], id: \.0) { pair in
                let k = pair.0
                Button { withAnimation(Theme.bouncy) { kind = k } } label: {
                    Text(pair.1)
                        .font(Theme.label(13, .semibold))
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .foregroundStyle(kind == k ? Theme.ink : Theme.cream)
                        .background(kind == k ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.surface), in: Capsule())
                }
                .buttonStyle(PressableStyle())
            }
            Button { showNoteFinder = true } label: {
                Label("Note finder", systemImage: "wand.and.stars")
                    .font(Theme.label(13, .semibold)).foregroundStyle(Theme.gold)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(Theme.gold.opacity(0.14), in: Capsule())
            }
        }
        .padding(.horizontal, 20)
        }
    }

    @ViewBuilder
    private var liveSection: some View {
        if !query.trimmingCharacters(in: .whitespaces).isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Live database", systemImage: "globe")
                        .font(Theme.label(13, .semibold)).foregroundStyle(Theme.muted)
                    Spacer()
                    if liveLoading { ProgressView().tint(Theme.gold) }
                    else if liveTotal > 0 { Text("\(liveTotal) results").font(Theme.label(12, .semibold)).foregroundStyle(Theme.gold).contentTransition(.numericText()) }
                }
                if let liveError {
                    Text(liveError).font(Theme.label(13)).foregroundStyle(Theme.muted)
                }
                LazyVStack(spacing: 10) {
                    ForEach(live) { item in
                        liveItem(item)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                    if liveNext != nil && !liveLoading {
                        Button("Load more") { Task { await loadMoreLive() } }
                            .font(Theme.label(14, .semibold)).foregroundStyle(Theme.gold).padding(.vertical, 8)
                    }
                }
            }
            .padding(.horizontal, 20)
        }
    }

    @ViewBuilder
    private func liveItem(_ item: ScentoRef) -> some View {
        switch item.kind ?? "perfume" {
        case "house":
            NavigationLink(value: Route.liveHouse(item.name)) {
                HStack(spacing: 12) {
                    Image(systemName: "building.columns.fill").foregroundStyle(Theme.ink)
                        .frame(width: 44, height: 44).background(Theme.accent, in: RoundedRectangle(cornerRadius: 12))
                    Text(item.name).font(Theme.display(17)).foregroundStyle(Theme.cream)
                    Spacer()
                    Text("House").font(Theme.label(11, .semibold)).foregroundStyle(Theme.muted)
                }
                .padding(10).card(18)
            }
            .buttonStyle(PressableStyle(scale: 0.98))
        case "material", "note":
            NavigationLink(value: Route.liveNote(item.name)) {
                HStack(spacing: 12) {
                    Image(systemName: "leaf.fill").foregroundStyle(Theme.ink)
                        .frame(width: 44, height: 44).background(Theme.color(forScentoFamily: item.family ?? "green").gradient, in: RoundedRectangle(cornerRadius: 12))
                    Text(item.name).font(Theme.display(17)).foregroundStyle(Theme.cream)
                    Spacer()
                    Text("Note").font(Theme.label(11, .semibold)).foregroundStyle(Theme.muted)
                }
                .padding(10).card(18)
            }
            .buttonStyle(PressableStyle(scale: 0.98))
        default:
            LiveRow(item: item)
        }
    }

    private func runLiveSearch() async {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard q.count >= 2 else {
            live = []; liveTotal = 0; liveNext = nil; liveError = nil
            return
        }
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        liveLoading = true
        defer { liveLoading = false }
        do {
            let r = try await ScentoAPI.shared.search(q, kind: kind)
            guard !Task.isCancelled else { return }
            withAnimation(Theme.spring) {
                live = r.detail.matches ?? []
                liveTotal = r.detail.total ?? live.count
                liveNext = r.continuation
                liveError = nil
            }
        } catch {
            liveError = error.localizedDescription + " Showing the curated catalogue."
            live = []
        }
    }

    private func loadMoreLive() async {
        guard let token = liveNext else { return }
        liveLoading = true
        defer { liveLoading = false }
        if let r = try? await ScentoAPI.shared.search(query, kind: kind, continuation: token) {
            withAnimation(Theme.spring) {
                live += r.detail.matches ?? []
                liveNext = r.continuation
            }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted)
                TextField("Perfume, house, note or accord", text: $query)
                    .focused($focused)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .foregroundStyle(Theme.cream)
                if !query.isEmpty {
                    Button { withAnimation { query = "" } } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.muted)
                    }
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 50)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(focused ? Theme.gold.opacity(0.6) : Theme.line))
            .animation(Theme.spring, value: focused)

            Button { showFilters = true } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 50, height: 50)
                        .background(Theme.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    if filters.activeCount > 0 {
                        Text("\(filters.activeCount)")
                            .font(Theme.label(10, .bold)).foregroundStyle(Theme.cream)
                            .frame(width: 18, height: 18)
                            .background(Theme.ink, in: Circle())
                            .offset(x: 5, y: -5)
                            .transition(.scale)
                    }
                }
            }
            .buttonStyle(PressableStyle())
        }
        .padding(.horizontal, 20)
    }

    private var activeFilterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(filters.genders), id: \.self) { g in chip(g) { filters.genders.remove(g) } }
                ForEach(Array(filters.accords), id: \.self) { a in chip(a) { filters.accords.remove(a) } }
                ForEach(Array(filters.includeNotes), id: \.self) { n in chip("+ " + (catalog.note(n)?.name ?? n)) { filters.includeNotes.remove(n) } }
                ForEach(Array(filters.excludeNotes), id: \.self) { n in chip("− " + (catalog.note(n)?.name ?? n)) { filters.excludeNotes.remove(n) } }
                ForEach(Array(filters.concentrations), id: \.self) { c in chip(c) { filters.concentrations.remove(c) } }
                Button("Clear all") { withAnimation(Theme.spring) { filters = SearchFilters() } }
                    .font(Theme.label(12, .semibold)).foregroundStyle(Theme.gold)
            }
            .padding(.horizontal, 20)
        }
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    private func chip(_ text: String, remove: @escaping () -> Void) -> some View {
        Button { withAnimation(Theme.spring) { remove() } } label: {
            HStack(spacing: 4) {
                Text(text)
                Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
            }
            .font(Theme.label(12, .semibold))
            .padding(.horizontal, 10).padding(.vertical, 6)
            .foregroundStyle(Theme.gold)
            .background(Theme.gold.opacity(0.15), in: Capsule())
        }
    }
}

struct FilterSheet: View {
    @Binding var filters: SearchFilters
    @Environment(\.dismiss) private var dismiss
    @State private var noteQuery = ""
    private let catalog = Catalog.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    group("Gender") {
                        toggles(["Feminine", "Masculine", "Unisex"], selection: $filters.genders)
                    }
                    group("Concentration") {
                        toggles(["Cologne", "Eau de Toilette", "Eau de Parfum", "Parfum"], selection: $filters.concentrations)
                    }
                    group("Accords") {
                        toggles(Array(catalog.allAccords.prefix(24)), selection: $filters.accords)
                    }
                    group("Year: \(Int(filters.minYear)) – \(Int(filters.maxYear))") {
                        VStack {
                            Slider(value: $filters.minYear, in: 1900...2026, step: 1)
                            Slider(value: $filters.maxYear, in: 1900...2026, step: 1)
                        }
                    }
                    group("Notes", subtitle: "Tap once to include, twice to exclude") {
                        VStack(alignment: .leading, spacing: 10) {
                            TextField("Find a note", text: $noteQuery)
                                .padding(12)
                                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12))
                            FlowLayout {
                                ForEach(filteredNotes) { note in
                                    noteToggle(note)
                                }
                            }
                        }
                    }
                }
                .padding(20)
            }
            .navigationTitle("Perfume finder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Reset") { withAnimation(Theme.spring) { filters = SearchFilters() } }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.fontWeight(.semibold)
                }
            }
        }
    }

    private var filteredNotes: [Note] {
        let q = noteQuery.lowercased()
        return catalog.notes.filter { q.isEmpty || $0.name.lowercased().contains(q) }
    }

    private func noteToggle(_ note: Note) -> some View {
        let included = filters.includeNotes.contains(note.id)
        let excluded = filters.excludeNotes.contains(note.id)
        return Button {
            withAnimation(Theme.bouncy) {
                if included { filters.includeNotes.remove(note.id); filters.excludeNotes.insert(note.id) }
                else if excluded { filters.excludeNotes.remove(note.id) }
                else { filters.includeNotes.insert(note.id) }
            }
        } label: {
            HStack(spacing: 4) {
                if included { Image(systemName: "plus") }
                if excluded { Image(systemName: "minus") }
                Text(note.name)
            }
            .font(Theme.label(13, .medium))
            .padding(.horizontal, 10).padding(.vertical, 7)
            .foregroundStyle(included || excluded ? Theme.ink : Theme.cream)
            .background(included ? AnyShapeStyle(Theme.accent) : excluded ? AnyShapeStyle(Color.red.opacity(0.75)) : AnyShapeStyle(Theme.surfaceHigh), in: Capsule())
        }
        .buttonStyle(PressableStyle())
    }

    private func toggles(_ items: [String], selection: Binding<Set<String>>) -> some View {
        FlowLayout {
            ForEach(items, id: \.self) { item in
                let on = selection.wrappedValue.contains(item)
                Button {
                    withAnimation(Theme.bouncy) {
                        if on { selection.wrappedValue.remove(item) } else { selection.wrappedValue.insert(item) }
                    }
                } label: {
                    Text(item)
                        .font(Theme.label(13, .medium))
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .foregroundStyle(on ? Theme.ink : Theme.cream)
                        .background(on ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.surfaceHigh), in: Capsule())
                }
                .buttonStyle(PressableStyle())
            }
        }
    }

    private func group<C: View>(_ title: String, subtitle: String? = nil, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(Theme.display(18)).foregroundStyle(Theme.cream)
            if let subtitle { Text(subtitle).font(Theme.label(12)).foregroundStyle(Theme.muted) }
            content()
        }
    }
}
