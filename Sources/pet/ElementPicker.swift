import FoundationModels

/// Picks one on-screen element for the cat to react to, using its own
/// throwaway model session. Kept separate from `PetBrain`: this is a cold,
/// one-shot selection job with no personality and no memory, and we don't want
/// it muddying the cat's reply history.
///
/// Guided generation (`@Generable`) would be the tidy way to get a number back,
/// but its macro plugin only ships with full Xcode, so we ask for a bare number
/// in text and parse it — the same plain `respond(to:)` path the rest of the
/// app uses.
@MainActor
enum ElementPicker {
    /// Ask the model to choose one element from the list. Returns nil if there's
    /// nothing to pick from or the model names something out of range.
    static func pick(from elements: [UIElement]) async -> UIElement? {
        guard !elements.isEmpty else { return nil }

        let menu = elements
            .map { "\($0.index). \($0.role): \($0.label)" }
            .joined(separator: "\n")

        let session = LanguageModelSession(instructions: """
        You help a curious house cat decide what to look at on the user's screen. \
        You'll get a numbered list of on-screen elements. Pick the single one a \
        nosy, easily-amused cat would most want to bat at or comment on — \
        something with a bit of character, not the most boring option.

        Reply with ONLY the number of your choice and nothing else.
        """)

        guard let reply = try? await session.respond(to: menu).content else { return nil }

        // Pull the first run of digits out of whatever the model said.
        guard let index = firstInteger(in: reply) else { return nil }
        return elements.first { $0.index == index }
    }

    private static func firstInteger(in text: String) -> Int? {
        var digits = ""
        for character in text {
            if character.isNumber {
                digits.append(character)
            } else if !digits.isEmpty {
                break
            }
        }
        return Int(digits)
    }
}
