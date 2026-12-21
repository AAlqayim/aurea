import SwiftUI

// MARK: - Small shared pieces

struct GenderFilter: View {
    @Binding var selection: String?
    @Namespace private var ns
    private let options: [(String?, String)] = [(nil, "All"), ("Feminine", "Women"), ("Masculine", "Men"), ("Unisex", "Unisex")]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.1) { value, title in
                Button {
                    withAnimation(.snappy(duration: 0.28)) { selection = value }
                } label: {
                    Text(title)
                        .font(Theme.label(13, selection == value ? .medium : .regular))
                        .foregroundStyle(selection == value ? Theme.ink : Theme.cream.opacity(0.8))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background {
                            if selection == value {
                                Capsule().fill(Theme.gold).matchedGeometryEffect(id: "g", in: ns)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .overlay(Capsule().strokeBorder(Theme.cream.opacity(0.14), lineWidth: 0.75))
        .sensoryFeedback(.selection, trigger: selection)
    }
}

struct EntryRow: View {
    let symbol: String
    let title: String
    let caption: String
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .light)).foregroundStyle(Theme.gold)
                .frame(width: 40, height: 40)
                .overlay(Circle().strokeBorder(Theme.gold.opacity(0.35), lineWidth: 0.75))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.label(16, .medium)).foregroundStyle(Theme.cream)
                Text(caption).font(Theme.label(13)).foregroundStyle(Theme.muted)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.muted)
        }
        .padding(14)
        .card()
    }
}

// MARK: - Top charts (Parfumo community rankings)

struct TopChartsView: View {
    @State private var gender = "Men"
    @State private var period = ""
    @State private var entries: [CommunityService.TopEntry] = []
    @State private var loading = false
    @State private var error: String?
    @State private var open: URL?
    @Namespace private var ns

    private var year: Int { Calendar.current.component(.year, from: .now) }
    private var periods: [(String, String)] {
        [("", "All time"), (String(year), String(year)), (String(year - 1), String(year - 1)), ("month", "This month"), ("week", "This week")]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Top charts").font(Theme.display(36)).foregroundStyle(Theme.cream)
                    Text("Ranked by Parfumo's community ratings").font(Theme.label(14)).foregroundStyle(Theme.muted)
                }
                .padding(.horizontal, 20)

                HStack(spacing: 0) {
                    ForEach(["Women", "Men", "Unisex"], id: \.self) { g in
                        Button { withAnimation(.snappy(duration: 0.28)) { gender = g } } label: {
                            VStack(spacing: 8) {
                                Text(g).font(Theme.label(15, gender == g ? .medium : .regular))
                                    .foregroundStyle(gender == g ? Theme.cream : Theme.muted)
                                ZStack {
                                    Rectangle().fill(Theme.line).frame(height: 0.5)
                                    if gender == g {
                                        Rectangle().fill(Theme.gold).frame(height: 2).matchedGeometryEffect(id: "u", in: ns)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(periods, id: \.0) { value, title in
                            Button { withAnimation(.smooth) { period = value } } label: {
                                Text(title).font(Theme.label(13))
                                    .padding(.horizontal, 12).padding(.vertical, 7)
                                    .foregroundStyle(period == value ? Theme.ink : Theme.cream.opacity(0.85))
                                    .background(Capsule().fill(period == value ? Theme.gold : .clear))
                                    .overlay(Capsule().strokeBorder(period == value ? .clear : Theme.cream.opacity(0.16), lineWidth: 0.75))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20)
                }

                if loading && entries.isEmpty {
                    VStack(spacing: 14) { ForEach(0..<6, id: \.self) { _ in SkeletonRows(count: 2) } }
                        .padding(.horizontal, 20)
                } else if let error, entries.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(error).font(Theme.label(14)).foregroundStyle(Theme.muted)
                        Button("Try again") { Task { await load() } }.font(Theme.label(14)).foregroundStyle(Theme.gold)
                    }
                    .padding(.horizontal, 20)
                } else {
                    VStack(spacing: 0) {
                        ForEach(entries) { e in
                            NavigationLink(value: Route.web(e.asWeb)) { TopRow(entry: e) }
                                .buttonStyle(PressableStyle(scale: 0.985))
                        }
                    }
                    .id(gender + period)
                    .transition(.opacity)
                    Button {
                        open = URL(string: "https://www.parfumo.com/Perfumes/Tops/\(gender)" + (period.isEmpty ? "" : "/\(period)"))
                    } label: {
                        Text("Full chart on Parfumo ↗").font(Theme.label(13)).foregroundStyle(Theme.gold)
                    }
                    .padding(.horizontal, 20)
                }
                TabBarSpacer()
            }
            .padding(.top, 8)
        }
        .background(AmbientBackground())
        .navigationBarTitleDisplayMode(.inline)
        .task(id: gender + period) { await load() }
        .inAppBrowser($open)
    }

    private func load() async {
        loading = true
        error = nil
        defer { loading = false }
        do {
            let list = try await withTimeout(30) { [gender, period] in try await CommunityService.shared.top(gender: gender, period: period) }
            withAnimation(.smooth(duration: 0.4)) { entries = list }
        } catch {
            self.error = error.localizedDescription
            entries = []
        }
    }
}

private struct TopRow: View {
    let entry: CommunityService.TopEntry
    var body: some View {
        HStack(spacing: 16) {
            Text("\(entry.rank)")
                .font(Theme.display(entry.rank <= 3 ? 24 : 18))
                .foregroundStyle(entry.rank <= 3 ? Theme.gold : Theme.muted)
                .frame(width: 30, alignment: .trailing)
                .monospacedDigit()
            let pal = PaletteStore.get(entry.name, entry.house)
            FlaconView(seed: Normal.key(entry.name, entry.house).stableSeed,
                       liquid: pal?.liquid ?? [Theme.gold, Theme.copper],
                       title: entry.name, subtitle: entry.house, animated: false, cap: pal?.cap)
                .frame(width: 38, height: 56)
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.name).font(Theme.label(16, .medium)).foregroundStyle(Theme.cream).lineLimit(1)
                Text(entry.house).font(Theme.label(13)).foregroundStyle(Theme.muted).lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(String(format: "%.1f", entry.score)).font(Theme.display(20)).foregroundStyle(Theme.cream).monospacedDigit()
                Text("\(entry.votes.formatted()) votes").font(Theme.label(11)).foregroundStyle(Theme.muted)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 0.5).padding(.leading, 116) }
    }
}

