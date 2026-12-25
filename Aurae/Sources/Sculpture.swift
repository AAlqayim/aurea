import SwiftUI

/// Small 3D still lifes for the scent families, modelled and rendered in Blender for Aurae.
enum Sculpture {
    private static let families: [String: String] = [
        "citrus": "citrus", "floral": "floral", "white floral": "floral", "rose": "floral", "powdery": "floral", "yellow floral": "floral",
        "fruity": "fruity", "cherry": "fruity", "spicy": "spicy", "warm spicy": "spicy", "fresh spicy": "spicy", "soft spicy": "spicy",
        "aromatic": "aromatic", "lavender": "aromatic", "herbal": "aromatic", "green": "green", "marine": "marine", "aquatic": "marine", "ozonic": "fresh",
        "fresh": "fresh", "woody": "woody", "oud": "woody", "amber": "amber", "balsamic": "amber", "gourmand": "gourmand", "vanilla": "gourmand",
        "musk": "musk", "musky": "musk", "leather": "leather",
    ]
    /// Only notes the model actually shows: cherries can't stand in for an apple.
    private static let notes: [String: String] = [
        "orange": "citrus", "mandarin orange": "citrus", "cherry": "fruity", "lavender": "aromatic", "leather": "leather", "vanilla": "gourmand",
        "madagascar vanilla": "gourmand", "amber": "amber", "lotus": "floral", "woody notes": "woody", "musk": "musk", "white musk": "musk", "sea notes": "marine",
    ]
    static func family(_ s: String) -> String? { families[s.lowercased()].map { "art-" + $0 } }
    static func note(_ s: String) -> String? { notes[s.lowercased()].map { "art-" + $0 } }
}

/// A sculpture where there is one, otherwise the colour as an orb.
struct ScentObject: View {
    let art: String?
    let color: Color
    var size: CGFloat
    /// Drifts up and down, for the top of a page.
    var floating = false
    @AppStorage(Look.motion) private var motion = true
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var up = false

    var body: some View {
        Group {
            if let art {
                Image(art).resizable().interpolation(.high).scaledToFit().frame(width: size, height: size)
                    .shadow(color: .black.opacity(0.35), radius: size * 0.07, y: size * 0.06)
            } else {
                AuraOrb(color: color).frame(width: size * 0.82).frame(width: size, height: size)
            }
        }
        .rotationEffect(.degrees(floating ? (up ? 3 : -3) : 0))
        .offset(y: floating ? (up ? -size * 0.035 : size * 0.035) : 0)
        .onAppear {
            guard floating, motion, !reduce else { return }
            withAnimation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) { up = true }
        }
        .accessibilityHidden(true)
    }
}
