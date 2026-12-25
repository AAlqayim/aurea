import SwiftUI
import ImageIO
import WebKit
import UIKit

// MARK: - Loader shared by every perfume page

@MainActor
@Observable
final class CommunityModel {
    enum State<T> { case idle, loading, ready(T), missing, failed(String) }

    var links: CommunityLinksFound?
    /// Colours read from the real bottle photo, used to tint Aurae's own bottle artwork.
    var palette: BottlePalette?
    var bottleTint: Color? { palette?.color }
    /// The photo that actually loaded (several sizes are tried), or nil when none exists.
    var photoData: Data?
    var photoURLFound: URL?
    var photoChecked = false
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
    var photo: URL? { photoURLFound }

    private var photoCandidates: [URL] {
        guard let f = links?.fragrantica, let id = WebPerfume(fragranticaURL: f)?.fragranticaID else { return [] }
        return ["https://fimgs.net/mdimg/perfume-thumbs/375x500.\(id).jpg",
                "https://fimgs.net/mdimg/perfume/375x500.\(id).jpg",
                "https://fimgs.net/mdimg/perfume-thumbs/dark-375x500.\(id).jpg",
                "https://fimgs.net/mdimg/perfume-thumbs/240x320.\(id).jpg"].compactMap(URL.init(string:))
    }

    /// Tries each photo size until one returns a real image; reads the bottle's colours from it.
    func loadPhoto(name: String, house: String) async {
        guard !photoChecked else { return }
        photoChecked = true
        for u in photoCandidates {
            var req = URLRequest(url: u)
            req.setValue("https://www.fragrantica.com/", forHTTPHeaderField: "Referer")
            guard let (data, resp) = try? await URLSession.shared.data(for: req),
                  (resp as? HTTPURLResponse)?.statusCode == 200, data.count > 3000,
                  UIImage(data: data) != nil else { continue }
            let pal = PaletteReader.read(data)
            withAnimation(.smooth(duration: 0.8)) {
                photoData = data
                photoURLFound = u
                if let pal { palette = pal }
            }
            if let pal { PaletteStore.set(pal, name, house) }
            BottlePhotos.shared.save(data, name, house)
            return
        }
    }
    /// The perfume's proper name as the sites write it, once a page has loaded.
    var properName: String? {
        if case .ready(let f) = fragrantica, let n = f.name { return n }
        if case .ready(let p) = parfumo, let n = p.name { return n }
        return nil
    }

    var accordNames: [String] {
        if case .ready(let f) = fragrantica, !f.accords.isEmpty { return f.accords.map(\.name) }
        if case .ready(let p) = parfumo { return p.accords }
        return []
    }

    var accords: [Weighted] {
        if case .ready(let f) = fragrantica, !f.accords.isEmpty { return f.accords }
        if case .ready(let p) = parfumo { return p.accords.enumerated().map { Weighted(name: $1, strength: max(30, 100 - Double($0) * 14)) } }
        return []
    }
    var audience: String? { if case .ready(let f) = fragrantica { return f.audience }; return nil }
    /// Something that could still add accords or notes is on its way.
    var reading: Bool {
        func busy<T>(_ s: State<T>) -> Bool { switch s { case .idle, .loading: true; default: false } }
        return busy(fragrantica) || busy(parfumo)
    }

    private var started = false
    /// Called whenever another source has been read.
    var onUpdate: (() -> Void)?

    func load(name: String, house: String, known: CommunityLinksFound? = nil) async {
        guard !started else { return }
        started = true
        if palette == nil { palette = PaletteStore.get(name, house) }
        fragrantica = .loading
        parfumo = .loading
        links = known ?? CommunityLinksFound()
        // Each site is found and read on its own, so the quicker one shows without waiting for the other.
        async let f: Void = openSite(.fragrantica, known?.fragrantica, name, house)
        async let p: Void = openSite(.parfumo, known?.parfumo, name, house)
        _ = await (f, p)
    }

    private func openSite(_ site: CommunityService.Site, _ known: String?, _ name: String, _ house: String) async {
        Demo.log("\(name) \(site) start")
        var url = known
        if url == nil { url = await CommunityService.shared.link(site, name: name, house: house) }
        Demo.log("\(name) \(site) link \(url ?? "none")")
        withAnimation(Theme.spring) {
            if site == .fragrantica { links?.fragrantica = url } else { links?.parfumo = url }
        }
        guard site == .fragrantica else { return await loadParfumo(url) }
        async let page: Void = loadFragrantica(url)
        async let photo: Void = loadPhoto(name: name, house: house)
        _ = await (page, photo)
    }

