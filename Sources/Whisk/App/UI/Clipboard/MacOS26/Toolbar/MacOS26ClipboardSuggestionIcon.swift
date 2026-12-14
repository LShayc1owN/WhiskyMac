// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

@available(macOS 26, *)
struct MacOS26ClipboardSuggestionIcon: View {
    let symbol: ClipboardSuggestionSymbol
    let pointSize: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if symbol == .loading, !reduceMotion {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                    let elapsed = timeline.date.timeIntervalSinceReferenceDate
                    let period = SuggestionBubbleMotion.period
                    let phase = elapsed.truncatingRemainder(dividingBy: period) / period
                    MacOS26OrbitingSuggestionBubble(phase: phase).fill()
                }
            } else if let bundle = AppSymbol.bundle {
                Image(symbol.rawValue, bundle: bundle)
                    .symbolRenderingMode(.monochrome)
                    .font(.system(size: pointSize, weight: .semibold))
            } else {
                Image(systemName: "thought.bubble")
                    .font(.system(size: pointSize, weight: .semibold))
            }
        }
        .frame(width: pointSize * 1.08, height: pointSize * 1.08)
        .accessibilityHidden(true)
    }
}

@available(macOS 26, *)
private struct MacOS26OrbitingSuggestionBubble: Shape {
    let phase: Double

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 24
        let transform = CGAffineTransform(
            a: scale, b: 0, c: 0, d: scale,
            tx: rect.midX - scale * 12, ty: rect.midY - scale * 12)
        let frame = SuggestionBubbleMotion.frame(phase: phase)
        let artwork = CGMutablePath()
        artwork.addPath(frame.body, transform: transform)
        for dot in frame.tail { artwork.addPath(dot, transform: transform) }
        return Path(artwork)
    }
}
