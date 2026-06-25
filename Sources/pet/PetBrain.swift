import FoundationModels

/// Drives the on-device model one prompt at a time.
///
/// The window is only a few thousand tokens, so rather than keep a single
/// `LanguageModelSession` alive until it overflows, `PetBrain` keeps the
/// session disposable: it records every reply the pet gives, and for each new
/// prompt it spins up a fresh session seeded with the last few replies. That
/// gives the pet enough memory of what it just said to stay consistent and not
/// repeat itself, while never letting a transcript pile up to the point of
/// throwing `exceededContextWindowSize`.
@MainActor
final class PetBrain {
    /// The pet's fixed personality, carried into every session.
    private let instructions: String

    /// The pet's own past replies, oldest first. Only the most recent few are
    /// fed back as context on each prompt.
    private var history: [String] = []

    /// How many past replies to seed a fresh session with. Enough to keep the
    /// pet consistent and stop it repeating itself, few enough to stay well
    /// inside the context window.
    private let contextSize = 4

    init(instructions: String) {
        self.instructions = instructions
    }

    /// Respond to a prompt with a fresh session seeded from recent replies.
    func respond(to prompt: String) async throws -> String {
        let session = makeSession()
        let reply = try await session.respond(to: prompt).content
            .trimmingCharacters(in: .whitespacesAndNewlines)
        history.append(reply)
        return reply
    }

    /// A new session carrying the personality plus the last few replies, so the
    /// pet remembers what it just said.
    private func makeSession() -> LanguageModelSession {
        let context = history.suffix(contextSize)
        guard !context.isEmpty else {
            return LanguageModelSession(instructions: instructions)
        }
        let recent = context
            .map { "- \($0)" }
            .joined(separator: "\n")
        return LanguageModelSession(instructions: """
        \(instructions)

        Here are the last few things you've already said, so you stay \
        consistent and don't repeat yourself:
        \(recent)
        """)
    }
}
