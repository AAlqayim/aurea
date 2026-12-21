import SwiftUI

// MARK: - Loader shared by every perfume page

@MainActor
@Observable
final class CommunityModel {
    enum State<T> { case idle, loading, ready(T), missing, failed(String) }

    var links: CommunityLinksFound?
    var fragrantica: State<FragranticaData> = .idle
    var parfumo: State<ParfumoData> = .idle

    var notes: (top: [String], heart: [String], base: [String])? {
        if case .ready(let f) = fragrantica, !(f.top + f.heart + f.base).isEmpty { return (f.top, f.heart, f.base) }
        if case .ready(let p) = parfumo, !(p.top + p.heart + p.base).isEmpty { return (p.top, p.heart, p.base) }
        return nil
    }
    var year: Int? {
        if case .ready(let f) = fragrantica, let y = f.year { return y }
        if case .ready(let p) = parfumo { return p.year }
        return nil
    }
    var photo: URL? {
        if case .ready(let f) = fragrantica, let p = f.photo { return URL(string: p) }
        if let f = links?.fragrantica, let id = WebPerfume(fragranticaURL: f)?.fragranticaID {
            return URL(string: "https://fimgs.net/mdimg/perfume-thumbs/375x500.\(id).jpg")
        }
        return nil
    }
    var accordNames: [String] {
        if case .ready(let f) = fragrantica, !f.accords.isEmpty { return f.accords.map(\.name) }
        if case .ready(let p) = parfumo { return p.accords }
        return []
    }

    private var started = false

    func load(name: String, house: String, known: CommunityLinksFound? = nil) async {
        guard !started else { return }
        started = true
        fragrantica = .loading
        parfumo = .loading
        var l = known ?? CommunityLinksFound()
        if l.fragrantica == nil || l.parfumo == nil {
            let found = await CommunityService.shared.links(name: name, house: house)
            l.fragrantica = l.fragrantica ?? found.fragrantica
            l.parfumo = l.parfumo ?? found.parfumo
        }
        withAnimation(Theme.spring) { links = l }
        async let f: Void = loadFragrantica(l.fragrantica)
        async let p: Void = loadParfumo(l.parfumo)
        _ = await (f, p)
    }

    func retry(name: String, house: String) async {
        started = false
        await load(name: name, house: house, known: links)
    }

    private func loadFragrantica(_ url: String?) async {
        guard let url else { withAnimation(Theme.spring) { fragrantica = .missing }; return }
        do {
            let d = try await withTimeout(30) { try await CommunityService.shared.fragrantica(url) }
            withAnimation(Theme.spring) { fragrantica = .ready(d) }
        } catch {
            withAnimation(Theme.spring) { fragrantica = .failed(error.localizedDescription) }
        }
    }

    private func loadParfumo(_ url: String?) async {
        guard let url else { withAnimation(Theme.spring) { parfumo = .missing }; return }
        do {
            let d = try await withTimeout(30) { try await CommunityService.shared.parfumo(url) }
            withAnimation(Theme.spring) { parfumo = .ready(d) }
        } catch {
            withAnimation(Theme.spring) { parfumo = .failed(error.localizedDescription) }
        }
    }
}

func withTimeout<T: Sendable>(_ seconds: Double, _ work: @escaping @Sendable () async throws -> T) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { g in
        g.addTask { try await work() }
        g.addTask {
            try await Task.sleep(for: .seconds(seconds))
            throw CommunityError.timeout
        }
        let r = try await g.next()!
        g.cancelAll()
        return r
    }
}

// MARK: - Panel

/// Real-bottle reference plus the Fragrantica and Parfumo verdicts, side by side.
struct CommunityPanel: View {
    let name: String
    let house: String
    let model: CommunityModel
    @State private var open: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            if let photo = model.photo {
                RealBottle(url: photo, source: model.links?.fragrantica) { open = $0 }
                    .transition(.opacity)
            }
            VStack(alignment: .leading, spacing: 16) {
                SectionTitle("Community verdict", caption: "What thousands of wearers think")
                fragranticaBlock
                Divider().overlay(Theme.line)
                parfumoBlock
            }
        }
        .padding(.horizontal, 20)
        .inAppBrowser($open)
    }

    @ViewBuilder
    private var fragranticaBlock: some View {
        SourceBlock(title: "Fragrantica", link: model.links?.fragrantica.flatMap(URL.init(string:)), onOpen: { open = $0 }) {
            switch model.fragrantica {
            case .idle, .loading: SkeletonRows(count: 3)
            case .missing: SourceNote(text: "Not listed on Fragrantica.")
            case .failed(let m): SourceNote(text: m, retry: { Task { await model.retry(name: name, house: house) } })
            case .ready(let f): FragranticaFigures(data: f)
            }
        }
    }

    @ViewBuilder
    private var parfumoBlock: some View {
        SourceBlock(title: "Parfumo", link: model.links?.parfumo.flatMap(URL.init(string:)), onOpen: { open = $0 }) {
            switch model.parfumo {
            case .idle, .loading: SkeletonRows(count: 4)
            case .missing: SourceNote(text: "Not listed on Parfumo.")
            case .failed(let m): SourceNote(text: m, retry: { Task { await model.retry(name: name, house: house) } })
            case .ready(let p): ParfumoFigures(data: p)
            }
        }
    }
}

