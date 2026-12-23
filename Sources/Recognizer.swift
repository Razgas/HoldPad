import Foundation
import CoreGraphics

/// Compares a drawn stroke with taught samples. Position and size do not matter; direction and tilt do,
/// except for closed shapes (a circle may start anywhere and go either way round).
enum Recognizer {
    static let count = 48
    static let matchLimit: CGFloat = 0.13
    static let ambiguityGap: CGFloat = 0.02

    static func length(_ p: [CGPoint]) -> CGFloat { zip(p, p.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) } }

    static func resample(_ pts: [CGPoint]) -> [CGPoint] {
        let total = length(pts)
        guard pts.count > 1, total > 0 else { return [] }
        let step = total / CGFloat(count - 1)
        var out = [pts[0]], prev = pts[0], acc: CGFloat = 0, i = 1
        while i < pts.count && out.count < count {
            let d = hypot(pts[i].x - prev.x, pts[i].y - prev.y)
            if d > 0, acc + d >= step {
                let t = (step - acc) / d
                let q = CGPoint(x: prev.x + t * (pts[i].x - prev.x), y: prev.y + t * (pts[i].y - prev.y))
                out.append(q); prev = q; acc = 0
            } else { acc += d; prev = pts[i]; i += 1 }
        }
        while out.count < count { out.append(pts.last!) }
        return out
    }

    static func normalize(_ pts: [CGPoint]) -> [CGPoint] {
        let r = resample(pts)
        guard !r.isEmpty else { return [] }
        let xs = r.map(\.x), ys = r.map(\.y)
        let scale = max(xs.max()! - xs.min()!, ys.max()! - ys.min()!)
        guard scale > 0 else { return [] }
        let cx = xs.reduce(0, +) / CGFloat(r.count), cy = ys.reduce(0, +) / CGFloat(r.count)
        return r.map { CGPoint(x: ($0.x - cx) / scale, y: ($0.y - cy) / scale) }
    }

    static func isClosed(_ n: [CGPoint]) -> Bool {
        guard let a = n.first, let b = n.last else { return false }
        return hypot(a.x - b.x, a.y - b.y) < 0.3
    }

    private static func mean(_ a: [CGPoint], _ b: [CGPoint], shift: Int = 0) -> CGFloat {
        var s: CGFloat = 0
        for i in 0..<count { let q = b[(i + shift) % count]; s += hypot(a[i].x - q.x, a[i].y - q.y) }
        return s / CGFloat(count)
    }

    static func distance(_ a: [CGPoint], _ b: [CGPoint]) -> CGFloat {
        let a = normalize(a), b = normalize(b)
        guard a.count == count, b.count == count else { return .infinity }
        guard isClosed(a), isClosed(b) else { return mean(a, b) }
        let r = Array(b.reversed())
        return (0..<count).reduce(CGFloat.infinity) { min($0, mean(a, b, shift: $1), mean(a, r, shift: $1)) }
    }

    static func distance(_ stroke: [CGPoint], to shape: PadShape) -> CGFloat {
        shape.samples.map { distance(stroke, $0) }.min() ?? .infinity
    }

    static func match(_ stroke: [CGPoint], in shapes: [PadShape]) -> PadShape? {
        let ranked = shapes.filter(\.enabled).map { ($0, distance(stroke, to: $0)) }.sorted { $0.1 < $1.1 }
        guard let best = ranked.first, best.1 < matchLimit else { return nil }
        if ranked.count > 1, ranked[1].1 - best.1 < ambiguityGap { return nil }
        return best.0
    }
}