// MARK: - Similar perfumes

struct SimilarPicker: View {
    var onPick: (SearchHit) -> Void
    @State private var query = ""
    @State private var model = SearchModel()
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted)
                        TextField("", text: $query, prompt: Text("A perfume you like").foregroundStyle(Theme.muted))
                            .focused($focused).autocorrectionDisabled().textInputAutocapitalization(.never)
                            .foregroundStyle(Theme.cream)
                            .submitLabel(.search)
                        if model.webLoading || model.scentoLoading { ProgressView().controlSize(.small).tint(Theme.muted) }
                    }
                    .padding(.horizontal, 14).frame(height: 46)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding(.horizontal, 16)

                    if query.trimmingCharacters(in: .whitespaces).count < 2 {
                        Text("Type a perfume name, then pick it from the list.")
                            .font(Theme.label(13)).foregroundStyle(Theme.muted).padding(.horizontal, 20)
                    } else if model.hits.isEmpty {
                        if model.webLoading || model.scentoLoading {
                            VStack(spacing: 14) { ForEach(0..<5, id: \.self) { _ in SkeletonRows(count: 2) } }
                                .padding(.horizontal, 20)
                        } else {
                            Text("Nothing found for \u{201C}\(query)\u{201D}. Try adding the house name.")
                                .font(Theme.label(13)).foregroundStyle(Theme.muted).padding(.horizontal, 20)
                        }
                    } else {
                        VStack(spacing: 0) {
                            ForEach(model.hits) { hit in
                                Button { onPick(hit) } label: { HitRow(hit: hit) }
                                    .buttonStyle(PressableStyle(scale: 0.985))
                            }
                        }
                    }
                }
                .padding(.top, 8)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.ink)
            .navigationTitle("Similar to\u{2026}")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Cancel") { dismiss() } } }
            .task(id: query) { await model.run(query) }
            .onAppear { focused = true }
        }
        .preferredColorScheme(.dark)
    }
}

