import SwiftUI
import UniformTypeIdentifiers

struct CollectionView: View {
    enum Page: String, CaseIterable { case shelf = "Perfumes", insights = "Insights" }
    enum Sort: String, CaseIterable, Identifiable {
        case name = "Name", house = "House", rating = "Your stars", worn = "Most worn"
        var id: String { rawValue }
    }
    @Environment(UserStore.self) private var store
    @State private var page: Page = Demo.insights ? .insights : .shelf
    @State private var shelf: Shelf = .have
    @State private var filter = ""
    @AppStorage("aurae.shelf.sort") private var sort: Sort = .name
    @Namespace private var ns
    @State private var scanning = false
    @State private var pendingRoute: Route?
    @Environment(\.navigate) private var navigate

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .lastTextBaseline, spacing: 20) {
                    ForEach(Page.allCases, id: \.self) { p in
                        Button { withAnimation(.smooth(duration: 0.3)) { page = p } } label: {
                            Text(p.rawValue).font(Theme.display(30))
                                .foregroundStyle(page == p ? Theme.cream : Theme.cream.opacity(0.3))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(page == p ? .isSelected : [])
                    }
                    Spacer()
                    Button { scanning = true } label: {
                        Image(systemName: "barcode.viewfinder").font(.system(size: 19, weight: .light)).foregroundStyle(Theme.cream)
                            .frame(width: 42, height: 42).overlay(Circle().strokeBorder(Theme.cream.opacity(0.16)))
                    }
                    .buttonStyle(PressableStyle()).accessibilityLabel("Scan a perfume to add it")
                }
                .padding(.horizontal, 20)
                switch page {
                case .shelf: shelfPage.transition(.opacity)
                case .insights: InsightsPage().transition(.opacity)
                }
                TabBarSpacer()
            }
            .padding(.top, 8)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(AmbientBackground())
        .modifier(StatusFade())
        .toolbar(.hidden, for: .navigationBar)
        .sensoryFeedback(.selection, trigger: shelf)
        .fullScreenCover(isPresented: $scanning, onDismiss: { if let r = pendingRoute { pendingRoute = nil; navigate(r) } }) {
            ScanView { pendingRoute = $0 }
        }
    }

    private var shown: [ShelfItem] {
        let f = filter.trimmingCharacters(in: .whitespaces)
        let list = store.items(on: shelf).filter { f.isEmpty || ($0.name + " " + $0.house).localizedCaseInsensitiveContains(f) }
        switch sort {
        case .name: return list
        case .house: return list.sorted { ($0.house, $0.name) < ($1.house, $1.name) }
        case .rating: return list.sorted { store.entry($0.id).rating > store.entry($1.id).rating }
        case .worn: return list.sorted { store.wearCount($0.id) > store.wearCount($1.id) }
        }
    }

    private var shelfPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 0) {
                ForEach(Shelf.allCases) { s in
                    Button { withAnimation(.snappy(duration: 0.28)) { shelf = s } } label: {
                        VStack(spacing: 8) {
                            Text("\(s.short) \(store.items(on: s).count)").font(Theme.label(14, shelf == s ? .medium : .regular))
                                .foregroundStyle(shelf == s ? Theme.cream : Theme.muted)
                            ZStack {
                                Rectangle().fill(Theme.line).frame(height: 0.5)
                                if shelf == s { Rectangle().fill(Theme.gold).frame(height: 2).matchedGeometryEffect(id: "u", in: ns) }
                            }
                            .frame(height: 2)
                        }
                        .frame(maxWidth: .infinity).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)

            let list = shown
            if store.items(on: shelf).count > 1 {
                HStack(spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").font(.system(size: 13)).foregroundStyle(Theme.muted)
                        TextField("", text: $filter, prompt: Text("Find on this shelf").foregroundStyle(Theme.muted))
                            .autocorrectionDisabled().foregroundStyle(Theme.cream)
                    }
                    .padding(.horizontal, 12).frame(height: 40)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    Menu {
                        Picker("Sort by", selection: $sort) { ForEach(Sort.allCases) { Text($0.rawValue).tag($0) } }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down").font(.system(size: 14)).foregroundStyle(Theme.cream)
                            .frame(width: 40, height: 40)
                            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .accessibilityLabel("Sort by \(sort.rawValue)")
                }
                .padding(.horizontal, 20)
            }

            if list.isEmpty {
                EmptyState(symbol: shelf.symbol, title: filter.isEmpty ? "Nothing here yet" : "No match",
                           message: filter.isEmpty ? "Open any perfume and tap \"\(shelf.short)\" to add it to this shelf." : "Nothing on this shelf matches \"\(filter)\".")
            } else {
                VStack(spacing: 0) { ForEach(list) { ShelfRow(item: $0) } }
            }
        }
    }
}

