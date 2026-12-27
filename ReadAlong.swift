import AppKit
import CoreText
import SwiftUI

struct ReadAlong: NSViewRepresentable {
    let text: String
    let position: Double

    func makeNSView(context: Context) -> ReadingView { ReadingView() }

    func updateNSView(_ view: ReadingView, context: Context) {
        if view.text != text { view.text = text }
        if view.position != position { view.position = position }
    }
}

final class ReadingView: NSView {
    var text = "" {
        didSet {
            layoutSize = .zero
            needsDisplay = true
            setAccessibilityElement(true)
            setAccessibilityRole(.staticText)
            setAccessibilityLabel("Spoken message")
            setAccessibilityValue(text)
        }
    }
    var position = 0.0 { didSet { needsDisplay = true } }
    private var layoutSize = CGSize.zero
    private var lines: [CTLine] = []
    private var origins: [CGPoint] = []
    private let gray = NSColor(srgbRed: 0.68, green: 0.72, blue: 0.77, alpha: 1).cgColor

    // Fit the actual wrapped lines, including explicit breaks and fallback fonts.
    // Keep their positions fixed while the audio clock advances.
    private func fit() {
        layoutSize = bounds.size
        lines = []
        let path = CGPath(rect: bounds, transform: nil)
        let count = text.utf16.count
        let all = CFRange(location: 0, length: 0)
        var low = 0.0, high = bounds.height
        while high - low > 0.0625 {
            let size = (low + high) / 2
            let string = NSAttributedString(string: text, attributes: [
                .font: NSFont.systemFont(ofSize: size, weight: .medium),
                NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true
            ])
            let setter = CTFramesetterCreateWithAttributedString(string)
            let frame = CTFramesetterCreateFrame(setter, all, path, nil)
            let candidate = CTFrameGetLines(frame) as! [CTLine]
            guard CTFrameGetVisibleStringRange(frame).length == count, let last = candidate.last,
                  candidate.allSatisfy({ CTLineGetTypographicBounds($0, nil, nil, nil) - CTLineGetTrailingWhitespaceWidth($0) <= bounds.width }) else {
                high = size
                continue
            }
            var points = Array(repeating: CGPoint.zero, count: candidate.count)
            CTFrameGetLineOrigins(frame, all, &points)
            var descent: CGFloat = 0
            CTLineGetTypographicBounds(last, nil, &descent, nil)
            let spare = points[points.count - 1].y - descent
            guard spare >= 0 else { high = size; continue }
            low = size
            lines = candidate
            origins = points.map { CGPoint(x: $0.x, y: $0.y - spare / 2) }
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard !bounds.isEmpty, let context = NSGraphicsContext.current?.cgContext else { return }
        if layoutSize != bounds.size { fit() }
        context.textMatrix = .identity
        for (line, origin) in zip(lines, origins) {
            let range = CTLineGetStringRange(line)
            context.textPosition = origin
            if position <= Double(range.location) || position >= Double(range.location + range.length) {
                context.setFillColor(position <= Double(range.location) ? gray : NSColor.white.cgColor)
                CTLineDraw(line, context)
            } else {
                // Interpolate between glyph positions, not equal-width characters.
                let index = Int(position)
                let left = CTLineGetOffsetForStringIndex(line, index, nil)
                let right = CTLineGetOffsetForStringIndex(line, index + 1, nil)
                let x = origin.x + left + (right - left) * (position - Double(index))
                let feather = min(14, CTLineGetBoundsWithOptions(line, []).height * 0.5)
                let gradient = CGGradient(colorsSpace: nil, colors: [NSColor.white.cgColor, gray] as CFArray, locations: nil)!
                context.saveGState()
                context.setTextDrawingMode(.clip)
                CTLineDraw(line, context)
                context.drawLinearGradient(gradient, start: CGPoint(x: x - feather, y: 0),
                                           end: CGPoint(x: x + feather, y: 0),
                                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
                context.restoreGState()
            }
        }
    }
}
