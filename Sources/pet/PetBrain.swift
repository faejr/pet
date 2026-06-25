import FoundationModels

/// Wraps a `LanguageModelSession` and keeps it alive across the on-device
/// model's small context window.
///
/// The window is only a few thousand tokens, and every prompt, reply and bit
/// of app context the pet sees piles into the session transcript. Left alone,
/// the session eventually throws `exceededContextWindowSize` and the pet goes
/// quiet. `PetBrain` hides that seam: it folds the conversation down into a
/// short rolling summary and starts a fresh session seeded with it, so the pet
/// keeps its sense of what's been going on without ever overflowing.
@MainActor
final class PetBrain {
    /// The pet's fixed personality, carried into every session.
    private let instructions: String

    /// The live session. Swapped out for a fresh one whenever we fold.
    private var session: LanguageModelSession

    /// A few-sentence running summary of everything that's already happened,
    /// seeded into each new session so the pet stays consistent.
    private var memory = ""

    /// Exchanges since the last fold, kept so we can summarise them.
    private var recent: [(prompt: String, reply: String)] = []

    /// How many exchanges to let accumulate before proactively folding. Kept
    /// small: a long live transcript lets the model echo its own earlier
    /// wording and slip into repeating itself, so we fold often to keep only a
    /// short summary in play rather than the raw back-and-forth.
    private let foldAfter = 4

    init(instructions: String) {
        self.instructions = instructions
        self.session = LanguageModelSession(instructions: instructions)
    }

    /// Respond to a prompt, rolling the session over transparently if the
    /// context window fills up.
    func respond(to prompt: String) async throws -> String {
        do {
            let reply = try await session.respond(to: prompt).content.trimmingCharacters(in: .whitespacesAndNewlines)
            recent.append((prompt, reply))
            await foldIfNeeded()
            return reply
        } catch let error as LanguageModelSession.GenerationError {
            // The one error we recover from: the transcript outgrew the window.
            // Fold what we have into memory, start fresh, and try once more.
            guard case .exceededContextWindowSize = error else { throw error }
            await fold()
            let reply = try await session.respond(to: prompt).content.trimmingCharacters(in: .whitespacesAndNewlines)
            recent.append((prompt, reply))
            return reply
        }
    }

    /// Fold once we've gathered enough since the last summary.
    private func foldIfNeeded() async {
        guard recent.count >= foldAfter else { return }
        await fold()
    }

    /// Compress `recent` into `memory` and replace the session with a clean one
    /// seeded from that memory.
    private func fold() async {
        defer {
            recent.removeAll()
            session = makeSession()
        }

        guard !recent.isEmpty else { return }

        let transcript = recent
            .map { "What the user was doing: \($0.prompt)\nWhat the cat said: \($0.reply)" }
            .joined(separator: "\n\n")
        let combined = memory.isEmpty ? transcript : "\(memory)\n\n\(transcript)"
        memory = await summarise(combined)
    }

    /// A new session carrying the personality plus whatever the pet remembers.
    private func makeSession() -> LanguageModelSession {
        guard !memory.isEmpty else {
            return LanguageModelSession(instructions: instructions)
        }
        return LanguageModelSession(instructions: """
        \(instructions)

        Here's what's already happened, so you stay consistent and don't repeat \
        yourself:
        \(memory)
        """)
    }

    /// Condense the running notes with a throwaway session, which has a full
    /// window to work in. Falls back to the raw notes if it can't.
    private func summarise(_ notes: String) async -> String {
        let summariser = LanguageModelSession(instructions: """
        You compress notes about an ongoing interaction between a cat pet and \
        its owner into a few sentences. Capture what the user has been up to and \
        what the cat has already commented on, so the cat can stay consistent \
        and avoid repeating itself. Reply with only the summary.
        """)
        do {
            return try await summariser.respond(to: notes).content
        } catch {
            return notes
        }
    }
}