private struct ShelfRow: View {
    let item: ShelfItem
    @Environment(UserStore.self) private var store
    var body: some View {
        let rating = store.entry(item.id).rating, worn = store.wearCount(item.id)
        NavigationLink(value: item.route) {
            HStack(spacing: 16) {
                ItemBottle(item: item).frame(width: 50, height: 76)
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.name).font(Theme.label(17, .medium)).foregroundStyle(Theme.cream).lineLimit(1)
                    Text(item.house).font(Theme.label(13)).foregroundStyle(Theme.muted).lineLimit(1)
                    HStack(spacing: 10) {
                        if rating > 0 {
                            StarsLine(value: rating, size: 10)
                        }
                        if store.isCopy(item.id) { Text("Copy").font(Theme.label(12)).foregroundStyle(Theme.muted) }
                        if worn > 0 { Text("Worn \(worn)\u{00D7}").font(Theme.label(12)).foregroundStyle(Theme.muted) }
                    }
                }
                Spacer(minLength: 0)
                if store.woreToday(item.id) { Image(systemName: "drop.fill").font(.system(size: 13)).foregroundStyle(Theme.gold).accessibilityLabel("Wearing today") }
            }
            .padding(.horizontal, 20).padding(.vertical, 10)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 0.5).padding(.leading, 86) }
        }
        .buttonStyle(PressableStyle(scale: 0.985))
        .contextMenu {
            Button(store.woreToday(item.id) ? "Not wearing it" : "Wearing it today", systemImage: "drop") { withAnimation { store.toggleWoreToday(item.id) } }
            Button("Compare", systemImage: "square.split.2x1") { store.toggleCompare(item.id) }
        }
    }
}

// MARK: - Insights: what your shelf and stars say

private struct InsightsPage: View {
    @Environment(UserStore.self) private var store
    var body: some View {
        let taste = Taste.learn(from: store)
        let forgotten = store.owned.filter { i in (store.wearLog[i.id]?.max()).map { Date().timeIntervalSince($0) > 30 * 86400 } ?? (store.wearLog.count > 2) }
        VStack(alignment: .leading, spacing: 34) {
            YearBanner()
            if taste.isReady {
                VStack(alignment: .leading, spacing: 16) {
                    SectionTitle("Your taste", caption: "From \(taste.evidence) perfumes, weighted by your stars")
                    VStack(spacing: 10) {
                        ForEach(Array(taste.topAccords.enumerated()), id: \.element.0) { i, a in
                            AccordLine(name: a.0, fraction: a.1, delay: Double(i) * 0.05)
                        }
                    }
                    if !taste.favouriteNotes.isEmpty {
                        Text("Notes you keep coming back to").font(Theme.label(13)).foregroundStyle(Theme.muted).padding(.top, 4)
                        FlowLayout(spacing: 8) {
                            ForEach(taste.favouriteNotes, id: \.self) { n in
                                NavigationLink(value: Route.liveNote(n.capitalized)) { Tag(text: n) }.buttonStyle(.plain)
                            }
                        }
                    }
                    if !taste.avoided.isEmpty {
                        Text("You tend to rate \(taste.avoided.formatted(.list(type: .and))) lower.").font(Theme.label(13)).foregroundStyle(Theme.muted)
                    }
                }
                .padding(.horizontal, 20)
            } else {
                EmptyState(symbol: "circle.dotted", title: "Still learning",
                           message: "Rate or shelve \(Taste.needed - taste.evidence) more and your taste profile appears here.")
            }
            if FactsStore.shared.catchingUp {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small).tint(Theme.muted)
                    Text("Reading your saved perfumes\u{2026}").font(Theme.label(13)).foregroundStyle(Theme.muted)
                }
                .padding(.horizontal, 20)
            }
            NavigationLink(value: Route.layering) {
                EntryRow(symbol: "square.2.layers.3d", title: "Layering", caption: "Which of your perfumes work together")
            }
            .buttonStyle(PressableStyle(scale: 0.98)).padding(.horizontal, 20)
            WearDiary().padding(.horizontal, 20)
            if !forgotten.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    SectionHeader(title: "Give these a turn", subtitle: "Not worn in the last month")
                    ItemShelf(items: Array(forgotten.prefix(8)))
                }
            }
        }
        .task { await FactsStore.shared.catchUp(store) }
    }
}

// MARK: - More

