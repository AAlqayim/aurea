import SwiftUI
import ImageIO

// MARK: - Loader shared by every perfume page

@MainActor
@Observable
final class CommunityModel {
    enum State<T> { case idle, loading, ready(T), missing, failed(String) }

    var links: CommunityLinksFound?
    /// Dominant colour of the real bottle photo, used to tint Aurae's own bottle artwork.
    var bottleTint: Color?
    var votesLoading = false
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
        if case .ready(let f) = fragrantica, let p = f.photo, !p.contains("/o.") { return URL(string: p) }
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
            async let tint: Void = loadTint()
            if !d.hasPerformance {
                votesLoading = true
                let full = await CommunityService.shared.fragranticaVotes(d)
                votesLoading = false
                withAnimation(.smooth(duration: 0.5)) { fragrantica = .ready(full) }
            }
            await tint
        } catch {
            withAnimation(Theme.spring) { fragrantica = .failed(error.localizedDescription) }
        }
    }

    private func loadTint() async {
        guard bottleTint == nil, let u = photo, let (data, _) = try? await URLSession.shared.data(from: u),
              let c = BottleTint.dominant(data) else { return }
        withAnimation(.smooth(duration: 1.0)) { bottleTint = c }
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
            case .ready(let f):
                FragranticaFigures(data: f)
                WearerVotes(data: f, loading: model.votesLoading)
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
                    CountUp(value: shown ? r : 0, format: "%.2f")
                        .font(Theme.display(44)).foregroundStyle(Theme.cream)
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
                    CountUp(value: shown ? o.value : 0, format: "%.1f").font(Theme.display(44)).foregroundStyle(Theme.cream)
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
        .onAppear { withAnimation(.smooth(duration: 1.1)) { shown = true } }
    }
}

/// A number that counts up smoothly when its value animates.
struct CountUp: View, Animatable {
    var value: Double
    let format: String
    var animatableData: Double {
        get { value }
        set { value = newValue }
    }
    var body: some View {
        Text(String(format: format, value)).monospacedDigit()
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
    @State private var viewer = false
    @State private var loaded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle("The real bottle", caption: "Product photo for reference")
            Button { viewer = true } label: {
                ZStack {
                    // Soft studio backdrop so a white product shot sits naturally in a dark app.
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(RadialGradient(colors: [Color(white: 0.98), Color(white: 0.88)], center: .center, startRadius: 10, endRadius: 260))
                    AsyncImage(url: url, transaction: Transaction(animation: .smooth(duration: 0.5))) { phase in
                        switch phase {
                        case .success(let img):
                            img.resizable().scaledToFit()
                                .padding(.vertical, 18)
                                .shadow(color: .black.opacity(0.18), radius: 12, y: 10)
                                .onAppear { loaded = true }
                                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                        case .failure:
                            Label("Photo unavailable", systemImage: "photo").font(Theme.label(13)).foregroundStyle(.gray)
                        default:
                            ProgressView().tint(.gray)
                        }
                    }
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.black.opacity(0.55))
                                .padding(8)
                                .background(.white.opacity(0.7), in: Circle())
                                .opacity(loaded ? 1 : 0)
                        }
                    }
                    .padding(10)
                }
                .frame(height: 300)
            }
            .buttonStyle(PressableStyle(scale: 0.985))
            HStack(spacing: 4) {
                Text("Photo: Fragrantica")
                if let s = source, let u = URL(string: s) {
                    Text("\u{00B7}")
                    Button("View source") { onOpen(u) }.foregroundStyle(Theme.gold)
                }
            }
            .font(Theme.label(11)).foregroundStyle(Theme.muted)
        }
        .fullScreenCover(isPresented: $viewer) { PhotoViewer(url: url) }
    }
}

