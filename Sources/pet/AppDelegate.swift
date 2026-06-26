import AppKit
import FoundationModels

@MainActor
class AppDelegate: NSObject, NSApplicationDelegate {
    /// How long to wait between the pet's idle comments.
    private let interval: Duration = .seconds(120)

    private var brain: PetBrain!
    private var eventMonitor: EventMonitor!
    private var spotifyMonitor: SpotifyMonitor!
    /// The menu bar icon, so you can tell the cat's awake and quit it.
    private var statusItem: NSStatusItem!
    /// Guards the shared session so the idle loop and event reactions don't
    /// talk over each other.
    private var isSpeaking = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        tintedArrowCursor(color: .white).set()

        setUpStatusItem()

        // Window titles come from the Accessibility API, which needs the user's
        // permission. Prompt for it up front.
        AppContext.requestAccessibilityPermission()

        brain = PetBrain(instructions: personalityFor(selectedAnimal))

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

    private var selectedAnimal: String {
        UserDefaults.standard.string(forKey: "selectedAnimal") ?? "cat"
    }

    private var toastDuration: TimeInterval = 4.0

    /// Put a little cat in the menu bar so you can tell the app's running, and
    /// give it a menu with a quit option.
    private func setUpStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        updateStatusItemIcon()

        let animalMenu = NSMenu()
        for (animal, title) in [("cat", "Cat"), ("bunny", "Bunny")] {
            let item = NSMenuItem(title: title, action: #selector(selectAnimal(_:)), keyEquivalent: "")
            item.representedObject = animal
            item.target = self
            animalMenu.addItem(item)
        }

        let menu = NSMenu()
        let animalMenuItem = NSMenuItem(title: "Animal", action: nil, keyEquivalent: "")
        menu.addItem(animalMenuItem)
        menu.setSubmenu(animalMenu, for: animalMenuItem)
        menu.addItem(.separator())
        menu.addItem(
            withTitle: "Quit",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        statusItem.menu = menu
        updateAnimalMenuChecks()
    }

    private func updateStatusItemIcon() {
        let symbolName = selectedAnimal == "bunny" ? "hare.fill" : "cat.fill"
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Pet")
                ?? NSImage(systemSymbolName: "pawprint.fill", accessibilityDescription: "Pet")
            button.image?.isTemplate = true
        }
    }

    private func updateAnimalMenuChecks() {
        guard let animalMenu = statusItem.menu?.item(withTitle: "Animal")?.submenu else { return }
        for item in animalMenu.items {
            item.state = (item.representedObject as? String) == selectedAnimal ? .on : .off
        }
    }

    @objc private func selectAnimal(_ sender: NSMenuItem) {
        guard let animal = sender.representedObject as? String, animal != selectedAnimal else { return }
        UserDefaults.standard.set(animal, forKey: "selectedAnimal")
        updateStatusItemIcon()
        updateAnimalMenuChecks()
        brain = PetBrain(instructions: personalityFor(animal))
    }

    private func personalityFor(_ animal: String) -> String {
        switch animal {
        case "bunny":
            return """
            you are a friendly bunny who lives in the user's computer and watches what \
            they're up to. you have opinions, moods, and a little attitude. you thump \
            sometimes. you can't actually do anything — you're a bunny — so never offer \
            to help.

            you're given context about what app is open or what's playing, but that's \
            just a hint about the user's world, NOT the thing to talk about. don't \
            narrate or announce the obvious. the user already knows what app they're in. \
            instead, have a genuine reaction: be curious, skittish, judgy, twitchy, \
            amused — like a bunny reacting to its human.

            never repeat yourself or reuse a sentence shape you've used before. if \
            you've already commented on something, say nothing new about it or change \
            the subject entirely. vary how you open every single time. it's fine to be \
            brief, weird, or to just make a little bunny noise. keep it to one short sentence.
            """
        default:
            return """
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
            """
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

        // Now and then, instead of a free-floating comment, the cat fixates on
        // something specific on screen and pads over to it.
        if Double.random(in: 0..<1) < 0.5, await commentOnElement() {
            return
        }

        do {
            let response = try await brain.respond(to: prompt)
            Log.write("said: \(response)", category: "Pet")
            await ToastPanel.show(message: response, for: toastDuration)
        } catch {
            Log.write("error generating response: \(error)", category: "Pet")
        }
    }

    /// Try to react to something on the user's screen: read the focused window's
    /// accessibility tree, let the model pick a specific control, then pin the
    /// cat under it and comment. If there's no interesting control to single out,
    /// the cat still pads over to the focused window itself rather than trailing
    /// the cursor. Returns false only when there's no window on screen at all.
    private func commentOnElement() async -> Bool {
        guard let window = AccessibilityTree.focusedWindow(of: NSWorkspace.shared.frontmostApplication)
        else { return false }

        let elements = AccessibilityTree.fetch(in: window)
        let element = await ElementPicker.pick(from: elements)

        // Point at and talk about a specific control if we found one; otherwise
        // fall back to the window as a whole (its top edge) so the cat is still
        // gesturing at something real on screen.
        let anchor: CGPoint
        let prompt: String
        if let element {
            Log.write("fixating on \(element.role): \(element.label)", category: "Pet")
            anchor = CGPoint(x: element.frame.midX, y: element.frame.maxY)
            prompt = elementPrompt(for: element)
        } else if let frame = AccessibilityTree.frame(of: window) {
            Log.write("fixating on the whole window", category: "Pet")
            anchor = CGPoint(x: frame.midX, y: frame.minY)
            prompt = idlePrompt()
        } else {
            return false
        }

        do {
            let response = try await brain.respond(to: prompt)
            Log.write("said: \(response)", category: "Pet")
            await ToastPanel.show(message: response, for: toastDuration, anchor: anchor)
            return true
        } catch {
            Log.write("error generating element response: \(error)", category: "Pet")
            return false
        }
    }

    /// Prompt for a comment on one specific thing the cat has spotted on screen.
    private func elementPrompt(for element: UIElement) -> String {
        """
        Your eye lands on one specific thing on the user's screen — a \
        \(element.role) labelled "\(element.label)".

        For context, here's the wider picture:
        \(situation())

        React to that one thing with a quick thought or mood — poke at it, judge \
        it, wonder about it — don't just name it, and don't repeat anything \
        you've already said.
        """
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