struct SimilarView: View {
    let name: String
    let house: String
    @State private var items: [ScentoRef] = []
    @State private var alsoLike: [WebPerfume] = []
    @State private var local: [Perfume] = []
    @State private var basis: String?
    @State private var loading = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("SIMILAR TO").font(Theme.eyebrow).tracking(2).foregroundStyle(Theme.muted)
                    Text(name).font(Theme.display(34)).foregroundStyle(Theme.cream)
                    Text(house).font(Theme.label(14)).foregroundStyle(Theme.muted)
                }
                .padding(.horizontal, 20)

                if !local.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("IN AURAE").font(Theme.eyebrow).tracking(1.8).foregroundStyle(Theme.muted).padding(.horizontal, 20)
                        HorizontalShelf(perfumes: local)
                    }
                }

                if !alsoLike.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("FRAGRANTICA WEARERS ALSO LIKE").font(Theme.eyebrow).tracking(1.8).foregroundStyle(Theme.muted)
                            .padding(.horizontal, 20).padding(.bottom, 4)
                        VStack(spacing: 0) {
                            ForEach(alsoLike) { p in
                                NavigationLink(value: Route.web(p)) {
                                    HitRow(hit: SearchHit(id: p.id, name: p.name, house: p.house, web: p))
                                }
                                .buttonStyle(PressableStyle(scale: 0.985))
                            }
                        }
                    }
                }

                if !items.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("SAME STRUCTURE").font(Theme.eyebrow).tracking(1.8).foregroundStyle(Theme.muted)
                            .padding(.horizontal, 20)
                        if let basis {
                            Text(basis).font(Theme.label(12)).foregroundStyle(Theme.gold).padding(.horizontal, 20).padding(.bottom, 4)
                        }
                        VStack(spacing: 0) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                                NavigationLink(value: Route.live(item.asRemote)) { SimilarRow(item: item, index: i + 1) }
                                    .buttonStyle(PressableStyle(scale: 0.985))
                            }
                        }
                        ScentoCredit().padding(.top, 6)
                    }
                }

                if loading {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small).tint(Theme.muted)
                        Text("Looking across Scento and Fragrantica\u{2026}").font(Theme.label(13)).foregroundStyle(Theme.muted)
                    }
                    .padding(.horizontal, 20)
                } else if items.isEmpty && local.isEmpty && alsoLike.isEmpty {
                    Text("Couldn't find close matches for this one yet.").font(Theme.label(14)).foregroundStyle(Theme.muted)
                        .padding(.horizontal, 20)
                }
                TabBarSpacer()
            }
            .padding(.top, 8)
        }
        .background(AmbientBackground())
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        let catalog = Catalog.shared
        if let p = catalog.perfumes.first(where: { Normal.match($0.name, catalog.brandName($0), want: name, house) >= 12 }) {
            local = catalog.similar(to: p)
        }
        async let scento: Void = loadScento()
        async let community: Void = loadCommunity()
        _ = await (scento, community)
    }

    private func loadScento() async {
        guard let n = try? await ScentoAPI.shared.neighbours(name), let list = n.detail.neighbours, !list.isEmpty else { return }
        withAnimation(.smooth) { items = list; basis = "Matched by structure and materials" }
        if let more = n.continuation, let m = try? await ScentoAPI.shared.neighbours(name, continuation: more) {
            withAnimation(.smooth) { items += m.detail.neighbours ?? [] }
        }
    }

    /// Fragrantica's "people who like this also like", plus a notes-based match if Scento had nothing.
    private func loadCommunity() async {
        let model = CommunityModel()
        await model.load(name: name, house: house)
        if case .ready(let f) = model.fragrantica, !f.alsoLike.isEmpty {
            withAnimation(.smooth) { alsoLike = f.alsoLike }
        }
        if items.isEmpty, let n = model.notes {
            let key = Array((n.heart + n.base + n.top).prefix(3))
            if !key.isEmpty, let m = try? await ScentoAPI.shared.match(materials: key) {
                let list = (m.detail.perfumes ?? []).filter { Normal.words($0.name) != Normal.words(name) }
                if !list.isEmpty {
                    withAnimation(.smooth) { items = list; basis = "Matched on its key notes: " + key.joined(separator: ", ") }
                }
            }
        }
    }
}

private struct SimilarRow: View {
    let item: ScentoRef
    let index: Int
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            FlaconView(seed: (item.name + (item.house ?? "")).stableSeed,
                       liquid: [Theme.color(forScentoFamily: item.family ?? ""), Theme.copper],
                       title: item.name, subtitle: item.house ?? "", animated: false)
                .frame(width: 40, height: 58)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.name).font(Theme.label(16, .medium)).foregroundStyle(Theme.cream).lineLimit(1)
                Text([item.house, item.family].compactMap { $0 }.joined(separator: " · "))
                    .font(Theme.label(13)).foregroundStyle(Theme.muted).lineLimit(1)
                if let shared = item.shared, !shared.isEmpty {
                    Text("Shares " + shared.prefix(4).joined(separator: ", ").lowercased())
                        .font(Theme.label(12)).foregroundStyle(Theme.gold.opacity(0.9)).lineLimit(2)
                }
                if let diff = item.difference {
                    Text(diff).font(Theme.label(12)).foregroundStyle(Theme.muted).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 0.5).padding(.leading, 74) }
    }
}

/// "Find similar" link used on every perfume page.
struct FindSimilarButton: View {
    let name: String
    let house: String
    var body: some View {
        NavigationLink(value: Route.similar(name, house)) {
            EntryRow(symbol: "arrow.triangle.branch", title: "Find similar perfumes", caption: "Same character, different bottles")
        }
        .buttonStyle(PressableStyle(scale: 0.98))
        .padding(.horizontal, 20)
    }
}