/// Full-screen photo with pinch-to-zoom, double-tap zoom and swipe-down to close.
struct PhotoViewer: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var drag: CGSize = .zero

    var body: some View {
        ZStack {
            Color(white: 0.96).ignoresSafeArea()
                .opacity(1 - min(0.6, Double(abs(drag.height)) / 400.0))
            AsyncImage(url: url) { phase in
                if let img = phase.image {
                    img.resizable().scaledToFit()
                } else {
                    ProgressView().tint(.gray)
                }
            }
            .scaleEffect(scale)
            .offset(x: offset.width + drag.width, y: offset.height + drag.height)
            .gesture(
                MagnifyGesture()
                    .onChanged { v in scale = max(1, min(4, lastScale * v.magnification)) }
                    .onEnded { _ in
                        lastScale = scale
                        if scale <= 1.01 { withAnimation(.smooth) { offset = .zero } }
                    }
                    .simultaneously(with:
                        DragGesture()
                            .onChanged { v in drag = v.translation }
                            .onEnded { v in
                                if scale <= 1.01 && abs(v.translation.height) > 120 {
                                    dismiss()
                                } else if scale > 1.01 {
                                    offset.width += v.translation.width
                                    offset.height += v.translation.height
                                }
                                withAnimation(.smooth) { drag = .zero }
                            }
                    )
            )
            .onTapGesture(count: 2) {
                withAnimation(.smooth(duration: 0.35)) {
                    if scale > 1 { scale = 1; lastScale = 1; offset = .zero } else { scale = 2.5; lastScale = 2.5 }
                }
            }
            VStack {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.black.opacity(0.7))
                            .frame(width: 36, height: 36)
                            .background(.black.opacity(0.06), in: Circle())
                    }
                }
                Spacer()
                Text("Photo: Fragrantica \u{00B7} pinch or double-tap to zoom")
                    .font(Theme.label(11)).foregroundStyle(.black.opacity(0.45))
            }
            .padding(20)
        }
        .statusBarHidden()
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
                FindSimilarButton(name: perfume.name, house: perfume.house)
                TabBarSpacer()
            }
        }
        .scrollIndicators(.hidden)
        .background(AmbientBackground(colors: liquid))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            store.register(perfume.asRemote)
            store.viewed(perfume.asRemote.id)
            await model.load(name: perfume.name, house: perfume.house,
                             known: CommunityLinksFound(fragrantica: perfume.fragrantica, parfumo: perfume.parfumo))
        }
    }
}

// MARK: - Wearer votes

private struct WearerVotes: View {
    let data: FragranticaData
    let loading: Bool
    @State private var shown = false

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            if !data.seasons.isEmpty { seasons }
            HStack(alignment: .top, spacing: 12) {
                if let l = data.longevitySummary { Stat(title: "Longevity", value: l, symbol: "hourglass") }
                if let s = data.sillageSummary { Stat(title: "Sillage", value: s, symbol: "wind") }
                if let a = data.audience { Stat(title: "Gender", value: a, symbol: "person.2") }
            }
            if !data.longevity.isEmpty { Distribution(title: "Longevity", votes: data.longevity, shown: shown) }
            if !data.sillage.isEmpty { Distribution(title: "Sillage", votes: data.sillage, shown: shown) }
            if !data.gender.isEmpty { Spectrum(title: "Gender", votes: data.gender, left: "Feminine", right: "Masculine", shown: shown) }
            if !data.value.isEmpty { Spectrum(title: "Price value", votes: data.value, left: "Overpriced", right: "Great value", shown: shown) }
            if loading && !data.hasPerformance {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small).tint(Theme.muted)
                    Text("Reading wearer votes…").font(Theme.label(12)).foregroundStyle(Theme.muted)
                }
                .transition(.opacity)
            }
        }
        .padding(.top, 6)
        .onAppear { withAnimation(.smooth(duration: 0.9).delay(0.1)) { shown = true } }
        .onChange(of: data.hasPerformance) { _, _ in
            shown = false
            withAnimation(.smooth(duration: 0.9).delay(0.05)) { shown = true }
        }
    }

    private var seasons: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("When people wear it").font(Theme.label(13, .medium)).foregroundStyle(Theme.cream.opacity(0.85))
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(Array(order.enumerated()), id: \.offset) { i, item in
                    let v = data.seasons.first { $0.name == item.0 }?.strength ?? 0
                    VStack(spacing: 7) {
                        Text("\(Int(v.rounded()))%").font(Theme.mono(11)).foregroundStyle(Theme.cream.opacity(v > 0 ? 0.9 : 0.3))
                        ZStack(alignment: .bottom) {
                            Capsule().fill(Theme.surfaceHigh).frame(width: 6, height: 64)
                            Capsule().fill(item.2)
                                .frame(width: 6, height: shown ? max(6, 64 * v / 100) : 6)
                                .animation(.smooth(duration: 0.8).delay(Double(i) * 0.05), value: shown)
                        }
                        Image(systemName: item.1).font(.system(size: 13, weight: .light)).foregroundStyle(Theme.cream.opacity(0.8))
                        Text(item.0 == "fall" ? "Autumn" : item.0.capitalized).font(Theme.label(10)).foregroundStyle(Theme.muted)
                    }
                    .frame(maxWidth: .infinity)
                    if i == 3 { Rectangle().fill(Theme.line).frame(width: 0.5, height: 100) }
                }
            }
        }
    }

    private var order: [(String, String, Color)] {
        [("winter", "snowflake", Color(red: 0.55, green: 0.70, blue: 0.85)),
         ("spring", "leaf", Color(red: 0.55, green: 0.75, blue: 0.50)),
         ("summer", "sun.max", Color(red: 0.90, green: 0.72, blue: 0.35)),
         ("fall", "wind", Color(red: 0.78, green: 0.50, blue: 0.32)),
         ("day", "sun.horizon", Theme.gold),
         ("night", "moon", Color(red: 0.55, green: 0.52, blue: 0.80))]
    }
}

