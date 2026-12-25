import SwiftUI

/// Other names the same material goes by, because databases file them separately.
enum NoteNames {
    private static let groups: [[String]] = [
        ["Blackcurrant", "Black Currant", "Cassis", "Blackcurrant Bud"], ["Oud", "Agarwood", "Agarwood (Oud)"], ["Olibanum", "Frankincense"], ["Orange Blossom", "Orange Flower"],
        ["Lily of the Valley", "Lily-of-the-Valley", "Muguet"], ["Cedar", "Cedarwood", "Virginia Cedar", "Atlas Cedar"], ["Sandalwood", "Australian Sandalwood", "Mysore Sandalwood"],
        ["Patchouli", "Patchouli Leaf"], ["Vetiver", "Haitian Vetiver", "Java Vetiver"], ["Rose", "Damask Rose", "May Rose", "Bulgarian Rose"], ["Turkish Rose", "Damask Rose"],
        ["Vanilla", "Bourbon Vanilla", "Vanilla Absolute", "Madagascar Vanilla"], ["Tonka Bean", "Tonka"], ["Musk", "White Musk", "Musks"], ["White Musk", "Musk"], ["Mandarin Orange", "Mandarin", "Tangerine"],
        ["Orange", "Sweet Orange", "Blood Orange"], ["Lemon", "Sicilian Lemon", "Amalfi Lemon"], ["Bergamot", "Calabrian Bergamot"], ["Calabrian Bergamot", "Bergamot"], ["Cacao", "Cocoa", "Dark Chocolate"],
        ["Jasmine", "Jasmine Sambac"], ["Iris", "Orris", "Orris Root"], ["Orris Root", "Orris", "Iris"], ["Oakmoss", "Oak Moss", "Moss"], ["Amber", "Ambergris"], ["Labdanum", "Cistus", "Rockrose"],
        ["Sea Notes", "Marine Notes", "Sea Water"], ["Sea Salt", "Salt"], ["Pink Pepper", "Pink Peppercorn"], ["Black Pepper", "Pepper"], ["Red Berries", "Red Fruits", "Raspberry"], ["Birch", "Birch Tar"],
        ["Guaiac Wood", "Guaiacwood", "Gaiac Wood"], ["Tobacco", "Tobacco Leaf"], ["Tobacco Leaf", "Tobacco"], ["Mint", "Peppermint", "Spearmint"], ["Coconut", "Coconut Milk"], ["Woody Notes", "Woods"],
        ["Leather", "Suede"], ["Ylang-Ylang", "Ylang Ylang"], ["Ambroxan", "Ambrox"], ["Incense", "Frankincense"], ["Green Tea", "Tea"], ["Black Tea", "Tea"], ["Rum", "Dark Rum"], ["Cognac", "Whiskey"],
    ].map { $0.filter { $0 != "Ambergris" } }
    static func all(_ name: String) -> [String] {
        groups.first { $0.first?.caseInsensitiveCompare(name) == .orderedSame } ?? groups.first { $0.contains { $0.caseInsensitiveCompare(name) == .orderedSame } }.map { [name] + $0.filter { $0.caseInsensitiveCompare(name) != .orderedSame } } ?? [name]
    }
}

