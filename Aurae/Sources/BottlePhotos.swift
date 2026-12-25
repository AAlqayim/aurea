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
    @ObservationIgnored private var memory: [String: Photo?] = [:]
    @ObservationIgnored private var tried = Set<String>()
    @ObservationIgnored private let dir: URL = {
        let d = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("bottles", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()
    private init() {}
    struct Photo { let image: UIImage; let cut: Bool }

    private func file(_ key: String, _ ext: String = "jpg") -> URL { dir.appendingPathComponent(String(key.stableSeed, radix: 16) + "." + ext) }

    func image(_ name: String, _ house: String) -> Photo? {
        _ = version
        let k = BottleKey.of(name, house)
        if let known = memory[k] { return known }
        var found: Photo?
        if let img = (try? Data(contentsOf: file(k, "png"))).flatMap(UIImage.init(data:)) {
            found = Photo(image: img, cut: true)
        } else if let img = (try? Data(contentsOf: file(k))).flatMap(UIImage.init(data:)) {
            found = Photo(image: img, cut: false)
            lift(img, k)
        }
        memory[k] = .some(found)
        return found
    }

    func save(_ data: Data, _ name: String, _ house: String) {
        guard let img = UIImage(data: data) else { return }
        let k = BottleKey.of(name, house)
        if let known = memory[k], known?.cut == true { return }
        lift(img, k)
        try? data.write(to: file(k), options: .atomic)
    }

    /// Cuts the bottle out away from the main thread, then shows whichever version came out.
    private func lift(_ img: UIImage, _ k: String) {
        guard tried.insert(k).inserted else { return }
        let png = file(k, "png")
        Task.detached(priority: .userInitiated) {
            let cut = Cutout.make(img)
            if let d = cut?.pngData() { try? d.write(to: png, options: .atomic) }
            await MainActor.run {
                self.memory[k] = .some(Photo(image: cut ?? img, cut: cut != nil))
                withAnimation(.smooth(duration: 0.6)) { self.version += 1 }
            }
        }
    }
}

/// A product photo: standing free when its background came away cleanly, otherwise on a light tile.
struct PhotoBottle: View {
    let photo: BottlePhotos.Photo
    var body: some View {
        GeometryReader { g in
            if photo.cut {
                ZStack(alignment: .bottom) {
                    Ellipse().fill(RadialGradient(colors: [.black.opacity(0.55), .clear], center: .center, startRadius: 0, endRadius: g.size.width * 0.42))
                        .frame(width: g.size.width * 0.84, height: g.size.width * 0.84)
                        .scaleEffect(y: 0.12, anchor: .bottom)
                        .offset(y: g.size.width * 0.03)
                    Image(uiImage: photo.image).resizable().interpolation(.high).scaledToFit()
                        .frame(maxWidth: g.size.width, maxHeight: g.size.height, alignment: .bottom)
                }
                .frame(width: g.size.width, height: g.size.height, alignment: .bottom)
                // Dark glass needs light behind it.
                .background(RadialGradient(colors: [.white.opacity(0.30), .white.opacity(0.07), .clear], center: .center, startRadius: 0, endRadius: g.size.height * 0.62)
                    .frame(width: g.size.height * 1.24, height: g.size.height * 1.24))
            } else {
                Image(uiImage: photo.image).resizable().scaledToFit()
                    .padding(g.size.width * 0.05)
                    .frame(width: g.size.width, height: g.size.height)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: min(18, g.size.width * 0.1), style: .continuous))
            }
        }
        .aspectRatio(0.75, contentMode: .fit)
    }
}

/// Top of every perfume page: the real photo when there is one, otherwise Aurae's 3D bottle.
struct HeroBottle: View {
    let name: String
    let house: String
    let liquid: [Color]
    var cap: CapTone?
    var photoURL: URL?
    @AppStorage(BottlePhotos.preference) private var photos = true
    @State private var viewer = false
    @ObservedObject private var tilt = TiltMotion.shared

    var body: some View {
        let img = BottlePhotos.shared.image(name, house)
        VStack(spacing: 10) {
            ZStack {
                if photos, let img {
                    Button { viewer = photoURL != nil } label: { PhotoBottle(photo: img)
                        .rotation3DEffect(.degrees(img.cut ? tilt.roll * 16 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.5) }
                        .onAppear { tilt.start() }.onDisappear { tilt.stop() }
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
                    Text(photos ? "Photo: Fragrantica" : "Aurae 3D bottle")
                    Text("\u{00B7}")
                    Button(photos ? "Show 3D bottle" : "Show photo") { withAnimation(.smooth(duration: 0.4)) { photos.toggle() } }
                        .foregroundStyle(Theme.gold)
                }
                .font(Theme.label(12)).foregroundStyle(Theme.muted)
            }
        }
        .fullScreenCover(isPresented: $viewer) { if let photoURL { PhotoViewer(url: photoURL) } }
    }
}
