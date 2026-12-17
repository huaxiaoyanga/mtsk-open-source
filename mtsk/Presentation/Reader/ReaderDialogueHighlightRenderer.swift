import CoreImage
import UIKit

enum ReaderDialogueHighlightRenderer {
    static func apply(to text: NSMutableAttributedString, settings: ReaderDialogueHighlightSettings) {
        guard settings.enabled else { return }
        let string = text.string
        let dialogues = ReaderDialogueHighlighter.dialogues(in: string, includesQuotationMarks: settings.includesQuotationMarks)
        guard !dialogues.isEmpty else { return }
        let source = string as NSString
        let stops = settings.colors.map(ReaderAppearanceColor.uiColor)
        let palette = settings.mode == .gradient ? gradientRamp(between: stops) : stops

        func paint(_ range: NSRange, _ color: UIColor) {
            // Synthetic font strokes follow the text color at the current weight.
            text.addAttributes([.foregroundColor: color, .strokeColor: color], range: range)
        }

        text.beginEditing()
        defer { text.endEditing() }
        for (index, spans) in dialogues.enumerated() {
            switch settings.mode {
            case .solid, .alternating:
                let color = settings.mode == .solid ? stops[0] : stops[index % stops.count]
                for range in spans { paint(range, color) }
            case .mixed, .gradient:
                let characters = visibleCharacters(in: spans, source: source)
                let last = max(characters.count - 1, 1)
                for (position, range) in characters.enumerated() {
                    let colorIndex = settings.mode == .mixed
                        ? position % palette.count
                        : Int((Double(position) * Double(palette.count - 1) / Double(last)).rounded())
                    paint(range, palette[colorIndex])
                }
            }
        }
    }

    private static func visibleCharacters(in spans: [NSRange], source: NSString) -> [NSRange] {
        var characters: [NSRange] = []
        for span in spans {
            source.enumerateSubstrings(in: span, options: [.byComposedCharacterSequences, .substringNotRequired]) { _, range, _, _ in
                guard NSIntersectionRange(range, span) == range else { return }
                if let scalar = Unicode.Scalar(source.character(at: range.location)),
                   CharacterSet.whitespacesAndNewlines.contains(scalar) { return }
                characters.append(range)
            }
        }
        return characters
    }

    /// Reuse the same sRGB samples throughout the chapter, including across page boundaries.
    private static func gradientRamp(between colors: [UIColor]) -> [UIColor] {
        var ramp = [colors[0]]
        let steps = 64
        for (first, last) in zip(colors, colors.dropFirst()) {
            let a = CIColor(color: first)
            let b = CIColor(color: last)
            for step in 1..<steps {
                let t = CGFloat(step) / CGFloat(steps)
                ramp.append(UIColor(red: a.red + (b.red - a.red) * t,
                                    green: a.green + (b.green - a.green) * t,
                                    blue: a.blue + (b.blue - a.blue) * t, alpha: 1))
            }
            ramp.append(last)
        }
        return ramp
    }
}
