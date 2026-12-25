import SwiftUI

// MARK: - Notes

struct NotesView: View {
    @State private var query = ""
    @State private var family: String? = nil
    @Namespace private var ns
    private let catalog = Catalog.shared

    private var notes: [Note] {
        catalog.notes.filter { n in
            (family == nil || n.family == family) && (query.isEmpty || n.name.localizedCaseInsensitiveContains(query))
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Notes").font(Theme.display(34)).foregroundStyle(Theme.cream)
                    Text("\(catalog.notes.count) ingredients, from bergamot to oud").font(Theme.label(14)).foregroundStyle(Theme.muted)
                }
                .padding(.horizontal, 20)

                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted)
                    TextField("Search notes", text: $query).foregroundStyle(Theme.cream)
                }
                .padding(14)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .padding(.horizontal, 20)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        familyChip(nil, title: "All")
                        ForEach(catalog.noteFamilies, id: \.self) { familyChip($0, title: $0) }
                    }
                    .padding(.horizontal, 20)
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 26) {
                    ForEach(notes) { note in
                        NavigationLink(value: Route.note(note.id)) { NoteTile(note: note) }
                            .buttonStyle(PressableStyle())
                            .transition(.scale(scale: 0.85).combined(with: .opacity))
                    }
                }
                .padding(.horizontal, 20)
                .animation(Theme.spring, value: notes.map(\.id))
                TabBarSpacer()
            }
            .padding(.top, 8)
        }
        .background(AmbientBackground(colors: [Theme.color(forFamily: family ?? "Green"), Theme.copper]))
        .toolbar(.hidden, for: .navigationBar)
    }

    private func familyChip(_ value: String?, title: String) -> some View {
        let on = family == value
        return Button {
            withAnimation(Theme.bouncy) { family = value }
        } label: {
            VStack(spacing: 6) {
                if let value {
                    ScentObject(art: Sculpture.family(value), color: Theme.color(forFamily: value), size: 58)
                } else {
                    AuraMark().frame(width: 50, height: 50).frame(width: 58, height: 58)
                }
                Text(title).font(Theme.label(12, .medium))
            }
            .frame(width: 84, height: 98)
            .foregroundStyle(on ? Theme.cream : Theme.muted)
            .background {
                if on {
                    RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.surfaceHigh).matchedGeometryEffect(id: "fam", in: ns)
                }
            }
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(on ? .isSelected : [])
        }
        .buttonStyle(PressableStyle())
    }
}

struct NoteTile: View {
    let note: Note
    var body: some View {
        let c = Theme.color(forFamily: note.family)
        VStack(spacing: 10) {
            ScentObject(art: Sculpture.note(note.name), color: c, size: 88)
            VStack(spacing: 2) {
                Text(note.name).font(Theme.display(16)).foregroundStyle(Theme.cream).lineLimit(1).minimumScaleFactor(0.75)
                Text(note.family).font(Theme.label(12)).foregroundStyle(Theme.muted)
            }
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}

struct NoteDetailView: View {
    let noteId: String
    private let catalog = Catalog.shared
    @State private var ripple = false

    var body: some View {
        if let note = catalog.note(noteId) {
            let c = Theme.color(forFamily: note.family)
            let list = catalog.perfumes(note: note.id)
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    ZStack {
                        ForEach(0..<3, id: \.self) { i in
                            Circle()
                                .stroke(c.opacity(0.4), lineWidth: 1.5)
                                .frame(width: 120, height: 120)
                                .scaleEffect(ripple ? 2.2 : 0.8)
                                .opacity(ripple ? 0 : 0.8)
                                .animation(.easeOut(duration: 2.4).repeatForever(autoreverses: false).delay(Double(i) * 0.8), value: ripple)
                        }
                        ScentObject(art: Sculpture.note(note.name), color: c, size: 158, floating: true)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 240)
                    .onAppear { ripple = true }

                    VStack(alignment: .leading, spacing: 8) {
                        Pill(text: note.family, symbol: Theme.symbol(forFamily: note.family), color: c)
                        Text(note.name).font(Theme.display(38)).foregroundStyle(Theme.cream)
                        Text(note.summary).font(.system(size: 16, design: .default)).foregroundStyle(Theme.cream.opacity(0.85))
                    }
                    .padding(.horizontal, 20)
                    .appearIn()

                    tierStats(note, list: list).padding(.horizontal, 20).appearIn(0.08)

                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(title: "Curated picks with \(note.name)")
                        VStack(spacing: 10) {
                            ForEach(list) { PerfumeRow(perfume: $0) }
                        }
                        .padding(.horizontal, 20)
                    }
                    LiveNoteSection(name: note.name)
                    TabBarSpacer()
                }
            }
            .background(AmbientBackground(colors: [c, c.opacity(0.6), Theme.surfaceHigh], live: true))
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func tierStats(_ note: Note, list: [Perfume]) -> some View {
        let top = list.filter { $0.top.contains(note.id) }.count
        let heart = list.filter { $0.heart.contains(note.id) }.count
        let base = list.filter { $0.base.contains(note.id) }.count
        return HStack(spacing: 10) {
            stat("Top", top)
            stat("Heart", heart)
            stat("Base", base)
        }
    }

    private func stat(_ title: String, _ value: Int) -> some View {
        VStack(spacing: 4) {
            Text("\(value)").font(Theme.display(26)).foregroundStyle(Theme.cream)
            Text(title).font(Theme.label(12)).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .card(18)
    }
}

// MARK: - Accords & families

struct AccordView: View {
    let accord: String
    var body: some View {
        let c = Theme.color(forAccord: accord)
        let list = Catalog.shared.perfumes(accord: accord)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    ScentObject(art: Sculpture.family(accord), color: c, size: 132, floating: true).padding(.bottom, 8)
                    Text(accord).font(Theme.display(36)).foregroundStyle(Theme.cream)
                    Text("\(list.count) fragrances where \(accord.lowercased()) leads").font(Theme.label(14)).foregroundStyle(Theme.muted)
                }
                .padding(.horizontal, 20)
                .appearIn()
                VStack(spacing: 10) {
                    ForEach(Array(list.enumerated()), id: \.element.id) { i, p in
                        PerfumeRow(perfume: p, trailing: "\(Catalog.shared.strength(of: accord, in: p))%")
                            .appearIn(Double(min(i, 8)) * 0.04)
                    }
                }
                .padding(.horizontal, 20)
                TabBarSpacer()
            }
        }
        .background(AmbientBackground(colors: [c, c.opacity(0.6), Theme.surfaceHigh], live: true))
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct FamilyView: View {
    let family: String
    var body: some View {
        let notes = Catalog.shared.notes.filter { $0.family == family }
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(notes) { n in
                    NavigationLink(value: Route.note(n.id)) { NoteTile(note: n) }.buttonStyle(PressableStyle())
                }
            }
            .padding(20)
            TabBarSpacer()
        }
        .background(AmbientBackground(colors: [Theme.color(forFamily: family), Theme.copper]))
        .navigationTitle(family)
    }
}

