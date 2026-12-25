import SwiftUI

enum FlaconShape: Int, CaseIterable {
    case column, square, round, faceted, tall, shoulder
    /// Width, height and depth of the model, in canvas heights. Must match the Blender scene.
    var size: (w: CGFloat, h: CGFloat, d: CGFloat) {
        switch self {
        case .column: (0.36, 0.54, 0.17)
        case .square: (0.45, 0.46, 0.24)
        case .round: (0.47, 0.50, 0.17)
        case .faceted: (0.43, 0.52, 0.19)
        case .tall: (0.27, 0.60, 0.27)
        case .shoulder: (0.40, 0.55, 0.20)
        }
    }
    var turns: Bool { self != .tall }
}
enum CapStyle: Int, CaseIterable {
    case block, sphere, cylinder, faceted, stone
    var turns: Bool { self == .block || self == .faceted }
}

/// Colours Aurae's Blender-rendered bottles. Each render stores light from the glass, light from the liquid and coverage
/// in separate channels, so any liquid and any metal can be mixed in without rendering again.
/// The models are Aurae's own generic shapes, not copies of any brand's bottle.
enum Studio {
    static let step = 4.0, frames = 8
    static let maxAngle = step * Double(frames - 1)
    private static let foot: CGFloat = 0.075

    struct Look: Hashable {
        let shape: FlaconShape, cap: CapStyle, top: Int, bottom: Int, tone: String
        let ramp: [[Double]]
        func hash(into h: inout Hasher) { h.combine(key) }
        static func == (a: Look, b: Look) -> Bool { a.key == b.key }
        var key: String { "\(shape.rawValue).\(cap.rawValue).\(top).\(bottom).\(tone)" }
    }

    static func look(_ shape: FlaconShape, _ cap: CapStyle, _ liquid: [Color], _ tone: CapTone) -> Look {
        let ramp: [[Double]], name: String
        switch tone {
        case .gold: ramp = [[0.10, 0.05, 0.02], [0.80, 0.58, 0.32], [1, 0.95, 0.82]]; name = "g"
        case .silver: ramp = [[0.05, 0.05, 0.06], [0.62, 0.63, 0.66], [1, 1, 1]]; name = "s"
        case .black: ramp = [[0, 0, 0], [0.13, 0.13, 0.14], [0.85, 0.85, 0.87]]; name = "b"
        case .tinted(let r, let g, let b):
            ramp = [[r * 0.12, g * 0.12, b * 0.12], [r * 0.9, g * 0.9, b * 0.9], [0.5 + r / 2, 0.5 + g / 2, 0.5 + b / 2]]
            name = "\(Int(r * 32))-\(Int(g * 32))-\(Int(b * 32))"
        }
        return Look(shape: shape, cap: cap, top: rgb(liquid.first ?? Theme.gold), bottom: rgb(liquid.count > 1 ? liquid[1] : liquid.first ?? Theme.copper), tone: name, ramp: ramp)
    }

    private static func rgb(_ c: Color) -> Int {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(c).getRed(&r, green: &g, blue: &b, alpha: &a)
        func q(_ v: CGFloat) -> Int { Int(max(0, min(1, v)) * 255) }
        return q(r) << 16 | q(g) << 8 | q(b)
    }

    // MARK: Cache

