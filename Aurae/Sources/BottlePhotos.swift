import SwiftUI

/// One identity per perfume, so its bottle looks the same on every screen whichever source it came from.
@MainActor
enum BottleKey {
    private static let aliasKey = "aurae.bottle.alias"
    private static var aliases = UserDefaults.standard.dictionary(forKey: aliasKey) as? [String: String] ?? [:]
    private static let builtIn: [String: UInt64] = Dictionary(
        Catalog.shared.perfumes.map { (raw($0.name, Catalog.shared.brandName($0)), $0.id.stableSeed) }, uniquingKeysWith: { a, _ in a })

    /// Name plus the house's first word: "Kayali" and "Kayali Fragrances" are the same house.
    private static func raw(_ name: String, _ house: String) -> String {
        Normal.words(name) + "|" + (Normal.words(house).split(separator: " ").first.map(String.init) ?? "")
    }
    static func of(_ name: String, _ house: String) -> String {
        let k = raw(name, house)
        return aliases[k] ?? k
    }
    static func seed(_ name: String, _ house: String) -> UInt64 {
        let k = of(name, house)
        return builtIn[k] ?? k.stableSeed
    }
    /// A page's proper name can differ from the name it was found under; keep both pointing at one bottle.
    static func link(_ proper: String, to name: String, house: String) {
        let p = raw(proper, house), n = of(name, house)
        guard p != n, aliases[p] == nil, builtIn[p] == nil else { return }
        aliases[p] = n
        UserDefaults.standard.set(aliases, forKey: aliasKey)
    }
}

/// Product photos of perfumes already opened. Nothing is downloaded here: pages hand over the photo they loaded.
@MainActor
@Observable
final class BottlePhotos {
    static let shared = BottlePhotos()
    static let preference = "aurae.bottles.photos"
    private var version = 0
    @ObservationIgnored private var memory: [String: UIImage?] = [:]
    @ObservationIgnored private let dir: URL = {
        let d = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("bottles", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()
    private init() {}

    private func file(_ key: String) -> URL { dir.appendingPathComponent(String(key.stableSeed, radix: 16) + ".jpg") }

    func image(_ name: String, _ house: String) -> UIImage? {
        _ = version
        let k = BottleKey.of(name, house)
        if let known = memory[k] { return known }
        let img = (try? Data(contentsOf: file(k))).flatMap(UIImage.init(data:))
        memory[k] = .some(img)
        return img
    }

    func save(_ data: Data, _ name: String, _ house: String) {
        guard let img = UIImage(data: data) else { return }
        let k = BottleKey.of(name, house)
        memory[k] = .some(img)
        try? data.write(to: file(k), options: .atomic)
        withAnimation(.smooth(duration: 0.5)) { version += 1 }
    }
}

/// A product photo on a light studio tile.
struct PhotoTile: View {
    let image: UIImage
    var body: some View {
        GeometryReader { g in
            Image(uiImage: image).resizable().scaledToFit()
                .padding(g.size.width * 0.05)
                .frame(width: g.size.width, height: g.size.height)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: min(18, g.size.width * 0.1), style: .continuous))
        }
        .aspectRatio(0.75, contentMode: .fit)
    }
}

/// Top of every perfume page: the real photo when there is one, otherwise Aurae's drawing.
struct HeroBottle: View {
    let name: String
    let house: String
    let liquid: [Color]
    var cap: CapTone?
    var photoURL: URL?
    @AppStorage(BottlePhotos.preference) private var photos = true
    @State private var viewer = false

    var body: some View {
        let img = BottlePhotos.shared.image(name, house)
        VStack(spacing: 10) {
            ZStack {
                if photos, let img {
                    Button { viewer = photoURL != nil } label: { PhotoTile(image: img) }
                        .buttonStyle(PressableStyle(scale: 0.985))
                        .accessibilityLabel("Photo of \(name) by \(house)")
                        .transition(.opacity)
                } else {
                    FlaconView(liquid: liquid, title: name, subtitle: house, interactive: true, cap: cap, allowPhoto: false)
                        .transition(.opacity)
                }
            }
            .frame(height: 300)
            if img != nil {
                HStack(spacing: 6) {
                    Text(photos ? "Photo: Fragrantica" : "Drawn by Aurae")
                    Text("\u{00B7}")
                    Button(photos ? "Show drawing" : "Show photo") { withAnimation(.smooth(duration: 0.4)) { photos.toggle() } }
                        .foregroundStyle(Theme.gold)
                }
                .font(Theme.label(12)).foregroundStyle(Theme.muted)
            }
        }
        .fullScreenCover(isPresented: $viewer) { if let photoURL { PhotoViewer(url: photoURL) } }
    }
}
