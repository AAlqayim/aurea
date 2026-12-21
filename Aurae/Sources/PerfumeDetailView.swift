import SwiftUI

struct PerfumeDetailView: View {
    let perfumeId: String
    @Environment(UserStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var showReview = false
    @State private var editing: Review?
    @State private var scrollY: CGFloat = 0
    private let catalog = Catalog.shared

    var body: some View {
        if let p = catalog.perfume(perfumeId) {
            content(p)
        } else {
            EmptyState(symbol: "questionmark", title: "Not found", message: "This fragrance isn't in the catalogue.")
        }
    }

    private func content(_ p: Perfume) -> some View {
        let colors = Theme.gradient(for: p)
        return ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                hero(p, colors: colors)
                titleBlock(p).padding(.horizontal, 20).appearIn(0.05)
                shelfButtons(p).padding(.horizontal, 20).appearIn(0.1)
                ratingCard(p).padding(.horizontal, 20).appearIn(0.14)

                section("Main accords") { AccordBars(accords: p.accords) }
                section("About") {
                    Text(p.summary)
                        .font(.system(size: 16, design: .serif))
                        .foregroundStyle(Theme.cream.opacity(0.9))
                        .lineSpacing(4)
                }
                section("Fragrance notes") { NotePyramid(perfume: p) }

                if !p.perfumerIds.isEmpty {
                    section("Perfumer") {
                        VStack(spacing: 10) {
                            ForEach(p.perfumerIds, id: \.self) { id in
                                if let pf = catalog.perfumer(id) { PerfumerRow(perfumer: pf) }
                            }
                        }
                    }
                }

                FragranticaSummary(id: p.id, name: p.name, house: catalog.brandName(p))
                CommunityLinks(name: p.name, house: catalog.brandName(p))
                section("Your votes", subtitle: "How it performs on you") { VotesPanel(perfumeId: p.id) }
                section("When to wear") { WearPanel(perfumeId: p.id) }
                reviewsSection(p)

                VStack(alignment: .leading, spacing: 14) {
                    SectionHeader(title: "Reminds me of", subtitle: "Similar accords and notes")
                    HorizontalShelf(perfumes: catalog.similar(to: p))
                }

                LiveNeighbours(name: p.name)

                VStack(alignment: .leading, spacing: 14) {
                    SectionHeader(title: "More from \(catalog.brandName(p))")
                    HorizontalShelf(perfumes: catalog.perfumes(brand: p.brandId).filter { $0.id != p.id })
                }
                TabBarSpacer()
            }
        }
        .onScrollGeometryChangeCompat { scrollY = $0 }
        .scrollIndicators(.hidden)
        .background(AmbientBackground(colors: colors))
        .navigationBarBackButtonHidden()
        .toolbar(.hidden, for: .navigationBar)
        .overlay(alignment: .top) { topBar(p) }
        .onAppear { store.viewed(p.id) }
        .sheet(isPresented: $showReview) {
            ReviewComposer(perfume: p, existing: editing)
                .presentationDetents([.large])
                .presentationCornerRadius(32)
        }
    }

    // MARK: Hero

    private func hero(_ p: Perfume, colors: [Color]) -> some View {
        ZStack {
            RadialGradient(colors: [colors[0].opacity(0.55), .clear], center: .center, startRadius: 10, endRadius: 260)
            ForEach(0..<8, id: \.self) { i in
                FloatingParticle(color: colors[i % colors.count], index: i)
            }
            BottleView(perfume: p, interactive: true)
                .frame(height: 300)
                .visualEffect { content, geo in
                    let y = geo.frame(in: .scrollView).minY
                    return content
                        .scaleEffect(y > 0 ? 1 + y / 600 : max(0.75, 1 + y / 900))
                        .offset(y: y > 0 ? -y / 2 : -y / 3)
                        .blur(radius: y < -120 ? min(8, (-y - 120) / 30) : 0)
                }
        }
        .frame(height: 380)
        .frame(maxWidth: .infinity)
        .padding(.top, 40)
    }

    private func topBar(_ p: Perfume) -> some View {
        let solid = scrollY > 300
        return HStack {
            Button { dismiss() } label: { GlassIcon(symbol: "chevron.left") }
            Spacer()
            Text(p.name)
                .font(Theme.display(17))
                .foregroundStyle(Theme.cream)
                .opacity(solid ? 1 : 0)
                .offset(y: solid ? 0 : 8)
            Spacer()
            Button {
                withAnimation(Theme.bouncy) { store.toggleCompare(p.id) }
            } label: {
                GlassIcon(symbol: store.compare.contains(p.id) ? "square.split.2x1.fill" : "square.split.2x1")
            }
            ShareLink(item: "\(p.name) by \(catalog.brandName(p)) — \(p.summary)") {
                GlassIcon(symbol: "square.and.arrow.up")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background {
            Rectangle().fill(.ultraThinMaterial)
                .mask(LinearGradient(colors: [.black, .black, .clear], startPoint: .top, endPoint: .bottom))
                .ignoresSafeArea()
                .opacity(solid ? 1 : 0)
        }
        .animation(Theme.spring, value: solid)
    }

    // MARK: Blocks

    private func titleBlock(_ p: Perfume) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            NavigationLink(value: Route.brand(p.brandId)) {
                HStack(spacing: 4) {
                    Text(catalog.brandName(p).uppercased()).tracking(1.6)
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
                }
                .font(Theme.label(13, .semibold))
                .foregroundStyle(Theme.gold)
            }
            Text(p.name).font(Theme.display(38)).foregroundStyle(Theme.cream)
            FlowLayout(spacing: 6) {
                Pill(text: p.gender, symbol: genderSymbol(p.gender), color: Theme.cream)
                Pill(text: p.concentration, symbol: "drop.fill", color: Theme.cream)
                Pill(text: String(p.year), symbol: "calendar", color: Theme.cream)
                if let fam = p.accords.first?.name {
                    Pill(text: fam, color: Theme.color(forAccord: fam))
                }
            }
        }
    }

    private func genderSymbol(_ g: String) -> String {
        switch g {
        case "Feminine": "figure.dress.line.vertical.figure"
        case "Masculine": "figure.stand"
        default: "figure.2"
        }
    }

    private func shelfButtons(_ p: Perfume) -> some View {
        HStack(spacing: 8) {
            ForEach(Shelf.allCases) { shelf in
                let on = store.isOn(shelf, p.id)
                Button {
                    withAnimation(Theme.bouncy) { store.toggle(shelf, p.id) }
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: shelf.symbol)
                            .font(.system(size: 18, weight: .semibold))
                            .symbolEffect(.bounce, value: on)
                        Text(shelf.short).font(Theme.label(11, .semibold))
                    }
                    .foregroundStyle(on ? Theme.ink : Theme.cream)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(on ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.surface))
                    }
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.line))
                }
                .buttonStyle(PressableStyle(scale: 0.92))
                .sensoryFeedback(.impact(weight: .light), trigger: on)
            }
        }
    }

    private func ratingCard(_ p: Perfume) -> some View {
        let r = store.entry(p.id).rating
        return HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Your rating").font(Theme.label(13, .semibold)).foregroundStyle(Theme.muted)
                Text(r == 0 ? "Tap to rate" : ["", "Dislike", "Meh", "OK", "Like", "Love"][r])
                    .font(Theme.display(20)).foregroundStyle(Theme.cream)
                    .contentTransition(.interpolate)
            }
            Spacer()
            StarRating(value: r, size: 22) { v in
                withAnimation(Theme.bouncy) { store.setRating(v, p.id) }
            }
        }
        .padding(16)
        .card()
    }

    private func reviewsSection(_ p: Perfume) -> some View {
        let reviews = store.reviews(for: p.id)
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Reviews").font(Theme.display(22)).foregroundStyle(Theme.cream)
                Spacer()
                Button {
                    editing = nil
                    showReview = true
                } label: {
                    Label("Write", systemImage: "square.and.pencil")
                        .font(Theme.label(14, .semibold))
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .foregroundStyle(Theme.ink)
                        .background(Theme.accent, in: Capsule())
                }
                .buttonStyle(PressableStyle())
            }
            if reviews.isEmpty {
                Text("Your thoughts stay on this phone. Write about how it smells on you, the compliments it gets, or when you reach for it.")
                    .font(Theme.label(14)).foregroundStyle(Theme.muted)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
            } else {
                ForEach(reviews) { review in
                    ReviewCard(review: review)
                        .contextMenu {
                            Button("Edit", systemImage: "pencil") { editing = review; showReview = true }
                            Button("Delete", systemImage: "trash", role: .destructive) {
                                withAnimation(Theme.spring) { store.delete(review) }
                            }
                        }
                        .transition(.asymmetric(insertion: .scale(scale: 0.9).combined(with: .opacity), removal: .opacity))
                }
            }
        }
        .padding(.horizontal, 20)
    }

    private func section<C: View>(_ title: String, subtitle: String? = nil, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.display(22)).foregroundStyle(Theme.cream)
                if let subtitle { Text(subtitle).font(Theme.label(13)).foregroundStyle(Theme.muted) }
            }
            content()
        }
        .padding(.horizontal, 20)
    }
}