extension CommunityService {
    /// Perfumes Fragrantica shows on its page for a note: names and links only.
    func notePerfumes(_ names: [String]) async -> [WebPerfume] {
        guard let first = names.first else { return [] }
        let key = "note1|" + Normal.words(first)
        if let c = CommunityCache.get(key, [WebPerfume].self), !c.isEmpty { return c }
        var pages = CommunityCache.get("note-pages", [String: String].self, maxAge: CommunityCache.addressAge) ?? [:]
        if pages.isEmpty, let u = URL(string: "https://www.fragrantica.com/notes/"), let html = try? await html(u, side: true) {
            for m in html.matches(of: /\/notes\/([A-Za-z0-9_\-%.']+?)-(\d+)\.html/) {
                let k = Normal.words((String(m.1).removingPercentEncoding ?? String(m.1)))
                if pages[k] == nil { pages[k] = "https://www.fragrantica.com" + String(m.0) }
            }
            if pages.count > 50 { CommunityCache.set("note-pages", pages) }
        }
        var out: [WebPerfume] = [], seen = Set<String>()
        for n in names.prefix(3) {
            guard let p = pages[Normal.words(n)], let u = URL(string: p), let html = try? await html(u, side: true) else { continue }
            for m in html.matches(of: /(?:https?:\/\/www\.fragrantica\.com)?(\/perfume\/[A-Za-z0-9_\-%.]+\/[A-Za-z0-9_\-%.]+-\d+\.html)/) {
                if let w = WebPerfume(fragranticaURL: "https://www.fragrantica.com" + String(m.1)), seen.insert(w.id).inserted { out.append(w) }
            }
        }
        if !out.isEmpty { CommunityCache.set(key, out) }
        return out
    }
}

/// Every perfume Aurae can find with a note, from all its sources in one list.
struct NotePerfumes: View {
    let name: String
    var own: [Perfume] = []

    private struct Row: Identifiable { let id: String; let ref: RemoteRef; let route: Route; let tier: String?; var own: Perfume? = nil }
    @State private var scento: [ScentoRef] = []
    @State private var next: [String: String] = [:]
    @State private var web: [WebPerfume] = []
    @State private var tier = "any"
    @State private var loading = true
    @State private var more = false
    @State private var webDone = false
    @State private var shown = 40
    @State private var failed = false
    @State private var started: String?

    private var noteId: String? { Catalog.shared.notes.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.id }

    private var rows: [Row] {
        var out: [Row] = [], seen = Set<String>()
        func add(_ key: String, _ r: @autoclosure () -> Row) { if seen.insert(key).inserted { out.append(r()) } }
        for p in own {
            let t = noteId.map { id in p.top.contains(id) ? "top" : p.heart.contains(id) ? "heart" : "base" }
            guard tier == "any" || t == tier else { continue }
            let h = Catalog.shared.brandName(p)
            add(Normal.key(p.name, h), Row(id: p.id, ref: RemoteRef(slug: "", name: p.name, house: h, family: p.accords.first?.name ?? ""), route: .perfume(p.id), tier: t, own: p))
        }
        for s in scento {
            add(Normal.key(s.name, s.house ?? ""), Row(id: "s" + s.id, ref: s.asRemote, route: .live(s.asRemote), tier: s.tier_hits?.values.first?.lowercased() ?? (tier == "any" ? nil : tier)))
        }
        if tier == "any" { for w in web { add(w.id, Row(id: "w" + w.id, ref: w.asRemote, route: .web(w), tier: nil)) } }
        return out
    }

    var body: some View {
        let all = rows
        VStack(alignment: .leading, spacing: 16) {
            SectionHeader(title: "Perfumes with \(name)", subtitle: subtitle(all.count))
            HStack(spacing: 8) {
                ForEach([("any", "All"), ("top", "Top note"), ("heart", "Heart"), ("base", "Base")], id: \.0) { t in
                    Button { withAnimation(Theme.spring) { tier = t.0; shown = 40 } } label: { Pill(text: t.1, color: Theme.gold, filled: tier == t.0) }
                        .buttonStyle(PressableStyle())
                        .accessibilityAddTraits(tier == t.0 ? .isSelected : [])
                }
            }
            .padding(.horizontal, 20)
            VStack(spacing: 10) {
                ForEach(all.prefix(shown)) { r in
                    let n = tier == "any" ? r.tier.map { "\($0.capitalized) note" } : nil
                    if let p = r.own { PerfumeRow(perfume: p, trailing: n) } else { BottleRow(ref: r.ref, route: r.route, note: n) }
                }
                if loading || more || (!webDone && tier == "any") {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small).tint(Theme.muted)
                        Text(all.isEmpty ? "Finding perfumes\u{2026}" : "Finding more\u{2026}").font(Theme.label(13)).foregroundStyle(Theme.muted)
                    }
                    .padding(.vertical, 12)
                }
                if !loading, !more, all.count > shown || !next.isEmpty {
                    Button("Show more") { Task { await showMore(all.count) } }
                        .font(Theme.label(15, .medium)).foregroundStyle(Theme.cream)
                        .frame(maxWidth: .infinity).padding(.vertical, 14)
                        .background(Theme.surfaceHigh, in: Capsule())
                }
                if all.isEmpty, !loading, webDone || tier != "any" {
                    if failed { ErrorCard(message: "Couldn't reach the perfume databases.") { Task { started = nil; await load() } } }
                    else { Text("None listed yet.").font(Theme.label(14)).foregroundStyle(Theme.muted) }
                }
            }
            .padding(.horizontal, 20)
            if !scento.isEmpty { ScentoCredit() }
        }
        .task(id: tier) { await load() }
        .task {
            let found = await CommunityService.shared.notePerfumes(NoteNames.all(name))
            Demo.log("note \(name) fragrantica \(found.count)")
            withAnimation(Theme.spring) { web = found; webDone = true }
        }
    }

