import UIKit
import Vision
import CoreImage

/// Lifts a product photo off its white studio background. Returns nil when the result wouldn't be clean, and the photo stays on a tile.
enum Cutout {
    static func make(_ photo: UIImage) -> UIImage? { flood(photo) ?? lifted(photo) }

    /// Clear and silver bottles blend into white, so iOS's own subject lifting gets a try. (Not available in the simulator.)
    private static func lifted(_ photo: UIImage) -> UIImage? {
        guard let cg = photo.cgImage else { return nil }
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: cg)
        guard (try? handler.perform([request])) != nil, let found = request.results?.first, !found.allInstances.isEmpty,
              let buffer = try? found.generateMaskedImage(ofInstances: found.allInstances, from: handler, croppedToInstancesExtent: true) else { return nil }
        let image = CIImage(cvPixelBuffer: buffer)
        guard image.extent.height > CGFloat(cg.height) * 0.35, let out = CIContext().createCGImage(image, from: image.extent) else { return nil }
        return UIImage(cgImage: out)
    }

    private static func flood(_ photo: UIImage) -> UIImage? {
        guard let cg = photo.cgImage else { return nil }
        let k = min(1, 640 / CGFloat(max(cg.width, cg.height)))
        let w = Int(CGFloat(cg.width) * k), h = Int(CGFloat(cg.height) * k)
        guard w > 40, h > 40, let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let raw = ctx.data else { return nil }
        ctx.setFillColor(UIColor.white.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        let px = raw.bindMemory(to: UInt8.self, capacity: w * h * 4)
        var low = [Int](repeating: 0, count: w * h), spread = low
        for i in 0..<(w * h) {
            let r = Int(px[i * 4]), g = Int(px[i * 4 + 1]), b = Int(px[i * 4 + 2])
            low[i] = min(r, g, b); spread[i] = max(r, g, b) - low[i]
        }
        // Flood in from the edges: white, then the faint grey of a studio shadow as long as it changes gently.
        var out = [Bool](repeating: false, count: w * h), stack: [Int] = []
        var edge = 0, white = 0
        func seed(_ i: Int) { edge += 1; if low[i] >= 240 { white += 1; if !out[i] { out[i] = true; stack.append(i) } } }
        for x in 0..<w { seed(x); seed((h - 1) * w + x) }
        for y in 0..<h { seed(y * w); seed(y * w + w - 1) }
        guard Double(white) > Double(edge) * 0.85 else { return nil }
        while let i = stack.popLast() {
            let x = i % w, y = i / w
            for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let nx = x + dx, ny = y + dy
                guard nx >= 0, ny >= 0, nx < w, ny < h else { continue }
                let j = ny * w + nx
                guard !out[j] else { continue }
                if low[j] >= 247 || (low[j] >= 222 && spread[j] <= 10 && abs(low[j] - low[i]) <= 3) { out[j] = true; stack.append(j) }
            }
        }
        // Must be one solid object of a sensible size, otherwise the flood leaked into a pale bottle.
        var x0 = w, x1 = 0, y0 = h, y1 = 0, kept = 0, solid = 0.0, rows = 0.0
        for y in 0..<h {
            var a = w, b = -1, n = 0
            for x in 0..<w where !out[y * w + x] { a = min(a, x); b = x; n += 1 }
            guard n > 3 else { continue }
            x0 = min(x0, a); x1 = max(x1, b); y0 = min(y0, y); y1 = max(y1, y)
            kept += n; solid += Double(n) / Double(b - a + 1); rows += 1
        }
        guard rows > 0, x1 > x0, Double(kept) > Double(w * h) * 0.05, solid / rows > 0.86, Double(y1 - y0) > Double(h) * 0.35 else { return nil }
        // Clear glass at the foot of a bottle gets nibbled; bottles stand flat, so close each of the lowest rows.
        for y in (y1 - (y1 - y0) * 18 / 100)...y1 {
            var a = w, b = -1
            for x in 0..<w where !out[y * w + x] { a = min(a, x); b = x }
            guard b > a else { continue }
            for x in a...b { out[y * w + x] = false }
        }
        for i in 0..<(w * h) {
            if out[i] { for c in 0..<4 { px[i * 4 + c] = 0 }; continue }
            let x = i % w, y = i / w
            var touching = false
            for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)] {
                let nx = x + dx, ny = y + dy
                if nx >= 0, ny >= 0, nx < w, ny < h, out[ny * w + nx] { touching = true; break }
            }
            guard touching else { continue }
            // Remove the white that bled into the outline.
            let a = min(1, Double(255 - low[i]) / 90)
            for c in 0..<3 { px[i * 4 + c] = UInt8(max(0, min(255 * a, Double(px[i * 4 + c]) - 255 * (1 - a)))) }
            px[i * 4 + 3] = UInt8(255 * a)
        }
        let box = CGRect(x: max(0, x0 - 1), y: max(0, y0 - 1), width: x1 - x0 + 3, height: y1 - y0 + 3)
        return ctx.makeImage()?.cropping(to: box).map { UIImage(cgImage: $0) }
    }
}
