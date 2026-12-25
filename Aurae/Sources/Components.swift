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
        VStack(spacing: 4) {
            ForEach(Array(accords.prefix(limit).enumerated()), id: \.element.name) { index, accord in
                NavigationLink(value: Route.accord(accord.name)) {
                    AccordLine(name: accord.name, fraction: grown ? Double(accord.strength) / 100 : 0, delay: Double(index) * 0.05)
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle(scale: 0.99))
            }
        }
        .onAppear { grown = true }
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    private func rows(_ subviews: Subviews, width: CGFloat) -> [[(Int, CGSize)]] {
        var rows: [[(Int, CGSize)]] = [[]]
        var x: CGFloat = 0
        for (i, v) in subviews.enumerated() {
            let s = v.sizeThatFits(.unspecified)
            let needed = rows[rows.count - 1].isEmpty ? s.width : x + spacing + s.width
            if needed > width + 0.5, !rows[rows.count - 1].isEmpty {
                rows.append([(i, s)])
                x = s.width
            } else {
                rows[rows.count - 1].append((i, s))
                x = needed
            }
        }
        return rows
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 10_000
        let r = rows(subviews, width: width)
        let height = r.reduce(0) { $0 + ($1.map(\.1.height).max() ?? 0) } + spacing * CGFloat(max(0, r.count - 1))
        let used = r.map { row in row.reduce(0) { $0 + $1.1.width } + spacing * CGFloat(max(0, row.count - 1)) }.max() ?? 0
        return CGSize(width: proposal.width ?? used, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(subviews, width: bounds.width) {
            var x = bounds.minX
            let h = row.map(\.1.height).max() ?? 0
            for (i, s) in row {
                subviews[i].place(at: CGPoint(x: x, y: y + (h - s.height) / 2), proposal: ProposedViewSize(s))
                x += s.width + spacing
            }
            y += h + spacing
        }
    }
}

struct NoteChip: View {
    let note: Note
    var large = false
    var body: some View {
        NavigationLink(value: Route.note(note.id)) {
            HStack(spacing: 8) {
                ScentObject(art: Sculpture.note(note.name), color: Theme.color(forFamily: note.family), size: large ? 44 : 30)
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

extension Double {
    /// "4" or "4.5"
    var stars: String { truncatingRemainder(dividingBy: 1) == 0 ? String(Int(self)) : String(format: "%.1f", self) }
}

/// Five stars showing a rating in halves.
struct StarsLine: View {
    let value: Double
    var size: CGFloat = 9
    var spacing: CGFloat = 2
    var color: Color = Theme.gold
    var showsEmpty = false
    static func symbol(_ i: Int, _ value: Double) -> String {
        value >= Double(i) ? "star.fill" : (value >= Double(i) - 0.5 ? "star.leadinghalf.filled" : "star")
    }
    var body: some View {
        HStack(spacing: spacing) {
            ForEach(1...5, id: \.self) { i in
                if showsEmpty || value > Double(i) - 1 {
                    Image(systemName: Self.symbol(i, value)).foregroundStyle(value > Double(i) - 1 ? color : Theme.muted)
                }
            }
        }
        .font(.system(size: size))
        .accessibilityElement().accessibilityLabel("\(value.stars) stars")
    }
}

/// Tap the left or right half of a star, or slide across them.
struct StarRating: View {
    let value: Double
    var size: CGFloat = 26
    var onTap: ((Double) -> Void)? = nil
    var onSlide: ((Double) -> Void)? = nil
    private var cell: CGFloat { size + 9 }

    private func rating(at x: CGFloat) -> Double { min(5, max(0.5, (Double(x / cell) * 2).rounded(.up) / 2)) }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(1...5, id: \.self) { i in
                let on = value > Double(i) - 1
                Image(systemName: StarsLine.symbol(i, value))
                    .font(.system(size: size, weight: .semibold))
                    .foregroundStyle(on ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.muted.opacity(0.5)))
                    .scaleEffect(on ? 1.0 : 0.9)
                    .symbolEffect(.bounce, value: on)
                    .frame(width: cell, height: 44)
                    .animation(Theme.bouncy.delay(Double(i) * 0.02), value: value)
            }
        }
        .contentShape(Rectangle())
        .gesture(SpatialTapGesture().onEnded { onTap?(rating(at: $0.location.x)) })
        .simultaneousGesture(DragGesture(minimumDistance: 10).onChanged { g in
            if abs(g.translation.width) > abs(g.translation.height) { onSlide?(rating(at: g.location.x)) }
        })
        .sensoryFeedback(.selection, trigger: value)
        .accessibilityElement()
        .accessibilityLabel("Your rating")
        .accessibilityValue(value == 0 ? "Not rated" : "\(value.stars) stars")
        .accessibilityAdjustableAction { d in
            switch d {
            case .increment: onSlide?(min(5, value + 0.5))
            case .decrement: onSlide?(max(0.5, value - 0.5))
            @unknown default: break
            }
        }
    }
}

struct PerfumeCard: View {
    let perfume: Perfume
    var width: CGFloat = 158
    var body: some View {
        let route = Route.perfume(perfume.id)
        NavigationLink(value: route) {
            ScentCard(name: perfume.name, house: Catalog.shared.brandName(perfume), detail: "\(perfume.mainAccord), \(String(perfume.year))",
                      colors: Theme.gradient(for: perfume), width: width) { BottleView(perfume: perfume, animated: false) }
        }
        .buttonStyle(ZoomStyle(route: route))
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
private struct BareIconsKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// Inside a system toolbar, which already draws its own button shape.
    var bareIcons: Bool { get { self[BareIconsKey.self] } set { self[BareIconsKey.self] = newValue } }
}

struct GlassIcon: View {
    let symbol: String
    @Environment(\.bareIcons) private var bare
    var body: some View {
        if bare {
            Image(systemName: symbol).font(.system(size: 16, weight: .medium)).foregroundStyle(Theme.cream).frame(width: 32, height: 32)
        } else { circle }
    }
    private var circle: some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Theme.cream)
            .frame(width: 38, height: 38)
            .background(.ultraThinMaterial, in: Circle())
    }
}

