import SwiftUI

/// A procedurally drawn bottle. Shape and cap vary per perfume; the liquid is tinted by its main accords.
struct BottleView: View {
    let perfume: Perfume
    var animated: Bool = true
    @State private var shine = false
    @State private var float = false

    private var seed: UInt64 { perfume.id.stableSeed }
    private var style: Int { Int(seed % 4) }
    private var capStyle: Int { Int((seed >> 8) % 3) }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let colors = Theme.gradient(for: perfume)
            VStack(spacing: 0) {
                cap(width: w, height: h)
                neck(width: w, height: h)
                ZStack {
                    bodyShape
                        .fill(LinearGradient(colors: colors.map { $0.opacity(0.85) }, startPoint: .top, endPoint: .bottom))
                    bodyShape
                        .fill(LinearGradient(colors: [.white.opacity(0.35), .clear, .black.opacity(0.25)], startPoint: .leading, endPoint: .trailing))
                    // Moving highlight
                    bodyShape
                        .fill(LinearGradient(colors: [.clear, .white.opacity(0.55), .clear], startPoint: .leading, endPoint: .trailing))
                        .mask(
                            Rectangle()
                                .frame(width: w * 0.22)
                                .rotationEffect(.degrees(18))
                                .offset(x: shine ? w * 0.7 : -w * 0.7)
                        )
                    bodyShape.stroke(.white.opacity(0.35), lineWidth: 1)
                    label(width: w)
                }
                .frame(height: h * 0.68)
            }
            .shadow(color: (colors.first ?? .black).opacity(0.45), radius: 22, y: 14)
            .offset(y: float ? -4 : 4)
        }
        .aspectRatio(0.62, contentMode: .fit)
        .onAppear {
            guard animated else { return }
            withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: false).delay(Double(seed % 10) / 10)) { shine = true }
            withAnimation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) { float = true }
        }
    }

    private var bodyShape: AnyShape {
        switch style {
        case 0: AnyShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        case 1: AnyShape(Capsule(style: .continuous))
        case 2: AnyShape(UnevenRoundedRectangle(topLeadingRadius: 40, bottomLeadingRadius: 14, bottomTrailingRadius: 14, topTrailingRadius: 40, style: .continuous))
        default: AnyShape(Ellipse())
        }
    }

    @ViewBuilder
    private func cap(width w: CGFloat, height h: CGFloat) -> some View {
        let capColor = LinearGradient(colors: [Theme.gold, Theme.copper.opacity(0.9), Theme.gold.opacity(0.7)], startPoint: .leading, endPoint: .trailing)
        switch capStyle {
        case 0:
            RoundedRectangle(cornerRadius: 4).fill(capColor).frame(width: w * 0.42, height: h * 0.17)
        case 1:
            Circle().fill(capColor).frame(width: w * 0.36, height: h * 0.17)
        default:
            UnevenRoundedRectangle(topLeadingRadius: 14, bottomLeadingRadius: 2, bottomTrailingRadius: 2, topTrailingRadius: 14)
                .fill(capColor).frame(width: w * 0.32, height: h * 0.17)
        }
    }

    private func neck(width w: CGFloat, height h: CGFloat) -> some View {
        Rectangle()
            .fill(.white.opacity(0.25))
            .frame(width: w * 0.22, height: h * 0.07)
    }

    private func label(width w: CGFloat) -> some View {
        VStack(spacing: 2) {
            Text(Catalog.shared.brandName(perfume).uppercased())
                .font(.system(size: max(6, w * 0.06), weight: .semibold))
                .tracking(1.5)
            Text(perfume.name)
                .font(.system(size: max(8, w * 0.1), weight: .semibold, design: .serif))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.5)
        }
        .foregroundStyle(.black.opacity(0.72))
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .frame(width: w * 0.66)
        .background(.white.opacity(0.75), in: RoundedRectangle(cornerRadius: 4))
    }
}