    private func subtitle(_ n: Int) -> String {
        guard n > 0 else { return "Aurae, Scento and Fragrantica" }
        return "\(n)\(next.isEmpty && !loading ? "" : "+") found in Aurae, Scento and Fragrantica"
    }

    private func load() async {
        guard started != tier else { return }
        started = tier
        let t = tier
        loading = true; failed = false; scento = []; next = [:]
        await fetch(NoteNames.all(name).map { ($0, nil) }, tier: t)
        if !Task.isCancelled { loading = false }
        Demo.log("note \(name) scento \(scento.count) more \(next.count)")
    }

    private func fetch(_ jobs: [(String, String?)], tier t: String) async {
        var bad = 0
        await withTaskGroup(of: (String, Folio<ScentoMatch>?).self) { g in
            for (n, token) in jobs { g.addTask { (n, try? await ScentoAPI.shared.match(materials: [n], tier: t, continuation: token)) } }
            for await (n, r) in g {
                guard t == tier, !Task.isCancelled else { continue }
                guard let r else { bad += 1; next[n] = nil; continue }
                withAnimation(.smooth) { scento += r.detail.perfumes ?? [] }
                next[n] = r.continuation
            }
        }
        if bad == jobs.count, t == tier { failed = true }
    }

    private func showMore(_ have: Int) async {
        shown += 40
        guard have < shown, !next.isEmpty else { return }
        more = true
        var rounds = 0
        while rows.count < shown, !next.isEmpty, rounds < 4 { rounds += 1; await fetch(next.map { ($0.key, $0.value) }, tier: tier) }
        more = false
    }
}

/// One perfume in a list, with its bottle, whichever source it came from.
struct BottleRow: View {
    let ref: RemoteRef
    let route: Route
    var note: String?
    var body: some View {
        let c = PaletteStore.get(ref.name, ref.house)?.color ?? (ref.family.isEmpty ? Theme.copper : Theme.color(forScentoFamily: ref.family))
        NavigationLink(value: route) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(LinearGradient(colors: [c.opacity(0.34), c.opacity(0.14)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    LiveBottle(name: ref.name, house: ref.house, family: ref.family, animated: false).frame(height: 54)
                }
                .frame(width: 58, height: 66)
                VStack(alignment: .leading, spacing: 3) {
                    Text(ref.name).font(Theme.display(17)).foregroundStyle(Theme.cream).lineLimit(1)
                    Text([ref.house, ref.family].filter { !$0.isEmpty }.joined(separator: " · ")).font(Theme.label(13)).foregroundStyle(Theme.muted).lineLimit(1)
                    if let note { Text(note).font(Theme.label(12)).foregroundStyle(Theme.gold).lineLimit(2) }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.muted)
            }
            .padding(10)
            .card(18)
        }
        .buttonStyle(PressableStyle(scale: 0.98))
    }
}
