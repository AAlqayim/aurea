import SwiftUI

struct DiscoverView: View {
    @Environment(UserStore.self) private var store
    private let catalog = Catalog.shared
    @State private var heroIndex: String?

    private var hero: [Perfume] { Array(catalog.trending.prefix(6)) }
    private var heroColors: [Color] {
        let p = hero.first { $0.id == heroIndex } ?? hero.first
        return p.map(Theme.gradient(for:)) ?? [Theme.gold, Theme.copper]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                header.appearIn()
                if Demo.screen == "browse" { accordGrid }
                if Demo.screen != "foryou" { heroCarousel.appearIn(0.05) }
                if YearSummary.inSeason, store.owned.count >= YearSummary.needed { YearBanner() }
                TodaysPick()
                ForYou()

                if !store.recent.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionHeader(title: "Recently viewed")
                        ItemShelf(items: store.recent.compactMap { ShelfItem(id: $0, store: store) })
                    }
                    .appearIn(0.1)
                }

                VStack(alignment: .leading, spacing: 14) {
                    SectionHeader(title: "Browse by character", subtitle: "Tap an accord to explore")
                    accordGrid
                }
                .appearIn(0.12)

                LiveFamiliesStrip()

                VStack(alignment: .leading, spacing: 14) {
                    SectionHeader(title: "Modern favourites", subtitle: "Released 2015 and later")
                    HorizontalShelf(perfumes: catalog.perfumes.filter { $0.year >= 2015 }.sorted { $0.year > $1.year })
                }

                VStack(alignment: .leading, spacing: 14) {
                    SectionHeader(title: "Timeless classics", subtitle: "Still loved decades later")
                    HorizontalShelf(perfumes: catalog.perfumes.filter { $0.year < 2000 }.sorted { $0.year < $1.year })
                }

                VStack(alignment: .leading, spacing: 14) {
                    SectionHeader(title: "Houses")
                    brandStrip
                }

                journalTeaser
                TabBarSpacer()
            }
            .padding(.top, 8)
        }
        .scrollIndicators(.hidden)
        .background(AmbientBackground(colors: heroColors).animation(.easeInOut(duration: 1.2), value: heroIndex))
        .modifier(StatusFade())
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { if heroIndex == nil { heroIndex = hero.first?.id } }
        .task {
            try? await Task.sleep(for: .seconds(6))
            await FactsStore.shared.catchUp(store)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 8) {
                AuraMark().frame(width: 30, height: 30)
                Text("Aurae").font(Theme.display(22)).foregroundStyle(Theme.cream)
                Spacer()
                NavigationLink(value: Route.compare) {
                    ZStack(alignment: .topTrailing) {
                        GlassIcon(symbol: "square.split.2x1")
                        if !store.compare.isEmpty {
                            Text("\(store.compare.count)")
                                .font(Theme.label(10, .bold))
                                .foregroundStyle(Theme.ink)
                                .frame(width: 17, height: 17)
                                .background(Theme.gold, in: Circle())
                                .offset(x: 4, y: -4)
                                .contentTransition(.numericText())
                        }
                    }
                }
                .accessibilityLabel("Compare")
            }
            Text("Find your scent").font(Theme.display(38)).foregroundStyle(Theme.cream)
        }
        .padding(.horizontal, 20)
    }

    private var heroCarousel: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 14) {
                ForEach(hero) { p in
                    NavigationLink(value: Route.perfume(p.id)) {
                        HeroCard(perfume: p)
                    }
                    .buttonStyle(ZoomStyle(route: .perfume(p.id), radius: 32))
                    .accessibilityIdentifier("hero-card")
                    .containerRelativeFrame(.horizontal) { w, _ in w - 48 }
                    .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                        content
                            .scaleEffect(y: phase.isIdentity ? 1 : 0.9)
                            .opacity(phase.isIdentity ? 1 : 0.55)
                    }
                    .id(p.id)
                }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, 24, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $heroIndex)
        .frame(height: 440)
        .overlay(alignment: .bottom) {
            HStack(spacing: 6) {
                ForEach(hero) { p in
                    Capsule()
                        .fill(p.id == heroIndex ? Theme.cream : Theme.muted.opacity(0.4))
                        .frame(width: p.id == heroIndex ? 22 : 6, height: 6)
                }
            }
            .animation(Theme.spring, value: heroIndex)
            .offset(y: 20)
        }
    }

    private var accordGrid: some View {
        // The most common accord for each sculpture, so no two tiles look alike.
        var seen = Set<String>()
        let accords = Array(catalog.allAccords.filter { a in Sculpture.family(a).map { seen.insert($0).inserted } ?? false }.prefix(12))
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 20) {
            ForEach(accords, id: \.self) { a in
                NavigationLink(value: Route.accord(a)) {
                    VStack(spacing: 9) {
                        ScentObject(art: Sculpture.family(a), color: Theme.color(forAccord: a), size: 70)
                        Text(a).font(Theme.label(13)).foregroundStyle(Theme.cream).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity)
                }
                .accessibilityLabel("\(a), \(catalog.perfumes(accord: a).count) scents")
                .buttonStyle(PressableStyle())
            }
        }
        .padding(.horizontal, 20)
    }

    private var brandStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(catalog.brands) { b in
                    NavigationLink(value: Route.brand(b.id)) {
                        Text(b.name).font(Theme.display(17)).foregroundStyle(Theme.cream)
                            .padding(.horizontal, 20).frame(height: 54)
                            .background(Theme.surface.opacity(0.82), in: Capsule())
                    }
                    .buttonStyle(PressableStyle())
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private var journalTeaser: some View {
        NavigationLink(value: Route.journal) {
            HStack(spacing: 16) {
                Image(systemName: "book.pages.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(Theme.cream)
                    .frame(width: 58, height: 58)
                    .background(Theme.surfaceHigh, in: RoundedRectangle(cornerRadius: 16))
                VStack(alignment: .leading, spacing: 3) {
                    Text("The Aurae Journal").font(Theme.display(18)).foregroundStyle(Theme.cream)
                    Text("Guides on notes, families and how to wear fragrance").font(Theme.label(13)).foregroundStyle(Theme.muted)
                }
                Spacer()
                Image(systemName: "arrow.right").foregroundStyle(Theme.gold)
            }
            .padding(16)
            .card()
        }
        .buttonStyle(PressableStyle())
        .padding(.horizontal, 20)
    }
}

struct HeroCard: View {
    let perfume: Perfume
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            AuraFill(colors: Theme.gradient(for: perfume))
            BottleView(perfume: perfume)
                .frame(height: 262)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.top, 26)
                // The bottle travels further than its card as you swipe, which gives the row depth.
                .scrollTransition(.interactive, axis: .horizontal) { c, phase in c.offset(x: phase.value * 70).rotationEffect(.degrees(phase.value * 8)) }
            LinearGradient(colors: [.clear, Theme.ink.opacity(0.72)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 5) {
                Text(perfume.name).font(Theme.display(34)).foregroundStyle(Theme.cream).lineLimit(1).minimumScaleFactor(0.6)
                Text(Catalog.shared.brandName(perfume)).font(Theme.label(15)).foregroundStyle(Theme.cream.opacity(0.85))
                Text(perfume.summary).font(Theme.label(13)).foregroundStyle(Theme.cream.opacity(0.68)).lineLimit(2).padding(.top, 3)
            }
            .padding(24)
        }
        .frame(height: 420)
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        .modifier(ZoomMark())
    }
}