/// Live "shares its structure with" list from Scento for a curated perfume.
struct LiveNeighbours: View {
    let name: String
    @State private var items: [ScentoRef] = []
    var body: some View {
        Group {
            if !items.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    SectionHeader(title: "Shares its structure", subtitle: "Live matches from the wider database")
                    LiveShelf(items: items)
                    ScentoCredit()
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .task {
            guard items.isEmpty, let n = try? await ScentoAPI.shared.neighbours(name) else { return }
            withAnimation(Theme.spring) { items = n.detail.neighbours ?? [] }
        }
    }
}

struct FloatingParticle: View {
    let color: Color
    let index: Int
    @State private var up = false
    var body: some View {
        let seed = Double(index)
        Circle()
            .fill(color.opacity(0.6))
            .frame(width: CGFloat(4 + index % 4 * 3))
            .offset(x: CGFloat(cos(seed * 1.7) * 140), y: up ? CGFloat(-160 + sin(seed) * 40) : CGFloat(120 + sin(seed * 2) * 30))
            .opacity(up ? 0 : 0.9)
            .onAppear {
                withAnimation(.easeOut(duration: 4 + seed.truncatingRemainder(dividingBy: 3)).repeatForever(autoreverses: false).delay(seed * 0.4)) {
                    up = true
                }
            }
    }
}

struct PerfumerRow: View {
    let perfumer: Perfumer
    var body: some View {
        NavigationLink(value: Route.perfumer(perfumer.id)) {
            HStack(spacing: 12) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(perfumer.name).font(Theme.label(16, .semibold)).foregroundStyle(Theme.cream)
                    Text("\(Catalog.shared.perfumes(perfumer: perfumer.id).count) fragrances in Aurae")
                        .font(Theme.label(12)).foregroundStyle(Theme.muted)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.muted)
            }
            .padding(12)
            .card(18)
        }
        .buttonStyle(PressableStyle(scale: 0.98))
    }
}