    func useLink(_ url: String, site: LinkPicker.Site, name: String, house: String) async {
        var l = links ?? CommunityLinksFound()
        if site == .fragrantica { l.fragrantica = url } else { l.parfumo = url }
        withAnimation(Theme.spring) { links = l }
        if site == .fragrantica {
            photoChecked = false
            async let f: Void = loadFragrantica(url)
            async let ph: Void = loadPhoto(name: name, house: house)
            _ = await (f, ph)
        } else {
            await loadParfumo(url)
        }
    }

    func retry(name: String, house: String) async {
        started = false
        await load(name: name, house: house, known: links)
    }

    private func loadFragrantica(_ url: String?) async {
        guard let url else { withAnimation(Theme.spring) { fragrantica = .missing }; return }
        if let old = CommunityService.remembered(fragrantica: url) { fragrantica = .ready(old); onUpdate?() }
        do {
            let d = try await withTimeout(30) { try await CommunityService.shared.fragrantica(url) }
            Demo.log("fragrantica read \(d.name ?? "") accords \(d.accords.count) notes \(d.top.count)/\(d.heart.count)/\(d.base.count) \((d.top + d.heart + d.base).joined(separator: ","))")
            withAnimation(Theme.spring) { fragrantica = .ready(d) }
            onUpdate?()
            if !d.hasPerformance {
                votesLoading = true
                // The summary picture is quick; the full vote counts replace it when they arrive.
                Task { [weak self] in
                    let quick = await CommunityService.shared.fragranticaSummary(d)
                    guard let self, self.votesLoading, quick.hasPerformance else { return }
                    Demo.log("summary picture read")
                    withAnimation(.smooth(duration: 0.5)) { self.fragrantica = .ready(quick) }
                }
                let full = await CommunityService.shared.fragranticaVotes(d)
                votesLoading = false
                Demo.log("votes \(full.hasPerformance)")
                withAnimation(.smooth(duration: 0.5)) { fragrantica = .ready(full) }
                onUpdate?()
            }
        } catch {
            if case .ready = fragrantica { return }      // an older copy is better than an error
            Demo.log("fragrantica failed \(error)")
            withAnimation(Theme.spring) { fragrantica = .failed(error.localizedDescription) }
        }
    }

