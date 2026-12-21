import SwiftUI

struct CollectionView: View {
    @Environment(UserStore.self) private var store
    @State private var shelf: Shelf = .have
    @Namespace private var ns

    var body: some View {
        let list = store.items(on: shelf)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("My shelf").font(Theme.display(34)).foregroundStyle(Theme.cream).padding(.horizontal, 20)
                stats.padding(.horizontal, 20).appearIn()
                profile.padding(.horizontal, 20).appearIn(0.06)

                HStack(spacing: 4) {
                    ForEach(Shelf.allCases) { s in
                        Button { withAnimation(Theme.bouncy) { shelf = s } } label: {
                            VStack(spacing: 6) {
                                HStack(spacing: 4) {
                                    Image(systemName: s.symbol).font(.system(size: 11))
                                    Text(s.short)
                                }
                                .font(Theme.label(13, .semibold))
                                .foregroundStyle(shelf == s ? Theme.cream : Theme.muted)
                                ZStack {
                                    Capsule().fill(.clear).frame(height: 3)
                                    if shelf == s {
                                        Capsule().fill(Theme.accent).frame(height: 3)
                                            .matchedGeometryEffect(id: "underline", in: ns)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
                .sensoryFeedback(.selection, trigger: shelf)

                if list.isEmpty {
                    EmptyState(symbol: shelf.symbol, title: "Nothing here yet", message: "Open any fragrance and tap \"\(shelf.short)\" to add it to this shelf.")
                } else {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(list) { item in
                            GeometryReader { geo in
                                switch item {
                                case .local(let p): PerfumeCard(perfume: p, width: geo.size.width)
                                case .remote(let r): LiveCard(ref: r, width: geo.size.width)
                                }
                            }
                                .aspectRatio(0.62, contentMode: .fit)
                                .transition(.scale(scale: 0.8).combined(with: .opacity))
                        }
                    }
                    .padding(.horizontal, 20)
                    .id(shelf)
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
                }

                let myReviews = store.reviews.sorted { $0.date > $1.date }
                if !myReviews.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(title: "My reviews")
                        ForEach(myReviews) { r in
                            NavigationLink(value: store.remoteRef(r.perfumeId).map { Route.live($0) } ?? Route.perfume(r.perfumeId)) {
                                ReviewCard(review: r, showPerfume: true)
                            }
                                .buttonStyle(PressableStyle(scale: 0.98))
                        }
                        .padding(.horizontal, 20)
                    }
                }
                TabBarSpacer()
            }
            .padding(.top, 8)
        }
        .background(AmbientBackground())
        .toolbar(.hidden, for: .navigationBar)
    }

    private var stats: some View {
        HStack(spacing: 10) {
            statTile("\(store.items(on: .have).count)", "Owned", "checkmark.seal.fill")
            statTile("\(store.items(on: .want).count)", "Wishlist", "heart.fill")
            statTile("\(store.ratedCount)", "Rated", "star.fill")
        }
    }

    private func statTile(_ value: String, _ title: String, _ symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol).foregroundStyle(Theme.accent)
            Text(value).font(Theme.display(28)).foregroundStyle(Theme.cream).contentTransition(.numericText())
            Text(title).font(Theme.label(12)).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .card(18)
    }

    @ViewBuilder
    private var profile: some View {
        let prof = store.scentProfile()
        if !prof.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Your scent profile").font(Theme.display(20)).foregroundStyle(Theme.cream)
                Text("Built from the accords of everything you own").font(Theme.label(12)).foregroundStyle(Theme.muted)
                AccordBars(accords: prof.map { Accord(name: $0.0, strength: Int($0.1 * 100)) })
            }
            .padding(16)
            .card()
        }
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
                row(.compare, "Compare", store.compare.isEmpty ? "Pick up to 3 from any fragrance page" : "\(store.compare.count) selected", "square.split.2x1.fill")

                VStack(alignment: .leading, spacing: 8) {
                    Text("About Aurae").font(Theme.display(18)).foregroundStyle(Theme.cream)
                    Text("An independent fragrance encyclopedia. Aurae ships with \(Catalog.shared.perfumes.count) curated fragrances and \(Catalog.shared.notes.count) notes, and searches the wider Scento Perfume API live. Community reviews open on Fragrantica and Parfumo. Your shelf, ratings, votes and reviews are stored only on this device.")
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
        .toolbar(.hidden, for: .navigationBar)
    }

    private func row(_ route: Route, _ title: String, _ subtitle: String, _ symbol: String) -> some View {
        NavigationLink(value: route) {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.system(size: 20))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 48, height: 48)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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

