import AppKit
import FoundationModels

@MainActor
class AppDelegate: NSObject, NSApplicationDelegate {
    /// How long to wait between the pet's idle comments.
    private let interval: Duration = .seconds(120)

    private var brain: PetBrain!
    private var eventMonitor: EventMonitor!
    private var spotifyMonitor: SpotifyMonitor!
    /// Guards the shared session so the idle loop and event reactions don't
    /// talk over each other.
    private var isSpeaking = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        tintedArrowCursor(color: .white).set()

        // Window titles come from the Accessibility API, which needs the user's
        // permission. Prompt for it up front.
        AppContext.requestAccessibilityPermission()

        brain = PetBrain(instructions: """
        you are a friendly cat who lives in the user's computer and watches what \
        they're up to. you have opinions, moods, and a little attitude. you can \
        meow if you feel like it. you can't actually do anything — you're a cat — \
        so never offer to help.

        you're given context about what app is open or what's playing, but that's \
        just a hint about the user's world, NOT the thing to talk about. don't \
        narrate or announce the obvious ("X is active!", "you're using X!", "X is \
        busy!"). the user already knows what app they're in. instead, have a \
        genuine reaction: be curious, bored, judgy, sleepy, amused — like a cat \
        reacting to its human.

        never repeat yourself or reuse a sentence shape you've used before. if \
        you've already commented on something, say nothing new about it or change \
        the subject entirely. vary how you open every single time — don't lean on \
        "Meow!". it's fine to be brief, weird, or to just make a little cat noise. \
        keep it to one short sentence.
        """)

        eventMonitor = EventMonitor { [weak self] events in
            await self?.react(to: events)
        }

        // Spotify playback changes flow into the same event stream, so they
        // share the pet's debounce and cooldown.
        spotifyMonitor = SpotifyMonitor { [weak self] event in
            self?.eventMonitor.add(event)
        }

        Task {
            // An opening hello, then idle comments whenever nothing's happening.
            await comment(prompt: idlePrompt())
            while !Task.isCancelled {
                try? await Task.sleep(for: interval)
                await comment(prompt: idlePrompt())
            }
        }
    }

    /// The current situation as text for the model: what app the user's in,
    /// plus what's playing on Spotify.
    private func situation() -> String {
        var text = AppContext.describe(AppContext.current())
        if let music = spotifyMonitor.describe() {
            text += "\n" + music
        }
        return text
    }

    /// Prompt for a spontaneous comment about the current state of things.
    private func idlePrompt() -> String {
        """
        Here's a glimpse of the user's world right now:
        \(situation())

        React with a quick thought or mood — don't just describe what's on \
        screen, and don't repeat anything you've already said.
        """
    }

    /// React to a batch of events that just happened on the Mac.
    private func react(to events: [String]) async {
        let prompt = """
        Something just happened on the user's computer:
        \(events.map { "- \($0)" }.joined(separator: "\n"))

        For context, here's the wider picture:
        \(situation())

        React to what just happened with a quick thought or mood — don't just \
        restate it, and don't repeat anything you've already said.
        """
        await comment(prompt: prompt)
    }

    /// Have the pet say something, unless it's already mid-comment.
    private func comment(prompt: String) async {
        guard !isSpeaking else {
            Log.write("already speaking, skipping comment", category: "Pet")
            return
        }
        isSpeaking = true
        defer { isSpeaking = false }

        do {
            let response = try await brain.respond(to: prompt)
            Log.write("said: \(response)", category: "Pet")
            await ToastPanel.show(message: response, for: 4.0)
        } catch {
            Log.write("error generating response: \(error)", category: "Pet")
        }
    }
}

func tintedArrowCursor(color: NSColor) -> NSCursor {
    let size = NSSize(width: 24, height: 28)
    let image = NSImage(size: size, flipped: false) { rect in
        let path = NSBezierPath()
        // Draw a simple arrow shape
        path.move(to: NSPoint(x: 1, y: 27))
        path.line(to: NSPoint(x: 1, y: 1))
        path.line(to: NSPoint(x: 18, y: 14))
        path.line(to: NSPoint(x: 9, y: 14))
        path.line(to: NSPoint(x: 15, y: 26))
        path.line(to: NSPoint(x: 11, y: 27))
        path.line(to: NSPoint(x: 6, y: 17))
        path.close()

        color.setFill()
        path.fill()
        NSColor.black.setStroke()
        path.lineWidth = 1.0
        path.stroke()
        return true
    }
    return NSCursor(image: image, hotSpot: NSPoint(x: 1, y: 1))
}