struct SectionTitle: View {
    let title: String
    var caption: String?
    init(_ title: String, caption: String? = nil) { self.title = title; self.caption = caption }
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(Theme.display(24)).foregroundStyle(Theme.cream)
            if let caption { Text(caption).font(Theme.label(13)).foregroundStyle(Theme.muted) }
        }
    }
}

private struct SourceBlock<Content: View>: View {
    let title: String
    let link: URL?
    let onOpen: (URL) -> Void
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title.uppercased()).font(Theme.eyebrow).tracking(1.8).foregroundStyle(Theme.muted)
                Spacer()
                if let link {
                    Button { onOpen(link) } label: {
                        HStack(spacing: 4) {
                            Text("Full page")
                            Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .semibold))
                        }
                        .font(Theme.label(12, .medium)).foregroundStyle(Theme.gold)
                    }
                }
            }
            content
        }
    }
}

private struct SourceNote: View {
    let text: String
    var retry: (() -> Void)?
    var body: some View {
        HStack {
            Text(text).font(Theme.label(13)).foregroundStyle(Theme.muted)
            Spacer()
            if let retry {
                Button("Retry", action: retry).font(Theme.label(13, .medium)).foregroundStyle(Theme.gold)
            }
        }
    }
}

struct SkeletonRows: View {
    var count = 3
    @State private var pulse = false
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(0..<count, id: \.self) { i in
                RoundedRectangle(cornerRadius: 3).fill(Theme.surfaceHigh)
                    .frame(width: CGFloat(240 - i * 36), height: i == 0 ? 22 : 10)
            }
        }
        .opacity(pulse ? 0.45 : 1)
        .animation(.easeInOut(duration: 0.9).repeatForever(), value: pulse)
        .onAppear { pulse = true }
    }
}

private struct FragranticaFigures: View {
    let data: FragranticaData
    @State private var shown = false
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let r = data.rating {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(String(format: "%.2f", r))
                        .font(Theme.display(44)).foregroundStyle(Theme.cream)
                        .contentTransition(.numericText(value: shown ? r : 0))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("out of 5 · \(StatsWords.verdict5(r))").font(Theme.label(13, .medium)).foregroundStyle(Theme.cream.opacity(0.85))
                        if let v = data.votes { Text("\(v.formatted()) votes").font(Theme.label(12)).foregroundStyle(Theme.muted) }
                    }
                }
                Meter(fraction: shown ? r / 5 : 0)
            }
            if !data.accords.isEmpty {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(Array(data.accords.prefix(6).enumerated()), id: \.offset) { i, a in
                        AccordLine(name: a.name, fraction: shown ? a.strength / 100 : 0, delay: Double(i) * 0.05)
                    }
                }
            }
        }
        .onAppear { withAnimation(.smooth(duration: 0.9)) { shown = true } }
    }
}

private struct ParfumoFigures: View {
    let data: ParfumoData
    @State private var shown = false
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let o = data.overall {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(String(format: "%.1f", o.value)).font(Theme.display(44)).foregroundStyle(Theme.cream)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("out of 10 · \(StatsWords.verdict10(o.value))").font(Theme.label(13, .medium)).foregroundStyle(Theme.cream.opacity(0.85))
                        if let v = o.votes { Text("\(v.formatted()) ratings").font(Theme.label(12)).foregroundStyle(Theme.muted) }
                    }
                }
            }
            if let rank = data.ranking {
                Label(rank, systemImage: "rosette").font(Theme.label(12, .medium)).foregroundStyle(Theme.gold)
            }
            ForEach(Array(data.scores.filter { $0.label != "Scent" }.enumerated()), id: \.offset) { i, s in
                HStack(spacing: 12) {
                    Text(s.label).font(Theme.label(13)).foregroundStyle(Theme.cream.opacity(0.85))
                        .frame(width: 112, alignment: .leading)
                    Meter(fraction: shown ? s.value / 10 : 0)
                        .animation(.smooth(duration: 0.9).delay(Double(i) * 0.06), value: shown)
                    Text(String(format: "%.1f", s.value)).font(Theme.mono(13)).foregroundStyle(Theme.cream)
                        .frame(width: 30, alignment: .trailing)
                }
            }
        }
        .onAppear { shown = true }
    }
}

enum StatsWords {
    static func verdict5(_ r: Double) -> String {
        switch r { case 4.3...: "widely loved"; case 4.0..<4.3: "very well liked"; case 3.6..<4.0: "liked"; case 3.0..<3.6: "divisive"; default: "polarising" }
    }
    static func verdict10(_ r: Double) -> String {
        switch r { case 8.5...: "exceptional"; case 7.8..<8.5: "very good"; case 7.0..<7.8: "good"; case 6.0..<7.0: "mixed"; default: "weak" }
    }
}