struct VotesPanel: View {
    let perfumeId: String
    @Environment(UserStore.self) private var store
    var body: some View {
        VStack(spacing: 18) {
            ForEach(VoteKind.allCases) { kind in
                let chosen = store.entry(perfumeId).votes[kind]
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label(kind.title, systemImage: kind.symbol)
                            .font(Theme.label(14, .semibold)).foregroundStyle(Theme.cream)
                        Spacer()
                        if let c = chosen {
                            Text(kind.options[c]).font(Theme.label(13, .semibold)).foregroundStyle(Theme.gold)
                                .transition(.push(from: .bottom))
                                .id(c)
                        }
                    }
                    HStack(spacing: 5) {
                        ForEach(kind.options.indices, id: \.self) { i in
                            let lit = chosen.map { i <= $0 } ?? false
                            Button {
                                withAnimation(Theme.bouncy) { store.vote(kind, i, perfumeId) }
                            } label: {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(lit ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.surfaceHigh))
                                    .frame(height: 12)
                                    .scaleEffect(y: chosen == i ? 1.5 : 1)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .sensoryFeedback(.selection, trigger: chosen)
                    HStack {
                        Text(kind.options.first ?? "")
                        Spacer()
                        Text(kind.options.last ?? "")
                    }
                    .font(Theme.label(10)).foregroundStyle(Theme.muted)
                }
            }
        }
        .padding(16)
        .card()
    }
}

struct WearPanel: View {
    let perfumeId: String
    @Environment(UserStore.self) private var store
    var body: some View {
        let chosen = store.entry(perfumeId).wear
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(WearTime.allCases) { t in
                let on = chosen.contains(t)
                Button {
                    withAnimation(Theme.bouncy) { store.toggleWear(t, perfumeId) }
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: t.symbol)
                            .font(.system(size: 20))
                            .symbolEffect(.bounce, value: on)
                        Text(t.title).font(Theme.label(12, .semibold))
                    }
                    .foregroundStyle(on ? Theme.ink : Theme.cream)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(on ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.surface), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.line))
                }
                .buttonStyle(PressableStyle(scale: 0.93))
            }
        }
    }
}

struct ReviewCard: View {
    let review: Review
    var showPerfume = false
    @Environment(UserStore.self) private var store
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if showPerfume {
                let d = store.displayName(review.perfumeId)
                Text("\(d.name) · \(d.house)").font(Theme.label(12, .semibold)).foregroundStyle(Theme.gold)
            }
            HStack {
                StarRating(value: review.rating, size: 12)
                Spacer()
                Text(review.date, style: .date).font(Theme.label(11)).foregroundStyle(Theme.muted)
            }
            if !review.title.isEmpty {
                Text(review.title).font(Theme.display(17)).foregroundStyle(Theme.cream)
            }
            Text(review.body).font(Theme.label(14)).foregroundStyle(Theme.cream.opacity(0.85)).lineSpacing(3)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

extension View {
    /// Reports vertical scroll offset (iOS 18 API with iOS 17 fallback that does nothing).
    @ViewBuilder
    func onScrollGeometryChangeCompat(_ action: @escaping (CGFloat) -> Void) -> some View {
        if #available(iOS 18.0, *) {
            self.onScrollGeometryChange(for: CGFloat.self) { geo in
                geo.contentOffset.y + geo.contentInsets.top
            } action: { _, new in
                action(new)
            }
        } else {
            self
        }
    }
}
