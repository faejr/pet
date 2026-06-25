import AppKit

/// Turns the model's raw reply into something the toast can render:
/// strips emojis and converts `*italics*` markdown into a real italic run.
enum MessageText {
    static func attributed(_ raw: String, font: NSFont, color: NSColor) -> NSAttributedString {
        let cleaned = collapseWhitespace(strippingEmoji(raw))
        let italicFont = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)

        let result = NSMutableAttributedString()
        var italic = false

        // Split on `*`; every odd-indexed segment sits between a pair of
        // asterisks and is rendered italic. A trailing unpaired `*` just
        // leaves its segment in the regular font.
        let segments = cleaned.components(separatedBy: "*")
        for (index, segment) in segments.enumerated() {
            italic = index % 2 == 1
            guard !segment.isEmpty else { continue }
            result.append(NSAttributedString(string: segment, attributes: [
                .font: italic ? italicFont : font,
                .foregroundColor: color,
            ]))
        }

        return result
    }

    private static func strippingEmoji(_ string: String) -> String {
        var result = ""
        for character in string {
            let scalars = character.unicodeScalars
            let isEmoji = scalars.contains { $0.properties.isEmojiPresentation }
                || (scalars.count > 1 && scalars.contains { $0.properties.isEmoji })
            if !isEmoji {
                result.append(character)
            }
        }
        return result
    }

    /// Collapse runs of whitespace left behind by removed emojis and trim.
    private static func collapseWhitespace(_ string: String) -> String {
        let parts = string.split(whereSeparator: { $0 == " " || $0 == "\t" })
        return parts.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
