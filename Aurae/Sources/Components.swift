import SwiftUI

struct SectionHeader: View {
    let title: String
    var subtitle: String? = nil
    var action: (() -> Void)? = nil
    var body: some View {
        HStack(alignment: .lastTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.display(22)).foregroundStyle(Theme.cream)
                if let subtitle { Text(subtitle).font(Theme.label(13)).foregroundStyle(Theme.muted) }
            }
            Spacer()
            if let action {
                Button("See all", action: action)
                    .font(Theme.label(14, .semibold))
                    .foregroundStyle(Theme.gold)
            }
        }
        .padding(.horizontal, 20)
    }
}

struct Pill: View {
    let text: String
    var symbol: String? = nil
    var color: Color = Theme.gold
    var filled = false
    var body: some View {
        HStack(spacing: 5) {
            if let symbol { Image(systemName: symbol).font(.system(size: 10)) }
            Text(text).font(Theme.label(12))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .foregroundStyle(filled ? Theme.ink : Theme.cream.opacity(0.85))
        .background(filled ? AnyShapeStyle(color) : AnyShapeStyle(Color.clear), in: Capsule())
        .overlay(Capsule().strokeBorder(filled ? .clear : Theme.cream.opacity(0.16), lineWidth: 0.75))
    }
}

/// Animated horizontal accord bars, like a fragrance's character fingerprint.
struct AccordBars: View {
    let accords: [Accord]
    var limit = 6
    @State private var grown = false

    var body: some View {
        VStack(spacing: 8) {
            ForEach(Array(accords.prefix(limit).enumerated()), id: \.element.name) { index, accord in
                NavigationLink(value: Route.accord(accord.name)) {
                    GeometryReader { geo in
                        let color = Theme.color(forAccord: accord.name)
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.surfaceHigh)
                            Capsule()
                                .fill(LinearGradient(colors: [color, color.opacity(0.7)], startPoint: .leading, endPoint: .trailing))
                                .frame(width: grown ? geo.size.width * CGFloat(accord.strength) / 100 : 18)
                                .shadow(color: color.opacity(0.5), radius: 8)
                            Text(accord.name.lowercased())
                                .font(Theme.label(13, .semibold))
                                .foregroundStyle(.black.opacity(0.75))
                                .padding(.leading, 12)
                                .opacity(grown ? 1 : 0)
                        }
                    }
                    .frame(height: 30)
                    .animation(.spring(response: 0.8, dampingFraction: 0.75).delay(Double(index) * 0.07), value: grown)
                }
                .buttonStyle(PressableStyle(scale: 0.98))
            }
        }
        .onAppear { grown = true }
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, widest: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > maxW, x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            x += s.width + spacing
            rowH = max(rowH, s.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: min(widest, maxW), height: y + rowH)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            rowH = max(rowH, s.height)
        }
    }
}

struct NoteChip: View {
    let note: Note
    var large = false
    var body: some View {
        NavigationLink(value: Route.note(note.id)) {
            HStack(spacing: 8) {
                ZStack {
                    Circle().fill(Theme.color(forFamily: note.family).gradient)
                    Image(systemName: Theme.symbol(forFamily: note.family))
                        .font(.system(size: large ? 16 : 11, weight: .bold))
                        .foregroundStyle(.black.opacity(0.6))
                }
                .frame(width: large ? 38 : 24, height: large ? 38 : 24)
                Text(note.name)
                    .font(Theme.label(large ? 15 : 13, .medium))
                    .foregroundStyle(Theme.cream)
            }
            .padding(.leading, 5)
            .padding(.trailing, 12)
            .padding(.vertical, 5)
            .background(Theme.surfaceHigh, in: Capsule())
        }
        .buttonStyle(PressableStyle())
    }
}

/// Top / heart / base pyramid that reveals tier by tier.
struct NotePyramid: View {
    let perfume: Perfume
    @State private var revealed = 0

    var body: some View {
        let tiers: [(String, String, [String])] = [
            ("Top notes", "First impression · minutes", perfume.top),
            ("Heart notes", "The character · hours", perfume.heart),
            ("Base notes", "The trail · all day", perfume.base),
        ]
        VStack(alignment: .leading, spacing: 18) {
            ForEach(Array(tiers.enumerated()), id: \.offset) { index, tier in
                if !tier.2.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 10) {
                            PyramidGlyph(level: index)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(tier.0).font(Theme.label(15, .semibold)).foregroundStyle(Theme.cream)
                                Text(tier.1).font(Theme.label(12)).foregroundStyle(Theme.muted)
                            }
                        }
                        FlowLayout(spacing: 8) {
                            ForEach(tier.2, id: \.self) { id in
                                if let n = Catalog.shared.note(id) { NoteChip(note: n) }
                            }
                        }
                    }
                    .opacity(revealed > index ? 1 : 0)
                    .offset(x: revealed > index ? 0 : -24)
                }
            }
        }
        .onAppear {
            for i in 0..<3 {
                withAnimation(Theme.spring.delay(0.15 + Double(i) * 0.18)) { revealed = max(revealed, i + 1) }
            }
        }
    }
}

