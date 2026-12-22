import SwiftUI

struct PerfumeDetailView: View {
    let perfumeId: String
    @Environment(UserStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var scrollY: CGFloat = 0
    @State private var community = CommunityModel()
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
                ShelfButtons(perfumeId: p.id).padding(.horizontal, 20).appearIn(0.1)
                ratingCard(p).padding(.horizontal, 20).appearIn(0.14)
                TasteMatchCard(id: p.id).padding(.horizontal, 20).appearIn(0.16)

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

                CommunityPanel(name: p.name, house: catalog.brandName(p), model: community)
                FindSimilarButton(name: p.name, house: catalog.brandName(p))
                    .task {
                        community.onUpdate = { [community] in FactsStore.shared.record(p.id, name: p.name, house: catalog.brandName(p), from: community) }
                        await community.load(name: p.name, house: catalog.brandName(p))
                    }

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
    }

    // MARK: Hero

    private func hero(_ p: Perfume, colors: [Color]) -> some View {
        ZStack {
            // Ends inside its own frame, so the glow never shows an edge.
            RadialGradient(colors: [(community.palette?.color ?? colors[0]).opacity(0.26), .clear], center: .center, startRadius: 0, endRadius: 185)
            ForEach(0..<8, id: \.self) { i in
                FloatingParticle(color: colors[i % colors.count], index: i)
            }
            FlaconView(seed: p.id.stableSeed,
                       liquid: (community.palette ?? PaletteStore.get(p.name, catalog.brandName(p)))?.liquid ?? Theme.gradient(for: p),
                       title: p.name, subtitle: catalog.brandName(p), interactive: true,
                       cap: (community.palette ?? PaletteStore.get(p.name, catalog.brandName(p)))?.cap)
                .animation(.smooth(duration: 0.8), value: community.palette)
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
            ShareCardButton(card: ShareCardView(name: p.name, house: catalog.brandName(p), liquid: Theme.gradient(for: p),
                                                seed: p.id.stableSeed, accords: p.accords.map(\.name), rating: store.entry(p.id).rating))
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

    private func ratingCard(_ p: Perfume) -> some View {
        LikeRating(perfumeId: p.id)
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