struct MoreView: View {
    @Environment(UserStore.self) private var store
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Explore").font(Theme.display(34)).foregroundStyle(Theme.cream).padding(.horizontal, 4)
                row(.brands, "Houses", "\(Catalog.shared.brands.count) perfume houses", "building.columns.fill")
                row(.perfumers, "Perfumers", "The noses behind the scents", "person.2.fill")
                row(.journal, "Journal", "Guides and fragrance basics", "book.pages.fill")
                row(.compare, "Compare", store.compare.isEmpty ? "Pick up to 3 from any perfume page" : "\(store.compare.count) selected", "square.split.2x1.fill")
                row(.layering, "Layering", "Which of your perfumes work together", "square.2.layers.3d")
                AppearanceCard()
                BackupCard()

                VStack(alignment: .leading, spacing: 8) {
                    Text("About Aurae").font(Theme.display(18)).foregroundStyle(Theme.cream)
                    Text("An independent perfume companion. Searches Scento, Fragrantica and Parfumo; weather by Open-Meteo; barcodes by Open Beauty Facts (open data, ODbL) and UPCitemdb. Your shelf, stars, diary and taste stay on this phone.")
                        .font(Theme.label(13)).foregroundStyle(Theme.muted)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
                TabBarSpacer()
            }
            .padding(20)
        }
        .background(AmbientBackground())
        .modifier(StatusFade())
        .toolbar(.hidden, for: .navigationBar)
    }

    private func row(_ route: Route, _ title: String, _ subtitle: String, _ symbol: String) -> some View {
        NavigationLink(value: route) {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.system(size: 20))
                    .foregroundStyle(Theme.cream)
                    .frame(width: 48, height: 48)
                    .background(Theme.surfaceHigh, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Theme.display(18)).foregroundStyle(Theme.cream)
                    Text(subtitle).font(Theme.label(13)).foregroundStyle(Theme.muted)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Theme.muted)
            }
            .padding(14)
            .card()
        }
        .buttonStyle(PressableStyle(scale: 0.98))
        .appearIn()
    }
}

/// Save everything to a file, or bring it back after reinstalling.
struct BackupCard: View {
    @Environment(UserStore.self) private var store
    @State private var importing = false
    @State private var pending: Data?
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Backup").font(Theme.display(18)).foregroundStyle(Theme.cream)
            Text("Your shelf lives only in this app. Save a copy before deleting or re-signing it.").font(Theme.label(13)).foregroundStyle(Theme.muted)
            HStack(spacing: 10) {
                if let d = store.backup() {
                    ShareLink(item: BackupFile(data: d), preview: SharePreview("Aurae backup")) { button("Save a copy") }
                }
                Button { importing = true } label: { button("Restore") }
            }
            .buttonStyle(PressableStyle())
            if let message { Text(message).font(Theme.label(13)).foregroundStyle(Theme.gold) }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).card()
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { r in
            guard case .success(let u) = r else { return }
            let ok = u.startAccessingSecurityScopedResource()
            defer { if ok { u.stopAccessingSecurityScopedResource() } }
            pending = try? Data(contentsOf: u)
            if pending == nil { message = "Couldn't open that file." }
        }
        .confirmationDialog("Replace what's on this phone with the backup?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }), titleVisibility: .visible) {
            Button("Replace", role: .destructive) {
                if let d = pending { message = store.restore(d).map { "Restored \($0) perfumes." } ?? "That file isn't an Aurae backup." }
                pending = nil
            }
        }
    }
    private func button(_ t: String) -> some View {
        Text(t).font(Theme.label(14, .medium)).foregroundStyle(Theme.cream).frame(maxWidth: .infinity).frame(height: 42)
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.cream.opacity(0.18), lineWidth: 0.75))
    }
}

struct BackupFile: Transferable {
    let data: Data
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { $0.data }.suggestedFileName("Aurae backup.json")
    }
}

// MARK: - Compare: any perfumes, from any source

struct CompareButton: View {
    let id: String
    @Environment(UserStore.self) private var store
    var body: some View {
        let on = store.compare.contains(id)
        Button { withAnimation(Theme.bouncy) { store.toggleCompare(id) } } label: { GlassIcon(symbol: on ? "square.split.2x1.fill" : "square.split.2x1") }
            .accessibilityLabel(on ? "Remove from compare" : "Add to compare")
            .sensoryFeedback(.selection, trigger: on)
    }
}

struct CompareView: View {
    @Environment(UserStore.self) private var store
    private struct Entry: Identifiable { let item: ShelfItem; let facts: ScentFacts?; let match: Taste.Match?; var id: String { item.id } }