// MARK: - Brands

struct BrandsView: View {
    @State private var query = ""
    var body: some View {
        let brands = Catalog.shared.brands.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
        ScrollView {
            VStack(spacing: 10) {
                ForEach(brands) { b in
                    NavigationLink(value: Route.brand(b.id)) {
                        HStack(spacing: 14) {
                            Text(String(b.name.prefix(1)))
                                .font(Theme.display(22)).foregroundStyle(Theme.ink)
                                .frame(width: 50, height: 50)
                                .background(Theme.accent, in: RoundedRectangle(cornerRadius: 14))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(b.name).font(Theme.display(17)).foregroundStyle(Theme.cream)
                                Text("\(b.country) · since \(String(b.founded))").font(Theme.label(12)).foregroundStyle(Theme.muted)
                            }
                            Spacer()
                            Text("\(Catalog.shared.perfumes(brand: b.id).count)").font(Theme.label(13, .bold)).foregroundStyle(Theme.gold)
                        }
                        .padding(12)
                        .card(18)
                    }
                    .buttonStyle(PressableStyle(scale: 0.98))
                }
            }
            .padding(20)
            TabBarSpacer()
        }
        .searchable(text: $query, prompt: "Search houses")
        .background(AmbientBackground())
        .navigationTitle("Houses")
    }
}

struct BrandDetailView: View {
    let brandId: String
    var body: some View {
        if let b = Catalog.shared.brand(brandId) {
            let list = Catalog.shared.perfumes(brand: b.id)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(b.name).font(Theme.label(13, .semibold)).foregroundStyle(Theme.gold)
                        Text(b.name).font(Theme.display(40)).foregroundStyle(Theme.cream)
                        HStack(spacing: 6) {
                            Pill(text: b.country, symbol: "globe", color: Theme.cream)
                            Pill(text: "Founded \(String(b.founded))", symbol: "calendar", color: Theme.cream)
                        }
                        Text(b.summary).font(.system(size: 16, design: .default)).foregroundStyle(Theme.cream.opacity(0.85))
                        NavigationLink(value: Route.liveHouse(b.name)) {
                            Label("See every \(b.name) perfume", systemImage: "globe")
                                .font(Theme.label(14, .semibold))
                                .padding(.horizontal, 14).padding(.vertical, 9)
                                .foregroundStyle(Theme.ink)
                                .background(Theme.accent, in: Capsule())
                        }
                        .buttonStyle(PressableStyle())
                    }
                    .padding(.horizontal, 20)
                    .appearIn()

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(Array(list.enumerated()), id: \.element.id) { i, p in
                            GeometryReader { geo in PerfumeCard(perfume: p, width: geo.size.width) }
                                .aspectRatio(0.62, contentMode: .fit)
                                .appearIn(Double(i) * 0.05)
                        }
                    }
                    .padding(.horizontal, 20)
                    TabBarSpacer()
                }
                .padding(.top, 12)
            }
            .background(AmbientBackground(colors: list.first.map(Theme.gradient(for:)) ?? [Theme.gold]))
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// MARK: - Perfumers

struct PerfumersView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                ForEach(Catalog.shared.perfumers.sorted { $0.name < $1.name }) { PerfumerRow(perfumer: $0) }
            }
            .padding(20)
            TabBarSpacer()
        }
        .background(AmbientBackground())
        .navigationTitle("Perfumers")
    }
}

struct PerfumerDetailView: View {
    let perfumerId: String
    var body: some View {
        if let pf = Catalog.shared.perfumer(perfumerId) {
            let list = Catalog.shared.perfumes(perfumer: pf.id)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 10) {
                        Image(systemName: "person.crop.circle.fill").font(.system(size: 64)).foregroundStyle(Theme.accent)
                        Text(pf.name).font(Theme.display(36)).foregroundStyle(Theme.cream)
                        Text(pf.summary).font(.system(size: 16, design: .default)).foregroundStyle(Theme.cream.opacity(0.85))
                    }
                    .padding(.horizontal, 20)
                    .appearIn()
                    SectionHeader(title: "Creations", subtitle: "\(list.count) in Aurae")
                    VStack(spacing: 10) { ForEach(list) { PerfumeRow(perfume: $0) } }
                        .padding(.horizontal, 20)
                    TabBarSpacer()
                }
            }
            .background(AmbientBackground())
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