    private static let done: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.totalCostLimit = 90 << 20; return c }()
    static func cached(_ l: Look, _ i: Int) -> UIImage? { done.object(forKey: "\(l.key)#\(i)" as NSString) }

    static func image(_ l: Look, _ i: Int) -> UIImage? {
        if let hit = cached(l, i) { return hit }
        guard let img = compose(l, i) else { return nil }
        done.setObject(img, forKey: "\(l.key)#\(i)" as NSString, cost: Int(img.size.width * img.size.height) * 4)
        return img
    }

    // MARK: Mixing

    private final class Layer { let px: [UInt8]; let w: Int; let h: Int; init(_ p: [UInt8], _ w: Int, _ h: Int) { px = p; self.w = w; self.h = h } }
    private static let layers: NSCache<NSString, Layer> = { let c = NSCache<NSString, Layer>(); c.countLimit = 14; return c }()
    /// Lists reuse the same few models, so decoded layers are kept for a while.
    private static func layer(_ name: String) -> Layer? {
        if let l = layers.object(forKey: name as NSString) { return l }
        guard let l = decode(name) else { return nil }
        layers.setObject(l, forKey: name as NSString)
        return l
    }
    private static func decode(_ name: String) -> Layer? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "webp"),
              let src = CGImageSourceCreateWithURL(url as CFURL, nil), let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        let w = cg.width, h = cg.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let ok = px.withUnsafeMutableBytes { raw -> Bool in
            // The image's own colour space: these are measurements, not colours, and must not be converted.
            guard let space = cg.colorSpace, let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                                                space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            ctx.setBlendMode(.copy)
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return ok ? Layer(px, w, h) : nil
    }

    private static func compose(_ l: Look, _ i: Int) -> UIImage? {
        guard let body = layer("body-\(l.shape)-\(l.shape.turns ? i : 0)"), let cap = layer("cap-\(l.cap)-\(l.cap.turns ? i : 0)"),
              cap.w == body.w, cap.h == body.h else { return nil }
        let w = body.w, h = body.h
        var ramp = [Int](repeating: 0, count: 256 * 3)
        for v in 0..<256 {
            let x = Double(v) / 255
            for c in 0..<3 {
                let y = x < 0.5 ? l.ramp[0][c] * (1 - 2 * x) + l.ramp[1][c] * 2 * x : l.ramp[1][c] * (2 - 2 * x) + l.ramp[2][c] * (2 * x - 1)
                ramp[v * 3 + c] = Int(min(1, y) * 255)
            }
        }
        let shift = Int(((0.62 - (foot + l.shape.size.h)) * CGFloat(h) * 0.993).rounded())
        var out = [UInt8](repeating: 0, count: w * h * 4)
        body.px.withUnsafeBufferPointer { b in cap.px.withUnsafeBufferPointer { k in out.withUnsafeMutableBufferPointer { o in ramp.withUnsafeBufferPointer { m in
            for y in 0..<h {
                let t = max(0, min(255, (y * 256 / h - 102) * 2))
                func mix(_ s: Int) -> Int { (((l.top >> s) & 255) * (255 - t) + ((l.bottom >> s) & 255) * t) / 255 }
                let tr = mix(16), tg = mix(8), tb = mix(0)
                let cy = y - shift
                for x in 0..<w {
                    let p = (y * w + x) * 4
                    var a = Int(b[p + 2]), r = 0, g = 0, bl = 0
                    if a > 0 {
                        let base = Int(b[p]), d = Int(b[p + 1])
                        r = min(255, base + d * tr / 255); g = min(255, base + d * tg / 255); bl = min(255, base + d * tb / 255)
                        a = max(a, max(r, max(g, bl)))
                    }
                    if cy >= 0, cy < h {
                        let q = (cy * w + x) * 4, ca = Int(k[q + 2])
                        if ca > 0 {
                            let v = Int(k[q]) * 3, inv = 255 - ca
                            r = (r * inv + m[v] * ca) / 255; g = (g * inv + m[v + 1] * ca) / 255; bl = (bl * inv + m[v + 2] * ca) / 255
                            a = ca + a * inv / 255
                        }
                    }
                    o[p] = UInt8(min(r, a)); o[p + 1] = UInt8(min(g, a)); o[p + 2] = UInt8(min(bl, a)); o[p + 3] = UInt8(min(255, a))
                }
            }
        } } } }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let data = CGDataProvider(data: Data(out) as CFData),
              let cg = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: space,
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// A 3D bottle. Moving ones sway gently, follow the phone's tilt and can be turned with a finger; still ones hold a three-quarter pose.
struct StudioBottle: View {
    let look: Studio.Look
    let title: String
    let subtitle: String
    var moving = false
    var interactive = false
    /// Drawn at once instead of off the main thread, for share images.
    var instant = false

    @AppStorage(Look.motion) private var motionOn = true
    @Environment(\.accessibilityReduceMotion) private var reduce
    @ObservedObject private var tilt = TiltMotion.shared
    @State private var frames: [Int: UIImage] = [:]
    @State private var loaded: String?
    @State private var born = Date.now
    @State private var drag: Double = 0
    @State private var release: (from: Double, at: Date)?

    private static let pose = -16.0
    private var alive: Bool { moving && motionOn && !reduce }

    var body: some View {
        GeometryReader { g in
            if alive {
                TimelineView(.animation(minimumInterval: 1 / 30)) { t in bottle(angle(t.date), g.size) }
            } else {
                bottle(max(-Studio.maxAngle, min(Studio.maxAngle, Self.pose + drag)), g.size)
            }
        }
        .aspectRatio(0.62, contentMode: .fit)
        .contentShape(Rectangle())
        .gesture(interactive ? turn : nil)
        .onAppear { born = .now; if interactive { tilt.start() } }
        .onDisappear { if interactive { tilt.stop() } }
        .task(id: look.key + (alive || interactive ? "all" : "one")) { await load() }
    }

    private func angle(_ now: Date) -> Double {
        let t = now.timeIntervalSince(born)
        var a = -6 + 9 * sin(t * 0.75)
        a += 30 * exp(-2.4 * t) * cos(3.2 * t)      // turns into place when it appears
        if interactive { a += tilt.roll * 34 }
        if let r = release { let s = now.timeIntervalSince(r.at); a += r.from * exp(-3.4 * s) * cos(7 * s) } else { a += drag }
        return max(-Studio.maxAngle, min(Studio.maxAngle, a))
    }

    private var turn: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { v in
                guard abs(v.translation.width) > abs(v.translation.height) || drag != 0 else { return }
                release = nil; drag = v.translation.width / 4
            }
            .onEnded { _ in release = (drag, .now); drag = 0 }
    }

    private func load() async {
        let wanted = alive || interactive ? Array(0..<Studio.frames) : [Int(abs(Self.pose) / Studio.step)]
        let l = look
        // First the frame in view, then the rest of the turn.
        for i in wanted.sorted(by: { abs($0 - 4) < abs($1 - 4) }) {
            let img = await Task.detached(priority: .userInitiated) { Studio.image(l, i) }.value
            guard !Task.isCancelled else { return }
            if loaded != l.key { frames = [:]; loaded = l.key }
            frames[i] = img
        }
    }

    private func frame(_ i: Int) -> UIImage? {
        if loaded == look.key, let f = frames[i] { return f }
        return instant ? Studio.image(look, i) : Studio.cached(look, i) ?? frames[i]
    }

    private func bottle(_ angle: Double, _ size: CGSize) -> some View {
        let at = abs(angle) / Studio.step, i = min(Studio.frames - 1, Int(at)), f = at - Double(i)
        let dims = look.shape.size, h = size.height
        let a = frame(i) ?? frames.values.first, b = f > 0.02 && i + 1 < Studio.frames ? frame(i + 1) : nil
        return ZStack {
            Ellipse().fill(RadialGradient(colors: [.black.opacity(0.62), .black.opacity(0.2), .clear], center: .center, startRadius: 0, endRadius: h * dims.w * 0.72))
                .frame(width: h * dims.w * 1.44, height: h * dims.w * 1.44).scaleEffect(y: 0.13)
                .position(x: size.width / 2, y: h * 0.932)
            if let a {
                ZStack {
                    Image(uiImage: a).resizable().interpolation(.high)
                    if let b { Image(uiImage: b).resizable().interpolation(.high).opacity(f) }
                }
                .scaleEffect(x: angle < 0 ? -1 : 1)
                Group {
                    if look.shape.turns {
                        label(h, dims).modifier(PlateOnGlass(angle: angle, dims: dims, canvas: size))
                    } else {
                        wrapped(angle, dims, size)
                    }
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.3), value: a == nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) by \(subtitle)")
    }

    // MARK: Label

    /// A paper label curved around the round bottle: drawn as narrow strips, each placed where the glass really is.
    private func wrapped(_ angle: Double, _ d: (w: CGFloat, h: CGFloat, d: CGFloat), _ size: CGSize) -> some View {
        Canvas { ctx, canvas in
            guard let sym = ctx.resolveSymbol(id: 0) else { return }
            let r = d.w / 2 + 0.001, half = (sym.size.width / canvas.height) / 2 / r, tall = sym.size.height / canvas.height
            let mid = BottleLens.foot + d.h * 0.42, turn = angle * .pi / 180, n = 18
            func at(_ u: CGFloat, _ v: CGFloat) -> CGPoint {
                let a = (u - 0.5) * 2 * half + turn
                return BottleLens.project(x: r * sin(a), y: -r * cos(a), z: mid + (0.5 - v) * tall, in: canvas)
            }
            for i in 0..<n {
                let u0 = CGFloat(i) / CGFloat(n), u1 = CGFloat(i + 1) / CGFloat(n)
                let a = at(u0, 0), b = at(u1, 0), c = at(u0, 1), x0 = u0 * sym.size.width, dx = sym.size.width / CGFloat(n), dy = sym.size.height
                let m = CGAffineTransform(a: (b.x - a.x) / dx, b: (b.y - a.y) / dx, c: (c.x - a.x) / dy, d: (c.y - a.y) / dy, tx: 0, ty: 0)
                var s = ctx
                s.translateBy(x: a.x, y: a.y)
                s.concatenate(m)
                s.translateBy(x: -x0, y: 0)
                let strip = Path(CGRect(x: x0, y: 0, width: dx + (i == n - 1 ? 0 : dx * 0.12), height: dy))
                s.clip(to: strip)
                s.draw(sym, at: .zero, anchor: .topLeading)
                let away = 1 - cos(((u0 + u1) / 2 - 0.5) * 2 * half + turn)
                s.fill(strip, with: .color(.black.opacity(min(0.5, Double(away) * 0.75))))
            }
        } symbols: {
            label(size.height, d, shadow: false).tag(0)
        }
    }

    private var dark: Bool { look.tone == "b" }
    private func label(_ h: CGFloat, _ d: (w: CGFloat, h: CGFloat, d: CGFloat), shadow: Bool = true) -> some View {
        let k = h / 300, w = d.w * h * (look.shape == .tall ? 0.72 : 0.62)
        let ink = dark ? Color(red: 0.93, green: 0.90, blue: 0.85) : Color(red: 0.13, green: 0.10, blue: 0.12)
        let paper = dark ? Color(red: 0.07, green: 0.07, blue: 0.08) : Color(red: 0.965, green: 0.945, blue: 0.915)
        return Group {
            if h > 95 {
                VStack(spacing: 2.5 * k) {
                    Text(title).font(.custom(Typeface.display, fixedSize: 13 * k)).lineLimit(3).minimumScaleFactor(0.5).multilineTextAlignment(.center)
                    Text(subtitle).font(.system(size: 6 * k, weight: .medium)).lineLimit(1).minimumScaleFactor(0.5).opacity(0.72)
                }
                .foregroundStyle(ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 5 * k).padding(.vertical, 7 * k)
                .frame(width: w)
            } else {
                // Too small to read: suggest the lettering instead of cramming it in.
                VStack(spacing: h * 0.018) {
                    Capsule().frame(width: w * 0.56, height: max(0.8, h * 0.014))
                    Capsule().frame(width: w * 0.34, height: max(0.6, h * 0.009)).opacity(0.6)
                }
                .foregroundStyle(ink.opacity(0.75))
                .frame(width: w, height: h * 0.105)
            }
        }
        .background {
            RoundedRectangle(cornerRadius: 1.6 * k).fill(LinearGradient(colors: [paper, paper.opacity(0.94)], startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 1.2 * k).strokeBorder(ink.opacity(0.22), lineWidth: 0.6 * k).padding(2.4 * k))
                .shadow(color: .black.opacity(shadow ? 0.35 : 0), radius: 2 * k, y: 1.2 * k)
        }
    }
}

/// The Blender camera, so anything drawn over a render lines up with it. Units are canvas heights; the bottle stands on z = foot.
enum BottleLens {
    static let foot: CGFloat = 0.075
    private static let distance: CGFloat = 0.5 / (12 / 85), pitch: CGFloat = 7 * .pi / 180
    static func project(x: CGFloat, y: CGFloat, z: CGFloat, in canvas: CGSize) -> CGPoint {
        let v = z - 0.5
        let depth = distance + y * cos(pitch) - v * sin(pitch), k = distance / depth
        return CGPoint(x: canvas.width / 2 + x * k * canvas.height, y: canvas.height / 2 - (y * sin(pitch) + v * cos(pitch)) * k * canvas.height)
    }
}

/// Lays a flat label on the front of the bottle, turning and foreshortening exactly as the glass does.
struct PlateOnGlass: GeometryEffect {
    let angle: Double
    let dims: (w: CGFloat, h: CGFloat, d: CGFloat)
    let canvas: CGSize

    func effectValue(size: CGSize) -> ProjectionTransform {
        guard size.width > 0, size.height > 0, canvas.height > 0 else { return ProjectionTransform() }
        let a = CGFloat(angle * .pi / 180), w = size.width / canvas.height, t = size.height / canvas.height, mid = BottleLens.foot + dims.h * 0.42
        func at(_ u: CGFloat, _ v: CGFloat) -> CGPoint {
            let x = (u - 0.5) * w, y = -dims.d / 2 - 0.001
            return BottleLens.project(x: x * cos(a) - y * sin(a), y: x * sin(a) + y * cos(a), z: mid + (0.5 - v) * t, in: canvas)
        }
        // The projective map that takes the label's own rectangle to those four corners.
        let p0 = at(0, 0), p1 = at(1, 0), p2 = at(1, 1), p3 = at(0, 1)
        let dx1 = p1.x - p2.x, dy1 = p1.y - p2.y, dx2 = p3.x - p2.x, dy2 = p3.y - p2.y
        let sx = p0.x - p1.x + p2.x - p3.x, sy = p0.y - p1.y + p2.y - p3.y, den = dx1 * dy2 - dx2 * dy1
        guard abs(den) > 1e-9 else { return ProjectionTransform() }
        let g = (sx * dy2 - dx2 * sy) / den, k = (dx1 * sy - sx * dy1) / den
        var m = ProjectionTransform()
        m.m11 = (p1.x - p0.x + g * p1.x) / size.width;  m.m12 = (p1.y - p0.y + g * p1.y) / size.width;  m.m13 = g / size.width
        m.m21 = (p3.x - p0.x + k * p3.x) / size.height; m.m22 = (p3.y - p0.y + k * p3.y) / size.height; m.m23 = k / size.height
        m.m31 = p0.x; m.m32 = p0.y; m.m33 = 1
        return m
    }
}
