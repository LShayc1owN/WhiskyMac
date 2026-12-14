// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics

enum SuggestionBubbleMotion {
    static let period = 6.0

    struct Frame {
        let body: CGPath
        let tail: [CGPath]
    }

    private static let center = CGPoint(x: 12.16, y: 10.21)
    private static let radiusX: CGFloat = 8.05
    private static let radiusY: CGFloat = 5.51
    private static let tail = [dot(5.70, 19.88, 1.15), dot(3.03, 22.23, 0.70)]

    private struct Puff {
        let x: CGFloat
        let y: CGFloat
        let radius: CGFloat
    }

    static func frame(phase: Double) -> Frame {
        let advance = (phase - floor(phase)) * 2 * Double.pi
        let puffs = orbitingPuffs(advance: advance)
        let sampleCount = 96
        let points = (0..<sampleCount).map { index in
            point(at: Double(index) * 2 * Double.pi / Double(sampleCount), puffs: puffs)
        }
        return Frame(body: smoothLoop(through: points), tail: tail)
    }

    private static func orbitingPuffs(advance: Double) -> [Puff] {
        let offsets = [0.0, 0.78, 1.51, 2.41, 3.18, 3.96, 4.61, 5.43]
        let sizes: [CGFloat] = [3.12, 2.64, 3.28, 2.81, 3.19, 2.74, 3.30, 2.84]
        return zip(offsets, sizes).map { offset, size in
            let angle = offset + advance
            // Stagger the radius cycle while keeping every puff on the same orbit.
            let sizeFactor = 1 + 0.17 * sin(2 * advance - 3 * offset)
            return Puff(x: 7.16 * cos(angle), y: 4.17 * sin(angle), radius: size * sizeFactor)
        }
    }

    private static func point(at angle: Double, puffs: [Puff]) -> CGPoint {
        let x = CGFloat(cos(angle)), y = CGFloat(sin(angle))
        let horizontal = x / radiusX, vertical = y / radiusY
        var radius = 1 / sqrt(horizontal * horizontal + vertical * vertical)
        // The fixed elliptical core joins the traveling circles into a single silhouette.
        let join: CGFloat = 0.42
        for puff in puffs {
            let alongRay = puff.x * x + puff.y * y
            let acrossRay = puff.x * y - puff.y * x
            let discriminant = puff.radius * puff.radius - acrossRay * acrossRay
            guard discriminant > 0 else { continue }
            let candidate = alongRay + sqrt(discriminant)
            let blend = max(0, join - abs(candidate - radius))
            radius = max(radius, candidate) + blend * blend / (4 * join)
        }
        return CGPoint(x: center.x + radius * x, y: center.y + radius * y)
    }

    private static func smoothLoop(through points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        let count = points.count
        path.move(to: points[0])
        for index in points.indices {
            let previous = points[(index + count - 1) % count]
            let start = points[index]
            let end = points[(index + 1) % count]
            let next = points[(index + 2) % count]
            // Each segment shares its tangent with its neighbor, including at the seam.
            let firstControl = CGPoint(
                x: start.x + (end.x - previous.x) / 6,
                y: start.y + (end.y - previous.y) / 6)
            let secondControl = CGPoint(
                x: end.x - (next.x - start.x) / 6,
                y: end.y - (next.y - start.y) / 6)
            path.addCurve(to: end, control1: firstControl, control2: secondControl)
        }
        path.closeSubpath()
        return path
    }

    private static func dot(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius), transform: nil)
    }
}
