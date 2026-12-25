import SwiftUI

enum Theme {
    // Plum-black and paper. Bergamot marks what you can tap; every other colour comes from the perfume itself.
    static let ink = Color(red: 0.063, green: 0.043, blue: 0.071)
    static let surface = Color(red: 0.106, green: 0.082, blue: 0.118)
    static let surfaceHigh = Color(red: 0.165, green: 0.133, blue: 0.180)
    static let line = Color.white.opacity(0.07)
    static let cream = Color(red: 0.965, green: 0.945, blue: 0.930)
    static let muted = Color(red: 0.965, green: 0.945, blue: 0.930).opacity(0.58)
    static let gold = Color(red: 0.885, green: 0.865, blue: 0.600)
    static let copper = Color(red: 0.70, green: 0.36, blue: 0.46)

    /// Solid champagne (kept as a gradient type so every call site still works).
    static let accent = LinearGradient(colors: [gold, gold], startPoint: .top, endPoint: .bottom)

    static func display(_ size: CGFloat) -> Font { .custom(Typeface.display, fixedSize: size) }
    static func label(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight == .semibold || weight == .bold ? .medium : weight) }
    static func mono(_ size: CGFloat) -> Font { .system(size: size, weight: .regular).monospacedDigit() }
    static let eyebrow = Font.system(size: 13, weight: .regular)

    static let spring = Animation.smooth(duration: 0.4)
    static let bouncy = Animation.snappy(duration: 0.3, extraBounce: 0.05)

    static func color(forAccord name: String) -> Color {
        switch name {
        case "Citrus": Color(red: 0.98, green: 0.80, blue: 0.25)
        case "Floral", "Rose": Color(red: 0.94, green: 0.47, blue: 0.62)
        case "White Floral", "Tuberose": Color(red: 0.96, green: 0.90, blue: 0.82)
        case "Fruity", "Cherry": Color(red: 0.93, green: 0.36, blue: 0.38)
        case "Sweet", "Caramel", "Praline": Color(red: 0.93, green: 0.55, blue: 0.70)
        case "Vanilla": Color(red: 0.98, green: 0.86, blue: 0.64)
        case "Woody": Color(red: 0.62, green: 0.43, blue: 0.27)
        case "Oud": Color(red: 0.42, green: 0.25, blue: 0.18)
        case "Amber", "Balsamic": Color(red: 0.88, green: 0.52, blue: 0.20)
        case "Warm Spicy": Color(red: 0.80, green: 0.30, blue: 0.18)
        case "Fresh Spicy": Color(red: 0.55, green: 0.78, blue: 0.40)
        case "Aromatic", "Lavender": Color(red: 0.55, green: 0.55, blue: 0.85)
        case "Violet", "Iris", "Powdery": Color(red: 0.75, green: 0.66, blue: 0.86)
        case "Marine", "Aquatic": Color(red: 0.30, green: 0.65, blue: 0.88)
        case "Fresh", "Ozonic", "Mineral", "Metallic": Color(red: 0.62, green: 0.86, blue: 0.90)
        case "Green": Color(red: 0.36, green: 0.70, blue: 0.40)
        case "Musky", "Milky": Color(red: 0.86, green: 0.82, blue: 0.86)
        case "Leather": Color(red: 0.45, green: 0.30, blue: 0.25)
        case "Smoky", "Incense": Color(red: 0.50, green: 0.50, blue: 0.54)
        case "Tobacco": Color(red: 0.60, green: 0.40, blue: 0.22)
        case "Coffee", "Cacao": Color(red: 0.40, green: 0.26, blue: 0.20)
        case "Patchouli", "Earthy", "Chypre": Color(red: 0.50, green: 0.45, blue: 0.30)
        case "Boozy": Color(red: 0.72, green: 0.38, blue: 0.20)
        case "Almond": Color(red: 0.90, green: 0.76, blue: 0.60)
        case "Aldehydic": Color(red: 0.88, green: 0.92, blue: 0.98)
        default: Color(red: 0.70, green: 0.62, blue: 0.55)
        }
    }

    static func color(forFamily family: String) -> Color {
        switch family {
        case "Citrus": color(forAccord: "Citrus")
        case "Floral": color(forAccord: "Floral")
        case "Fruity": color(forAccord: "Fruity")
        case "Spicy": color(forAccord: "Warm Spicy")
        case "Aromatic": color(forAccord: "Aromatic")
        case "Green": color(forAccord: "Green")
        case "Marine": color(forAccord: "Marine")
        case "Fresh": color(forAccord: "Fresh")
        case "Woody": color(forAccord: "Woody")
        case "Amber": color(forAccord: "Amber")
        case "Gourmand": color(forAccord: "Vanilla")
        case "Musk": color(forAccord: "Musky")
        case "Leather": color(forAccord: "Leather")
        default: Theme.gold
        }
    }

    static func symbol(forFamily family: String) -> String {
        switch family {
        case "Citrus": "sun.max.fill"
        case "Floral": "camera.macro"
        case "Fruity": "carrot.fill"
        case "Spicy": "flame.fill"
        case "Aromatic": "leaf.fill"
        case "Green": "leaf.arrow.triangle.circlepath"
        case "Marine": "water.waves"
        case "Fresh": "wind"
        case "Woody": "tree.fill"
        case "Amber": "sparkles"
        case "Gourmand": "birthday.cake.fill"
        case "Musk": "cloud.fill"
        case "Leather": "bag.fill"
        default: "drop.fill"
        }
    }

    static func symbol(forGender g: String) -> String {
        switch g {
        case "Feminine": "figure.stand.dress"
        case "Masculine": "figure.stand"
        default: "figure.2"
        }
    }

    static func gradient(for perfume: Perfume) -> [Color] {
        let cs = perfume.accords.prefix(3).map { color(forAccord: $0.name) }
        return cs.isEmpty ? [gold, copper] : cs
    }
}

// MARK: - Reusable modifiers

struct PressableStyle: ButtonStyle {
    var scale: CGFloat = 0.96
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .brightness(configuration.isPressed ? -0.04 : 0)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct CardBackground: ViewModifier {
    var radius: CGFloat = 14
    func body(content: Content) -> some View {
        content
            .background(Theme.surface.opacity(0.82), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

struct AppearIn: ViewModifier {
    var delay: Double = 0
    @State private var shown = false
    private var launch = LaunchState.shared
    init(delay: Double = 0) { self.delay = delay }
    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            
            .onAppear { if launch.revealed { reveal(after: min(delay, 0.2)) } }
            .onChange(of: launch.revealed) { _, now in if now { reveal(after: 0.1 + delay * 2.2) } }
    }
    private func reveal(after d: Double) {
        withAnimation(.smooth(duration: launch.revealed && d > 0.1 ? 0.9 : 0.55).delay(d)) { shown = true }
    }
}

extension View {
    func card(_ radius: CGFloat = 22) -> some View { modifier(CardBackground(radius: radius)) }
    func appearIn(_ delay: Double = 0) -> some View { modifier(AppearIn(delay: delay)) }
}