    var body: some View {
        let entries = store.compare.compactMap { ShelfItem(id: $0, store: store) }.map { i in
            let f = FactsStore.shared.facts(i.id)
            return Entry(item: i, facts: f, match: f.flatMap { Taste.learn(from: store, excluding: i.id).match($0) })
        }
        ScrollView {
            if entries.isEmpty {
                EmptyState(symbol: "square.split.2x1", title: "Nothing to compare", message: "Open a perfume and tap the split icon at the top. You can compare up to three, from any source.")
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(entries) { e in
                            NavigationLink(value: e.item.route) {
                                VStack(spacing: 8) {
                                    ItemBottle(item: e.item).frame(height: 120)
                                    Text(e.item.name).font(Theme.display(17)).foregroundStyle(Theme.cream).multilineTextAlignment(.center).lineLimit(3)
                                    Text(e.item.house).font(Theme.label(12)).foregroundStyle(Theme.muted).multilineTextAlignment(.center).lineLimit(2)
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(PressableStyle())
                        }
                    }
                    .padding(.bottom, 20)
                    if entries.contains(where: { $0.match != nil }) { row("Your taste", entries) { figure($0.match.map { "\($0.percent)%" }) } }
                    row("Fragrantica, out of 5", entries) { figure($0.facts?.fragrantica.map { String(format: "%.2f", $0) }) }
                    row("Parfumo, out of 10", entries) { figure($0.facts?.parfumo.map { String(format: "%.1f", $0) }) }
                    row("Longevity", entries) { bar($0.facts?.longevity) }
                    row("Sillage", entries) { bar($0.facts?.sillage) }
                    row("Main accords", entries) { e in
                        VStack(alignment: .leading, spacing: 5) {
                            ForEach(e.facts?.accords.prefix(5).map(\.name) ?? [], id: \.self) { a in
                                HStack(spacing: 6) {
                                    Circle().fill(Theme.color(forAccord: a.capitalized)).frame(width: 7, height: 7)
                                    Text(a).lineLimit(1).minimumScaleFactor(0.8)
                                }
                            }
                        }
                    }
                    if entries.count > 1 {
                        row("Only in this one", entries) { e in
                            let others = Set(entries.filter { $0.id != e.id }.flatMap { $0.facts?.notes ?? [] }.map { $0.lowercased() })
                            Text((e.facts?.notes ?? []).filter { !others.contains($0.lowercased()) }.prefix(6).joined(separator: ", ").ifEmpty("\u{2013}"))
                        }
                        let common = entries.dropFirst().reduce(Set((entries[0].facts?.notes ?? []).map { $0.lowercased() })) { $0.intersection(($1.facts?.notes ?? []).map { $0.lowercased() }) }
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Notes they share").font(Theme.label(13)).foregroundStyle(Theme.muted)
                            Text(common.sorted().joined(separator: ", ").ifEmpty("None in common")).font(Theme.label(15)).foregroundStyle(Theme.cream)
                        }
                        .padding(.vertical, 14)
                    }
                    row("Year", entries) { Text($0.facts?.year.map(String.init) ?? "\u{2013}") }
                    row("Your stars", entries) { e in
                        let r = store.entry(e.id).rating
                        if r == 0 { Text("\u{2013}").foregroundStyle(Theme.gold) } else { StarsLine(value: r, size: 11) }
                    }
                    if entries.contains(where: { $0.facts?.fragrantica == nil && $0.facts?.parfumo == nil }) {
                        Text(FactsStore.shared.catchingUp ? "Reading the missing figures\u{2026}" : "A dash means the figure couldn't be read here. Opening that perfume usually fills it in.")
                            .font(Theme.label(12)).foregroundStyle(Theme.muted).padding(.top, 14)
                    }
                    Button("Clear comparison") { withAnimation { store.clearCompare() } }
                        .font(Theme.label(14, .medium)).foregroundStyle(Theme.gold).padding(.top, 24)
                }
                .padding(20)
            }
            TabBarSpacer()
        }
        .background(AmbientBackground())
        .navigationTitle("Compare")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: store.compare) { await FactsStore.shared.catchUp(store, only: store.compare) }
    }

    private func figure(_ s: String?) -> some View {
        Text(s ?? "\u{2013}").font(Theme.display(24)).monospacedDigit().foregroundStyle(s == nil ? Theme.muted : Theme.cream)
    }

    private func bar(_ v: Double?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(v.map { String(format: "%.1f", $0) } ?? "\u{2013}").monospacedDigit()
            Meter(fraction: (v ?? 0) / 10)
        }
    }

    private func row<C: View>(_ title: String, _ entries: [Entry], @ViewBuilder cell: @escaping (Entry) -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(Theme.label(13)).foregroundStyle(Theme.muted)
            HStack(alignment: .top, spacing: 12) {
                ForEach(entries) { e in
                    cell(e).font(Theme.label(14)).foregroundStyle(Theme.cream).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(.vertical, 14)
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 0.5) }
    }
}

extension String {
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}