/// The only personal input on a perfume page: did you like it?
struct LikeRating: View {
    let perfumeId: String
    @Environment(UserStore.self) private var store
    @State private var burst = 0

    private static let words = ["Tap a star", "Can't stand it", "Not for me", "Not great", "Meh", "Nearly OK", "It's OK", "Quite nice", "I like it", "Really like it", "I love it"]

    var body: some View {
        let r = store.entry(perfumeId).rating
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Did you like it?").font(Theme.label(13, .semibold)).foregroundStyle(Theme.muted)
                Text(Self.words[min(10, Int(r * 2))])
                    .font(Theme.display(20)).foregroundStyle(Theme.cream).lineLimit(1).minimumScaleFactor(0.7)
                    .contentTransition(.numericText())
                    .id(r)
                    .transition(.push(from: .bottom))
            }
            Spacer()
            StarRating(value: r, size: 24, onTap: { v in
                withAnimation(Theme.bouncy) { store.setRating(v, perfumeId) }
            }, onSlide: { v in
                withAnimation(Theme.bouncy) { store.setRating(v, perfumeId, toggles: false) }
            })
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
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(on ? Theme.gold : Color.clear)
                        }
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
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
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(worn ? Theme.gold : Color.clear))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(worn ? Color.clear : Theme.cream.opacity(0.14), lineWidth: 0.75))
                }
                .buttonStyle(PressableStyle(scale: 0.97))
                .sensoryFeedback(.success, trigger: worn)
                .transition(.move(edge: .top).combined(with: .opacity))
                OriginalOrCopy(copy: Binding(get: { store.isCopy(perfumeId) }, set: { v in withAnimation(Theme.spring) { store.setCopy(v, perfumeId) } }))
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(Theme.spring, value: owned)
    }
}

/// A scent's colour as a small lit sphere.
struct AuraOrb: View {
    let color: Color
    var body: some View {
        GeometryReader { g in
            Circle().fill(color)
                .overlay(Circle().fill(RadialGradient(colors: [.white.opacity(0.55), .clear], center: UnitPoint(x: 0.32, y: 0.26), startRadius: 0, endRadius: g.size.width * 0.5)))
                .overlay(Circle().fill(RadialGradient(colors: [.clear, .black.opacity(0.42)], center: UnitPoint(x: 0.36, y: 0.30), startRadius: g.size.width * 0.3, endRadius: g.size.width * 0.85)))
        }
        .aspectRatio(1, contentMode: .fit)
    }
}