    private func loadParfumo(_ url: String?) async {
        guard let url else { withAnimation(Theme.spring) { parfumo = .missing }; return }
        if let old = CommunityService.remembered(parfumo: url) { parfumo = .ready(old); onUpdate?() }
        do {
            let d = try await withTimeout(40) { try await CommunityService.shared.parfumo(url) }
            Demo.log("parfumo read \(d.name ?? "") scores \(d.scores.count) notes \(d.top.count)/\(d.heart.count)/\(d.base.count) \((d.top + d.heart + d.base).joined(separator: ","))")
            withAnimation(Theme.spring) { parfumo = .ready(d) }
            onUpdate?()
        } catch {
            if case .ready = parfumo { return }
            Demo.log("parfumo failed \(error)")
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
    @State private var picker: LinkPicker.Site?
    @AppStorage(BottlePhotos.preference) private var photos = true

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            if !photos, let photo = model.photo, let data = model.photoData, let ui = UIImage(data: data) {
                RealBottle(url: photo, image: Image(uiImage: ui), source: model.links?.fragrantica) { open = $0 }
                    .transition(.opacity.combined(with: .offset(y: 12)))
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
        .sheet(item: $picker) { site in
            LinkPicker(site: site, query: "\(name) \(house)") { url in
                Task {
                    await CommunityService.shared.setLink(name: name, house: house,
                                                          fragrantica: site == .fragrantica ? url : nil,
                                                          parfumo: site == .parfumo ? url : nil)
                    await model.useLink(url, site: site, name: name, house: house)
                }
            }
        }
    }

    @ViewBuilder
    private var fragranticaBlock: some View {
        SourceBlock(title: "Fragrantica", link: model.links?.fragrantica.flatMap(URL.init(string:)), onOpen: { open = $0 }) {
            switch model.fragrantica {
            case .idle, .loading: SkeletonRows(count: 3)
            case .missing:
                SourceNote(text: "Couldn't find it on Fragrantica automatically.", actionTitle: "Find it") { picker = .fragrantica }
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
            case .missing:
                SourceNote(text: "Couldn't find it on Parfumo automatically.", actionTitle: "Find it") { picker = .parfumo }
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
                Text(title).font(Theme.eyebrow).foregroundStyle(Theme.muted)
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
    var actionTitle = "Retry"
    var retry: (() -> Void)?
    var body: some View {
        HStack {
            Text(text).font(Theme.label(13)).foregroundStyle(Theme.muted)
            Spacer()
            if let retry {
                Button(actionTitle, action: retry).font(Theme.label(13, .medium)).foregroundStyle(Theme.gold)
            }
        }
    }
}

/// Lets the person open the site's search, tap the right perfume and use that page.
struct LinkPicker: View {
    enum Site: String, Identifiable { case fragrantica, parfumo; var id: String { rawValue } }
    let site: Site
    let query: String
    let onPick: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var current: String = ""

    private var start: URL {
        let q = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        switch site {
        case .fragrantica: return URL(string: "https://www.fragrantica.com/search/?query=\(q)")!
        case .parfumo: return URL(string: "https://www.parfumo.com/s_perfumes_x.php?in=1&filter=\(q)")!
        }
    }
    private var isPerfumePage: Bool {
        switch site {
        case .fragrantica: return current.firstMatch(of: /fragrantica\.com\/perfume\/[^\/]+\/[^\/]+-\d+\.html/) != nil
        case .parfumo: return current.firstMatch(of: /parfumo\.com\/Perfumes\/[^\/]+\/[^\/?#]+$/) != nil
        }
    }

    var body: some View {
        NavigationStack {
            URLWatchingWebView(url: start) { current = $0 }
                .ignoresSafeArea(edges: .bottom)
                .safeAreaInset(edge: .bottom) {
                    if isPerfumePage {
                        Button {
                            onPick(current)
                            dismiss()
                        } label: {
                            Text("Use this perfume")
                                .font(Theme.label(16, .medium)).foregroundStyle(Theme.ink)
                                .frame(maxWidth: .infinity).padding(.vertical, 14)
                                .background(Theme.gold, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .padding(16)
                        .background(.ultraThinMaterial)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .animation(.smooth(duration: 0.3), value: isPerfumePage)
                .navigationTitle(site == .fragrantica ? "Find on Fragrantica" : "Find on Parfumo")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Cancel") { dismiss() } } }
        }
    }
}


private struct URLWatchingWebView: UIViewRepresentable {
    let url: URL
    let onURL: (String) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(onURL: onURL) }
    func makeUIView(context: Context) -> WKWebView {
        let wv = WKWebView()
        wv.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
        context.coordinator.observation = wv.observe(\.url, options: [.new]) { v, _ in
            let s = v.url?.absoluteString ?? ""
            DispatchQueue.main.async { context.coordinator.onURL(s) }
        }
        wv.load(URLRequest(url: url))
        return wv
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
    final class Coordinator {
        let onURL: (String) -> Void
        var observation: NSKeyValueObservation?
        init(onURL: @escaping (String) -> Void) { self.onURL = onURL }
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
            AuraOrb(color: Theme.color(forAccord: name.capitalized)).frame(width: 14, height: 14)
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
            .frame(height: 8)
        }
    }
}

/// Fragrantica's bottle photo, shown as a credited reference of what the real bottle looks like.
struct RealBottle: View {
    let url: URL
    let image: Image
    let source: String?
    let onOpen: (URL) -> Void
    @State private var viewer = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle("The real bottle", caption: "Product photo for reference")
            Button { viewer = true } label: {
                ZStack(alignment: .bottomTrailing) {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.white)
                    image.resizable().scaledToFit()
                        .padding(.vertical, 18)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.black.opacity(0.55))
                        .padding(8)
                        .background(.white.opacity(0.75), in: Circle())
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
    @State private var solid = false

    private var displayName: String { model.properName ?? Normal.title(perfume.name) }

    /// The page is lit by how it smells; the bottle keeps the colours of the glass.
    private var aura: [Color] {
        let names = model.accordNames.isEmpty ? (FactsStore.shared.facts(perfume.asRemote.id)?.accords.map(\.name) ?? []) : model.accordNames
        return names.isEmpty ? liquid : names.prefix(3).map { Theme.color(forAccord: $0.capitalized) }
    }

    private var saved: ScentFacts? { FactsStore.shared.facts(perfume.asRemote.id) }
    private var accords: [Weighted] { model.accords.isEmpty ? saved?.accords ?? [] : model.accords }
    private var notes: (top: [String], heart: [String], base: [String]) { model.notes ?? (saved?.top ?? [], saved?.heart ?? [], saved?.base ?? []) }

    private var liquid: [Color] {
        if let p = model.palette { return p.liquid }
        let a = model.accordNames.prefix(3).map { Theme.color(forAccord: $0.capitalized) }
        return a.isEmpty ? [Theme.gold, Theme.copper] : a
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                HeroBottle(name: displayName, house: perfume.house, liquid: liquid, cap: model.palette?.cap, photoURL: model.photo)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 58)
                    .animation(.smooth(duration: 0.8), value: model.palette)

                VStack(alignment: .leading, spacing: 14) {
                    NavigationLink(value: Route.liveHouse(perfume.house)) {
                        HStack(spacing: 6) {
                            Text(perfume.house).font(Theme.eyebrow)
                            Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
                        }
                        .foregroundStyle(Theme.gold)
                    }
                    Text(displayName).font(Theme.display(38)).foregroundStyle(Theme.cream)
                        .contentTransition(.opacity)
                        .animation(.smooth, value: displayName)
                    FlowLayout(spacing: 6) {
                        if let g = model.audience { Pill(text: g, symbol: Theme.symbol(forGender: g), color: Theme.cream) }
                        if let y = model.year { Pill(text: String(y), symbol: "calendar", color: Theme.cream) }
                        if let a = accords.first { Pill(text: a.name.capitalized, color: Theme.color(forAccord: a.name.capitalized)) }
                    }
                    ShelfButtons(perfumeId: perfume.asRemote.id)
                    LikeRating(perfumeId: perfume.asRemote.id)
                    TasteMatchCard(id: perfume.asRemote.id)
                    ComparedTo(name: displayName, house: perfume.house)
                }
                .padding(.horizontal, 20)

                ScentProfile(accords: accords, top: notes.top, heart: notes.heart, base: notes.base, loading: model.reading)

                CommunityPanel(name: perfume.name, house: perfume.house, model: model)
                FindSimilarButton(name: perfume.name, house: perfume.house)
                TabBarSpacer()
            }
        }
        .scrollIndicators(.hidden)
        .background(AmbientBackground(colors: aura, live: true))
        .onScrollGeometryChangeCompat { let v = $0 > 300; if v != solid { solid = v } }
        .navigationBarBackButtonHidden()
        .toolbar(.hidden, for: .navigationBar)
        .overlay(alignment: .top) {
            PerfumeBar(title: displayName, id: perfume.asRemote.id,
                       card: ShareCardView(name: displayName, house: perfume.house, liquid: liquid,
                                           accords: model.accordNames, rating: store.entry(perfume.asRemote.id).rating), solid: solid)
        }
        .task {
            let id = perfume.asRemote.id
            model.onUpdate = { [model] in
                if let n = model.properName { BottleKey.link(n, to: perfume.name, house: perfume.house) }
                FactsStore.shared.record(id, name: perfume.name, house: perfume.house, from: model)
            }
            store.register(perfume.asRemote)
            store.viewed(perfume.asRemote.id)
            await model.load(name: perfume.name, house: perfume.house,
                             known: CommunityLinksFound(fragrantica: perfume.fragrantica, parfumo: perfume.parfumo))
            if let n = model.properName { store.rename(perfume.asRemote.id, to: n) }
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

// MARK: - Bottle colours from the photo

/// Cap finish read from the photo (colour only; the bottle shapes stay Aurae's own).
enum CapTone: Codable, Hashable {
    case gold, silver, black, tinted(r: Double, g: Double, b: Double)
}

struct BottlePalette: Codable, Hashable {
    var r: Double, g: Double, b: Double
    var cap: CapTone
    var clear: Bool
    var color: Color { Color(red: r, green: g, blue: b) }
    /// Liquid gradient: the bottle's colour, a touch lighter at the surface and deeper at the base.
    var liquid: [Color] {
        [Color(red: min(1, r * 1.15 + 0.04), green: min(1, g * 1.15 + 0.04), blue: min(1, b * 1.15 + 0.04)),
         Color(red: r * 0.8, green: g * 0.8, blue: b * 0.8)]
    }
}

/// Remembers each perfume's palette so lists and cards use the same colours as its page.
enum PaletteStore {
    private static let key = "aurae.palettes.v1"
    private static var memory: [String: BottlePalette] = {
        guard let d = UserDefaults.standard.data(forKey: key),
              let v = try? JSONDecoder().decode([String: BottlePalette].self, from: d) else { return [:] }
        return v
    }()
    @MainActor static func get(_ name: String, _ house: String) -> BottlePalette? {
        memory[BottleKey.of(name, house)] ?? memory[Normal.key(name, house)]
    }
    @MainActor static func set(_ p: BottlePalette, _ name: String, _ house: String) {
        memory[BottleKey.of(name, house)] = p
        if let d = try? JSONEncoder().encode(memory) { UserDefaults.standard.set(d, forKey: key) }
    }
}

enum PaletteReader {
    private struct Px { let r, g, b: Double; let x, y: Int
        var mx: Double { max(r, g, b) }
        var mn: Double { min(r, g, b) }
        var sat: Double { mx == 0 ? 0 : (mx - mn) / mx }
        var lum: Double { 0.2126 * r + 0.7152 * g + 0.0722 * b }
        var hue: Double {
            let d = mx - mn
            guard d > 0.0001 else { return 0 }
            var h: Double
            if mx == r { h = (g - b) / d } else if mx == g { h = (b - r) / d + 2 } else { h = (r - g) / d + 4 }
            h *= 60
            return h < 0 ? h + 360 : h
        }
    }

    static func read(_ data: Data) -> BottlePalette? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        let w = 48, h = 64
        var raw = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &raw, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        var px: [Px] = []
        for y in 0..<h { for x in 0..<w {
            let i = (y * w + x) * 4
            px.append(Px(r: Double(raw[i]) / 255, g: Double(raw[i + 1]) / 255, b: Double(raw[i + 2]) / 255, x: x, y: h - 1 - y))
        } }
        // Background = average of the border.
        let border = px.filter { $0.x < 2 || $0.x >= w - 2 || $0.y < 2 || $0.y >= h - 2 }
        let bg = (border.map(\.r).reduce(0, +) / Double(border.count),
                  border.map(\.g).reduce(0, +) / Double(border.count),
                  border.map(\.b).reduce(0, +) / Double(border.count))
        func dist(_ p: Px) -> Double { abs(p.r - bg.0) + abs(p.g - bg.1) + abs(p.b - bg.2) }
        let object = px.filter { dist($0) > 0.22 }
        guard object.count > 40 else { return nil }

        // The bottle's top ~22% is usually the cap; the rest is glass and juice.
        let top = object.map(\.y).min() ?? 0, bottom = object.map(\.y).max() ?? h
        let capLine = top + Int(Double(bottom - top) * 0.22)
        let capPx = object.filter { $0.y <= capLine }
        let bodyPx = object.filter { $0.y > capLine }

        // Dominant hue among the body's coloured pixels.
        let coloured = bodyPx.filter { $0.sat > 0.18 && $0.mx > 0.12 }
        var r = 0.0, g = 0.0, b = 0.0, clear = false
        if coloured.count > bodyPx.count / 6 {
            var bins = [Double](repeating: 0, count: 18)
            for p in coloured { bins[min(17, Int(p.hue / 20))] += p.sat }
            let best = bins.indices.max { bins[$0] < bins[$1] } ?? 0
            let pick = coloured.filter { abs(Int($0.hue / 20) - best) <= 1 || abs(Int($0.hue / 20) - best) == 17 }
            let n = Double(max(1, pick.count))
            r = pick.map(\.r).reduce(0, +) / n; g = pick.map(\.g).reduce(0, +) / n; b = pick.map(\.b).reduce(0, +) / n
        } else {
            // Clear or neutral glass: take the body's average, which reads as smoke, black or crystal.
            let n = Double(max(1, bodyPx.count))
            r = bodyPx.map(\.r).reduce(0, +) / n; g = bodyPx.map(\.g).reduce(0, +) / n; b = bodyPx.map(\.b).reduce(0, +) / n
            clear = (r + g + b) / 3 > 0.55
        }

        var cap: CapTone = .gold
        if !capPx.isEmpty {
            let n = Double(capPx.count)
            let cr = capPx.map(\.r).reduce(0, +) / n, cg = capPx.map(\.g).reduce(0, +) / n, cb = capPx.map(\.b).reduce(0, +) / n
            let probe = Px(r: cr, g: cg, b: cb, x: 0, y: 0)
            if probe.lum < 0.22 { cap = .black }
            else if probe.sat < 0.16 { cap = .silver }
            else if (25...60).contains(probe.hue) { cap = .gold }
            else { cap = .tinted(r: cr, g: cg, b: cb) }
        }
        return BottlePalette(r: r, g: g, b: b, cap: cap, clear: clear)
    }
}