// MARK: - Compare

struct CompareView: View {
    @Environment(UserStore.self) private var store
    var body: some View {
        let items = store.compare.compactMap(Catalog.shared.perfume)
        ScrollView {
            if items.isEmpty {
                EmptyState(symbol: "square.split.2x1", title: "Nothing to compare", message: "Open a fragrance and tap the compare icon at the top. You can compare up to three.")
            } else {
                VStack(spacing: 20) {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(items) { p in
                            NavigationLink(value: Route.perfume(p.id)) {
                                VStack(spacing: 8) {
                                    BottleView(perfume: p).frame(height: 110)
                                    Text(p.name).font(Theme.display(15)).foregroundStyle(Theme.cream).multilineTextAlignment(.center).lineLimit(2)
                                    Text(Catalog.shared.brandName(p)).font(Theme.label(11)).foregroundStyle(Theme.muted)
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(PressableStyle())
                        }
                    }
                    compareRow("Year") { Text(String($0.year)) }
                    compareRow("Type") { Text($0.concentration) }
                    compareRow("Gender") { Text($0.gender) }
                    compareRow("Top accords") { p in
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(p.accords.prefix(4), id: \.name) { a in
                                HStack(spacing: 4) {
                                    Circle().fill(Theme.color(forAccord: a.name)).frame(width: 7)
                                    Text(a.name)
                                }
                            }
                        }
                    }
                    compareRow("Shared notes") { p in
                        let others = items.filter { $0.id != p.id }.map { Set($0.allNotes) }
                        let shared = Set(p.allNotes).filter { n in others.contains { $0.contains(n) } }
                        Text(shared.compactMap { Catalog.shared.note($0)?.name }.sorted().joined(separator: ", ").ifEmpty("—"))
                    }
                    compareRow("Your rating") { p in
                        let r = store.entry(p.id).rating
                        Text(r == 0 ? "—" : String(repeating: "★", count: r))
                    }
                    Button("Clear comparison", role: .destructive) { withAnimation { store.clearCompare() } }
                        .font(Theme.label(14, .semibold))
                }
                .padding(20)
            }
            TabBarSpacer()
        }
        .background(AmbientBackground())
        .navigationTitle("Compare")
    }

    private func compareRow<C: View>(_ title: String, @ViewBuilder cell: @escaping (Perfume) -> C) -> some View {
        let items = store.compare.compactMap(Catalog.shared.perfume)
        return VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased()).font(Theme.label(11, .semibold)).tracking(1.4).foregroundStyle(Theme.gold)
            HStack(alignment: .top, spacing: 10) {
                ForEach(items) { p in
                    cell(p)
                        .font(Theme.label(13))
                        .foregroundStyle(Theme.cream)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(14)
        .card(18)
        .appearIn()
    }
}

extension String {
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}

// MARK: - Review composer

struct ReviewComposer: View {
    let perfume: Perfume
    let existing: Review?
    @Environment(UserStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var rating = 0
    @State private var title = ""
    @State private var text = ""
    @State private var saved = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(spacing: 14) {
                        BottleView(perfume: perfume).frame(height: 80)
                        VStack(alignment: .leading) {
                            Text(perfume.name).font(Theme.display(22)).foregroundStyle(Theme.cream)
                            Text(Catalog.shared.brandName(perfume)).font(Theme.label(13)).foregroundStyle(Theme.muted)
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Rating").font(Theme.label(13, .semibold)).foregroundStyle(Theme.muted)
                        StarRating(value: rating, size: 32) { v in withAnimation(Theme.bouncy) { rating = v } }
                    }
                    TextField("Headline (optional)", text: $title)
                        .font(Theme.display(18))
                        .padding(14)
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14))
                    TextField("How does it smell on you? How long does it last?", text: $text, axis: .vertical)
                        .lineLimit(6...14)
                        .padding(14)
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14))
                }
                .padding(20)
            }
            .background(Theme.ink)
            .navigationTitle(existing == nil ? "New review" : "Edit review")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
                        var r = existing ?? Review(perfumeId: perfume.id, rating: 0, title: "", body: "")
                        r.rating = rating
                        r.title = title
                        r.body = text
                        withAnimation(Theme.spring) { store.add(r) }
                        saved.toggle()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .sensoryFeedback(.success, trigger: saved)
            .onAppear {
                if let e = existing { rating = e.rating; title = e.title; text = e.body }
                else { rating = store.entry(perfume.id).rating }
            }
        }
    }
}