private struct Stat: View {
    let title: String
    let value: String
    let symbol: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: symbol).font(Theme.label(11)).foregroundStyle(Theme.muted)
            Text(value).font(Theme.display(20)).foregroundStyle(Theme.cream)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.line, lineWidth: 0.5))
    }
}

/// Votes as one segmented bar with the winning option called out.
private struct Distribution: View {
    let title: String
    let votes: [Vote]
    let shown: Bool
    var body: some View {
        let total = max(1, votes.reduce(0) { $0 + $1.count })
        let top = votes.max { $0.count < $1.count }
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(Theme.label(13, .medium)).foregroundStyle(Theme.cream.opacity(0.85))
                Spacer()
                if let top { Text(top.label.capitalized).font(Theme.display(17)).foregroundStyle(Theme.cream) }
            }
            GeometryReader { g in
                HStack(spacing: 2) {
                    ForEach(Array(votes.enumerated()), id: \.offset) { i, v in
                        let f = Double(v.count) / Double(total)
                        Rectangle()
                            .fill(Theme.gold.opacity(0.25 + 0.75 * Double(i + 1) / Double(votes.count)))
                            .frame(width: shown ? max(2, (g.size.width - CGFloat(votes.count * 2)) * f) : 2)
                    }
                }
                .clipShape(Capsule())
            }
            .frame(height: 6)
            HStack {
                ForEach(Array(votes.enumerated()), id: \.offset) { _, v in
                    VStack(spacing: 1) {
                        Text("\(Int((Double(v.count) / Double(total) * 100).rounded()))%").font(Theme.mono(11))
                            .foregroundStyle(v.label == top?.label ? Theme.cream : Theme.muted)
                        Text(v.label).font(Theme.label(9)).foregroundStyle(Theme.muted).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

/// Two-ended scale (e.g. feminine ↔ masculine) with a marker at the vote-weighted position.
private struct Spectrum: View {
    let title: String
    let votes: [Vote]
    let left: String
    let right: String
    let shown: Bool
    var body: some View {
        let total = Double(max(1, votes.reduce(0) { $0 + $1.count }))
        let pos = votes.enumerated().reduce(0.0) { $0 + Double($1.offset) * Double($1.element.count) } / total / Double(max(1, votes.count - 1))
        let top = votes.max { $0.count < $1.count }
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(Theme.label(13, .medium)).foregroundStyle(Theme.cream.opacity(0.85))
                Spacer()
                if let top { Text(top.label.capitalized).font(Theme.display(17)).foregroundStyle(Theme.cream) }
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(LinearGradient(colors: [Theme.surfaceHigh, Theme.gold.opacity(0.35), Theme.surfaceHigh], startPoint: .leading, endPoint: .trailing))
                        .frame(height: 4)
                    Circle().fill(Theme.cream)
                        .frame(width: 12, height: 12)
                        .shadow(color: .black.opacity(0.4), radius: 3)
                        .offset(x: (g.size.width - 12) * (shown ? pos : 0.5))
                        .animation(.smooth(duration: 1.0), value: shown)
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 14)
            HStack {
                Text(left)
                Spacer()
                Text(right)
            }
            .font(Theme.label(10)).foregroundStyle(Theme.muted)
        }
    }
}

// MARK: - Bottle colour from the photo

enum BottleTint {
    /// Average colour of the photo's centre, skipping the white/grey background and pure blacks.
    static func dominant(_ data: Data) -> Color? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        let w = 24, h = 32
        var px = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        var r = 0.0, g = 0.0, b = 0.0, n = 0.0
        for y in 6..<(h - 4) {
            for x in 5..<(w - 5) {
                let i = (y * w + x) * 4
                let R = Double(px[i]) / 255, G = Double(px[i + 1]) / 255, B = Double(px[i + 2]) / 255
                let mx = max(R, G, B), mn = min(R, G, B)
                let sat = mx == 0 ? 0 : (mx - mn) / mx
                if mx > 0.9 && sat < 0.12 { continue }     // white background
                if mx < 0.06 { continue }                  // deep shadow
                let weight = 0.3 + sat * 2                 // favour coloured glass/liquid
                r += R * weight; g += G * weight; b += B * weight; n += weight
            }
        }
        guard n > 0 else { return nil }
        return Color(red: r / n, green: g / n, blue: b / n)
    }
}

