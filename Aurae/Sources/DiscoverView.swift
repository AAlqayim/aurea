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
                if Demo.screen != "foryou" { heroCarousel.appearIn(0.05) }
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
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { if heroIndex == nil { heroIndex = hero.first?.id } }
        .task {
            try? await Task.sleep(for: .seconds(6))
            await FactsStore.shared.catchUp(store)
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(greeting.uppercased())
                    .font(Theme.label(12, .semibold)).tracking(2)
                    .foregroundStyle(Theme.muted)
                Text("Find your scent")
                    .font(Theme.display(34))
                    .foregroundStyle(Theme.cream)
            }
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
        }
        .padding(.horizontal, 20)
    }

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: .now)
        switch h {
        case 5..<12: return "Good morning"
        case 12..<18: return "Good afternoon"
        default: return "Good evening"
        }
    }

    private var heroCarousel: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 14) {
                ForEach(hero) { p in
                    NavigationLink(value: Route.perfume(p.id)) {
                        HeroCard(perfume: p)
                    }
                    .buttonStyle(PressableStyle(scale: 0.98))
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
        .frame(height: 380)
        .overlay(alignment: .bottom) {
            HStack(spacing: 6) {
                ForEach(hero) { p in
                    Capsule()
                        .fill(p.id == heroIndex ? Theme.gold : Theme.muted.opacity(0.4))
                        .frame(width: p.id == heroIndex ? 22 : 6, height: 6)
                }
            }
            .animation(Theme.spring, value: heroIndex)
            .offset(y: 20)
        }
    }

    private var accordGrid: some View {
        let accords = Array(catalog.allAccords.prefix(12))
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 10)], spacing: 10) {
            ForEach(accords, id: \.self) { a in
                NavigationLink(value: Route.accord(a)) {
                    let c = Theme.color(forAccord: a)
                    VStack(alignment: .leading, spacing: 10) {
                        Circle().fill(c.gradient).frame(width: 26, height: 26)
                            .shadow(color: c.opacity(0.6), radius: 8)
                        Text(a).font(Theme.label(14, .semibold)).foregroundStyle(Theme.cream)
                        Text("\(catalog.perfumes(accord: a).count) scents").font(Theme.label(11)).foregroundStyle(Theme.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(LinearGradient(colors: [c.opacity(0.18), Theme.surface], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.line))
                }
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
                        VStack(spacing: 8) {
                            Text(initials(b.name))
                                .font(Theme.display(20))
                                .foregroundStyle(Theme.ink)
                                .frame(width: 64, height: 64)
                                .background(Theme.accent, in: Circle())
                            Text(b.name).font(Theme.label(11, .semibold)).foregroundStyle(Theme.cream)
                                .lineLimit(2).multilineTextAlignment(.center)
                                .frame(width: 84)
                        }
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
                    .foregroundStyle(Theme.accent)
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

    private func initials(_ s: String) -> String {
        let parts = s.split(whereSeparator: { $0 == " " || $0 == "&" }).prefix(2)
        return parts.compactMap { $0.first.map(String.init) }.joined()
    }
}

struct HeroCard: View {
    let perfume: Perfume
    var body: some View {
        let colors = Theme.gradient(for: perfume)
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(LinearGradient(colors: [colors[0].opacity(0.55), Theme.surface], startPoint: .topTrailing, endPoint: .bottomLeading))
            BottleView(perfume: perfume)
                .frame(height: 230)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(.top, 26)
                .padding(.trailing, 24)
            VStack(alignment: .leading, spacing: 8) {
                Pill(text: "TRENDING TODAY", symbol: "flame.fill", color: Theme.gold)
                Text(Catalog.shared.brandName(perfume).uppercased())
                    .font(Theme.label(12, .semibold)).tracking(1.5)
                    .foregroundStyle(Theme.cream.opacity(0.8))
                Text(perfume.name)
                    .font(Theme.display(32))
                    .foregroundStyle(Theme.cream)
                    .lineLimit(2)
                Text(perfume.summary)
                    .font(Theme.label(13))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
            }
            .padding(22)
        }
        .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(.white.opacity(0.1)))
        .frame(height: 360)
    }
}
