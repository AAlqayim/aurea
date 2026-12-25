import SwiftUI

/// Sample data for automated screenshots only. Turned on by a launch argument in debug builds; never active in the app you install.
enum Demo {
    #if DEBUG
    static let args = ProcessInfo.processInfo.arguments
    #else
    static let args: [String] = []
    #endif
    static let isOn = args.contains("-demo")
    static let insights = value("-screen") == "insights"
    static var screen: String? { value("-screen") }
    static var query: String? { value("-query") }

    private static func value(_ k: String) -> String? {
        args.firstIndex(of: k).flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil }
    }

    /// Timings for the automated check, written where the test machine can read them.
    static func log(_ s: String) {
        guard isOn else { return }
        let u = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("timing.txt")
        let line = String(format: "%.1f ", ProcessInfo.processInfo.systemUptime) + s + "\n"
        if let h = try? FileHandle(forWritingTo: u) { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() } else { try? Data(line.utf8).write(to: u) }
    }

    static let web = WebPerfume(name: "Wild Rush", house: "Initio Parfums Prives")

    @MainActor static func seed(_ store: UserStore) {
        guard isOn else { return }
        let ids = Catalog.shared.perfumes.map(\.id)
        func id(_ s: String) -> String? { ids.first { $0.hasSuffix(s) } ?? ids.first { $0.contains(s) } }
        for (s, stars) in [("oud-wood", 5), ("tobacco-vanille", 4.5), ("baccarat-rouge-540", 3.5), ("acqua-di-gi", 4), ("khamrah", 4), ("sauvage", 2), ("terre-d-hermes", 0)] {
            guard let i = id(s) else { continue }
            store.toggle(.have, i)
            if stars > 0 { store.setRating(stars, i) }
        }
        store.register(web.asRemote)
        store.toggle(.have, web.asRemote.id)
        store.toggle(.want, id("layton") ?? "")
        var f = ScentFacts(name: web.name, house: web.house)
        f.accords = [("sweet", 100), ("fruity", 91), ("lavender", 82), ("caramel", 73), ("woody", 64)].map { Weighted(name: $0.0, strength: Double($0.1)) }
        f.top = ["Red Berries", "Bergamot"]; f.heart = ["Lavender", "Caramel"]; f.base = ["Vanilla", "Patchouli", "Sandalwood"]
        f.fragrantica = 4.19; f.parfumo = 7.6; f.longevity = 7.5; f.sillage = 7.1; f.year = 2023
        FactsStore.shared.set(f, for: web.asRemote.id)
        for s in ["oud-wood", "khamrah"] { if let i = id(s) { store.toggleCompare(i); store.viewed(i) } }
        store.toggleCompare(web.asRemote.id)
        store.viewed(web.asRemote.id)
        if let i = id("khamrah") { store.toggleWoreToday(i) }
    }

    @MainActor static var route: Route? {
        switch screen {
        case "note": Catalog.shared.notes.first { $0.name == "Blackcurrant" }.map { .note($0.id) }
        case "layering": .layering
        case "compare": .compare
        case "top": .top
        case "web": .web(web)
        case "khamrah": .live(RemoteRef(slug: "Khamrah", name: "Khamrah", house: "Lattafa Perfumes", family: ""))
        case "sauvage": .live(RemoteRef(slug: "Sauvage", name: "Sauvage", house: "Dior", family: ""))
        case "live": .live(RemoteRef(slug: "Naxos", name: "Naxos", house: "Xerjoff", family: ""))
        case let s? where s.hasPrefix("p:"): Catalog.shared.perfumes.first { $0.id.contains(s.dropFirst(2)) }.map { .perfume($0.id) }
        case "perfume": Catalog.shared.perfumes.first { $0.id.hasSuffix("layton") }.map { .perfume($0.id) }
        default: nil
        }
    }
    static var tab: Tab? {
        switch screen { case "shelf", "insights": .collection; case "search", "scan": .search; case "more": .more; case "notes": .notes; default: nil }
    }
}