struct PyramidGlyph: View {
    let level: Int
    var body: some View {
        VStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(i == level ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.surfaceHigh))
                    .frame(width: CGFloat(8 + i * 7), height: 5)
            }
        }
        .frame(width: 26)
    }
}

struct StarRating: View {
    let value: Int
    var size: CGFloat = 26
    var onTap: ((Int) -> Void)? = nil
    var body: some View {
        HStack(spacing: 6) {
            ForEach(1...5, id: \.self) { i in
                Image(systemName: i <= value ? "star.fill" : "star")
                    .font(.system(size: size, weight: .semibold))
                    .foregroundStyle(i <= value ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.muted.opacity(0.5)))
                    .scaleEffect(i <= value ? 1.0 : 0.9)
                    .symbolEffect(.bounce, value: i <= value)
                    .onTapGesture { onTap?(i) }
                    .animation(Theme.bouncy.delay(Double(i) * 0.03), value: value)
            }
        }
        .sensoryFeedback(.selection, trigger: value)
    }
}

struct PerfumeCard: View {
    let perfume: Perfume
    var width: CGFloat = 158
    var body: some View {
        NavigationLink(value: Route.perfume(perfume.id)) {
            VStack(alignment: .leading, spacing: 10) {
                ZStack {
                    RadialGradient(colors: [Theme.gradient(for: perfume)[0].opacity(0.35), .clear], center: .center, startRadius: 4, endRadius: width * 0.7)
                    BottleView(perfume: perfume, animated: false)
                        .frame(height: width * 0.95)
                }
                .frame(width: width, height: width * 1.12)
                VStack(alignment: .leading, spacing: 2) {
                    Text(Catalog.shared.brandName(perfume).uppercased())
                        .font(Theme.label(10, .semibold)).tracking(1.2)
                        .foregroundStyle(Theme.gold)
                    Text(perfume.name)
                        .font(Theme.display(16))
                        .foregroundStyle(Theme.cream)
                        .lineLimit(1)
                    Text("\(perfume.mainAccord) · \(String(perfume.year))")
                        .font(Theme.label(12))
                        .foregroundStyle(Theme.muted)
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
            }
            .frame(width: width)
            .card()
        }
        .buttonStyle(PressableStyle())
    }
}

struct PerfumeRow: View {
    let perfume: Perfume
    var trailing: String? = nil
    var body: some View {
        NavigationLink(value: Route.perfume(perfume.id)) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(LinearGradient(colors: Theme.gradient(for: perfume).map { $0.opacity(0.25) }, startPoint: .topLeading, endPoint: .bottomTrailing))
                    BottleView(perfume: perfume, animated: false).frame(height: 50)
                }
                .frame(width: 58, height: 66)
                VStack(alignment: .leading, spacing: 3) {
                    Text(perfume.name).font(Theme.display(17)).foregroundStyle(Theme.cream).lineLimit(1)
                    Text("\(Catalog.shared.brandName(perfume)) · \(String(perfume.year))")
                        .font(Theme.label(13)).foregroundStyle(Theme.muted)
                    HStack(spacing: 4) {
                        ForEach(perfume.accords.prefix(3), id: \.name) { a in
                            Circle().fill(Theme.color(forAccord: a.name)).frame(width: 7, height: 7)
                        }
                        Text(perfume.accords.prefix(3).map(\.name).joined(separator: ", ").lowercased())
                            .font(Theme.label(11)).foregroundStyle(Theme.muted).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                if let trailing {
                    Text(trailing).font(Theme.label(12, .semibold)).foregroundStyle(Theme.gold)
                }
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.muted)
            }
            .padding(10)
            .card(18)
        }
        .buttonStyle(PressableStyle(scale: 0.98))
    }
}

struct EmptyState: View {
    let symbol: String
    let title: String
    let message: String
    @State private var pulse = false
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(Theme.accent)
                .scaleEffect(pulse ? 1.06 : 0.94)
                .onAppear { withAnimation(.easeInOut(duration: 1.6).repeatForever()) { pulse = true } }
            Text(title).font(Theme.display(22)).foregroundStyle(Theme.cream)
            Text(message).font(Theme.label(14)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
        }
        .padding(40)
        .frame(maxWidth: .infinity)
    }
}

struct HorizontalShelf: View {
    let perfumes: [Perfume]
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 14) {
                ForEach(perfumes) { p in
                    PerfumeCard(perfume: p)
                        .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                            content
                                .scaleEffect(phase.isIdentity ? 1 : 0.9)
                                .opacity(phase.isIdentity ? 1 : 0.6)
                                .rotation3DEffect(.degrees(phase.value * -12), axis: (x: 0, y: 1, z: 0))
                        }
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal, 20)
        }
        .scrollTargetBehavior(.viewAligned)
    }
}

