import SwiftUI
import CoreMotion

/// A catalogue perfume's bottle, its liquid tinted by the scent's accords.
struct BottleView: View {
    let perfume: Perfume
    var animated: Bool = true
    var interactive: Bool = false

    var body: some View {
        let house = Catalog.shared.brandName(perfume)
        let pal = PaletteStore.get(perfume.name, house)
        FlaconView(
            liquid: pal.map(\.liquid) ?? Theme.gradient(for: perfume),
            title: perfume.name,
            subtitle: house,
            animated: animated,
            interactive: interactive,
            cap: pal?.cap
        )
    }
}

/// Device tilt, so bottles turn as you tilt the phone (only used on full perfume pages).
@MainActor
final class TiltMotion: ObservableObject {
    static let shared = TiltMotion()
    @Published private(set) var roll: Double = 0
    private let manager = CMMotionManager()
    private var users = 0

    func start() {
        users += 1
        guard users == 1, manager.isDeviceMotionAvailable else { return }
        manager.deviceMotionUpdateInterval = 1 / 30
        manager.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let self, let m else { return }
            let target = max(-0.6, min(0.6, m.attitude.roll))
            self.roll += (target - self.roll) * 0.18
        }
    }

    func stop() {
        users = max(0, users - 1)
        if users == 0 {
            manager.stopDeviceMotionUpdates()
            roll = 0
        }
    }
}

struct FlaconView: View {
    let liquid: [Color]
    let title: String
    let subtitle: String
    var animated = true
    var interactive = false
    var cap: CapTone? = nil
    /// Off where the drawing itself is wanted, such as share cards.
    var allowPhoto = true
    var instant = false
    @AppStorage(BottlePhotos.preference) private var photos = true

    /// Same perfume, same bottle, on every screen.
    private var seed: UInt64 { BottleKey.seed(title, subtitle) }

    private var shape: FlaconShape { FlaconShape(rawValue: Int(seed % UInt64(FlaconShape.allCases.count))) ?? .column }
    private var capStyle: CapStyle { CapStyle(rawValue: Int((seed >> 7) % UInt64(CapStyle.allCases.count))) ?? .block }

    var body: some View {
        if allowPhoto, photos, let img = BottlePhotos.shared.image(title, subtitle) {
            PhotoBottle(photo: img).accessibilityLabel("\(title) by \(subtitle)")
        } else {
            drawing
        }
    }

    private var drawing: some View {
        StudioBottle(look: Studio.look(shape, capStyle, liquid, cap ?? .gold), title: title, subtitle: subtitle,
                     moving: animated, interactive: interactive, instant: instant)
    }
}