/// Thin, precise meter (no glow) used for every score in the app.
struct Meter: View {
    let fraction: Double
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.surfaceHigh)
                Capsule().fill(Theme.gold).frame(width: g.size.width * max(0, min(1, fraction)))
            }
        }
        .frame(height: 4)
    }
}

struct AccordLine: View {
    let name: String
    let fraction: Double
    var delay: Double = 0
    var body: some View {
        HStack(spacing: 12) {
            Circle().fill(Theme.color(forAccord: name.capitalized)).frame(width: 8, height: 8)
            Text(name.lowercased()).font(Theme.label(13)).foregroundStyle(Theme.cream.opacity(0.9))
                .frame(width: 104, alignment: .leading)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.surfaceHigh)
                    Capsule().fill(Theme.color(forAccord: name.capitalized).opacity(0.9))
                        .frame(width: g.size.width * max(0, min(1, fraction)))
                        .animation(.smooth(duration: 0.9).delay(delay), value: fraction)
                }
            }
            .frame(height: 4)
        }
    }
}

/// Fragrantica's bottle photo, shown as a credited reference of what the real bottle looks like.
struct RealBottle: View {
    let url: URL
    let source: String?
    let onOpen: (URL) -> Void
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("The real bottle")
            Button {
                withAnimation(.smooth(duration: 0.45)) { expanded.toggle() }
            } label: {
                HStack(alignment: .center, spacing: 16) {
                    AsyncImage(url: url, transaction: Transaction(animation: .smooth)) { phase in
                        switch phase {
                        case .success(let img):
                            img.resizable().scaledToFit()
                                .transition(.opacity)
                        case .failure:
                            Image(systemName: "photo").font(.system(size: 22)).foregroundStyle(Theme.muted)
                        default:
                            ProgressView().tint(Theme.muted)
                        }
                    }
                    .frame(width: expanded ? 220 : 110, height: expanded ? 290 : 146)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    if !expanded {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Product photo for reference.").font(Theme.label(13)).foregroundStyle(Theme.cream.opacity(0.85))
                            Text("Tap to enlarge").font(Theme.label(12)).foregroundStyle(Theme.muted)
                        }
                        .transition(.opacity)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: expanded ? .center : .leading)
            }
            .buttonStyle(.plain)
            HStack(spacing: 4) {
                Text("Photo: Fragrantica")
                if let s = source, let u = URL(string: s) {
                    Text("·")
                    Button("View source") { onOpen(u) }.foregroundStyle(Theme.gold)
                }
            }
            .font(Theme.label(11)).foregroundStyle(Theme.muted)
        }
    }
}

// MARK: - A perfume that exists only on the web (Fragrantica / Parfumo)

struct WebPerfumeView: View {
    let perfume: WebPerfume
    @Environment(UserStore.self) private var store
    @State private var model = CommunityModel()

    private var liquid: [Color] {
        let a = model.accordNames.prefix(3).map { Theme.color(forAccord: $0.capitalized) }
        return a.isEmpty ? [Theme.gold, Theme.copper] : a
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                FlaconView(seed: perfume.id.stableSeed, liquid: liquid, title: perfume.name, subtitle: perfume.house, interactive: true)
                    .frame(height: 300)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                    .animation(.smooth(duration: 0.8), value: liquid.count)

                VStack(alignment: .leading, spacing: 14) {
                    NavigationLink(value: Route.liveHouse(perfume.house)) {
                        HStack(spacing: 6) {
                            Text(perfume.house.uppercased()).font(Theme.eyebrow).tracking(2)
                            Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
                        }
                        .foregroundStyle(Theme.gold)
                    }
                    Text(perfume.name).font(Theme.display(38)).foregroundStyle(Theme.cream)
                    if let y = model.year {
                        Text(String(y)).font(Theme.label(14)).foregroundStyle(Theme.muted).transition(.opacity)
                    }
                    ShelfButtons(perfumeId: perfume.asRemote.id)
                    LikeRating(perfumeId: perfume.asRemote.id)
                }
                .padding(.horizontal, 20)

                if let n = model.notes {
                    VStack(alignment: .leading, spacing: 16) {
                        SectionTitle("Notes")
                        LivePyramid(pyramid: ScentoPerfume.Pyramid(top: n.top, heart: n.heart, base: n.base), signature: [])
                    }
                    .padding(.horizontal, 20)
                    .transition(.opacity)
                }

                CommunityPanel(name: perfume.name, house: perfume.house, model: model)
                TabBarSpacer()
            }
        }
        .scrollIndicators(.hidden)
        .background(AmbientBackground(colors: liquid))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            store.register(perfume.asRemote)
            await model.load(name: perfume.name, house: perfume.house,
                             known: CommunityLinksFound(fragrantica: perfume.fragrantica, parfumo: perfume.parfumo))
        }
    }
}