/// Glassy circular icon button used in toolbars.
struct GlassIcon: View {
    let symbol: String
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Theme.cream)
            .frame(width: 38, height: 38)
            .background(.ultraThinMaterial, in: Circle())
            .overlay(Circle().strokeBorder(Theme.line))
    }
}

/// The only personal input on a perfume page: did you like it?
struct LikeRating: View {
    let perfumeId: String
    @Environment(UserStore.self) private var store
    @State private var burst = 0

    private static let words = ["Tap a star", "Not for me", "Meh", "It's OK", "I like it", "I love it"]

    var body: some View {
        let r = store.entry(perfumeId).rating
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Did you like it?").font(Theme.label(13, .semibold)).foregroundStyle(Theme.muted)
                Text(Self.words[r])
                    .font(Theme.display(20)).foregroundStyle(Theme.cream)
                    .contentTransition(.numericText())
                    .id(r)
                    .transition(.push(from: .bottom))
            }
            Spacer()
            StarRating(value: r, size: 24) { v in
                withAnimation(Theme.bouncy) { store.setRating(v, perfumeId) }
            }
        }
        .padding(16)
        .card()
        .sensoryFeedback(.selection, trigger: r)
        .animation(Theme.spring, value: r)
    }
}

/// Small celebratory burst when something gets five stars.
struct HeartBurst: View {
    let trigger: Int
    var body: some View {
        ZStack {
            ForEach(0..<8, id: \.self) { i in
                Image(systemName: i.isMultiple(of: 2) ? "heart.fill" : "sparkle")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.accent)
                    .keyframeAnimator(initialValue: BurstFrame(), trigger: trigger) { v, f in
                        v.offset(x: f.distance * cos(Double(i) / 8 * 2 * .pi), y: f.distance * sin(Double(i) / 8 * 2 * .pi))
                            .scaleEffect(f.scale)
                            .opacity(f.opacity)
                    } keyframes: { _ in
                        KeyframeTrack(\.distance) { SpringKeyframe(44, duration: 0.6, spring: .bouncy) }
                        KeyframeTrack(\.scale) {
                            CubicKeyframe(1.3, duration: 0.25)
                            CubicKeyframe(0.6, duration: 0.45)
                        }
                        KeyframeTrack(\.opacity) {
                            LinearKeyframe(1, duration: 0.1)
                            LinearKeyframe(1, duration: 0.35)
                            LinearKeyframe(0, duration: 0.3)
                        }
                    }
            }
        }
        .allowsHitTesting(false)
        .sensoryFeedback(.success, trigger: trigger)
    }
}

struct BurstFrame {
    var distance: Double = 0
    var scale: Double = 0.2
    var opacity: Double = 0
}

/// Have / Had / Want / Signature, plus a "wearing today" toggle once you own it.
struct ShelfButtons: View {
    let perfumeId: String
    @Environment(UserStore.self) private var store

    var body: some View {
        let owned = store.isOn(.have, perfumeId) || store.isOn(.signature, perfumeId)
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                ForEach(Shelf.allCases) { shelf in
                    let on = store.isOn(shelf, perfumeId)
                    Button {
                        withAnimation(Theme.bouncy) { store.toggle(shelf, perfumeId) }
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: on ? shelf.symbol : shelf.symbol.replacingOccurrences(of: ".fill", with: ""))
                                .font(.system(size: 17, weight: on ? .regular : .light))
                                .contentTransition(.symbolEffect(.replace))
                                .frame(height: 20)
                            Text(shelf.short).font(Theme.label(11))
                        }
                        .foregroundStyle(on ? Theme.ink : Theme.cream.opacity(0.85))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(on ? Theme.gold : Color.clear)
                        }
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(on ? Color.clear : Theme.cream.opacity(0.14), lineWidth: 0.75))
                    }
                    .buttonStyle(PressableStyle(scale: 0.96))
                    .sensoryFeedback(.impact(weight: .light), trigger: on)
                }
            }
            if owned {
                let worn = store.woreToday(perfumeId)
                Button {
                    withAnimation(Theme.bouncy) { store.toggleWoreToday(perfumeId) }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: worn ? "sparkles" : "drop")
                            .symbolEffect(.bounce, value: worn)
                        Text(worn ? "Wearing it today" : "I'm wearing this today")
                        Spacer()
                        let n = store.wearCount(perfumeId)
                        if n > 0 {
                            Text("Worn \(n)×").contentTransition(.numericText()).foregroundStyle(worn ? Theme.ink.opacity(0.7) : Theme.muted)
                        }
                    }
                    .font(Theme.label(14))
                    .foregroundStyle(worn ? Theme.ink : Theme.cream)
                    .padding(.horizontal, 14).padding(.vertical, 11)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(worn ? Theme.gold : Color.clear))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(worn ? Color.clear : Theme.cream.opacity(0.14), lineWidth: 0.75))
                }
                .buttonStyle(PressableStyle(scale: 0.97))
                .sensoryFeedback(.success, trigger: worn)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(Theme.spring, value: owned)
    }
}
