import AppKit
import ApplicationServices

/// Gathers a snapshot of what the user is currently doing, to feed to the pet.
@MainActor
enum AppContext {
    struct Snapshot {
        var focusedApp: String?
        var focusedWindowTitle: String?
        var visibleApps: [String]
    }

    static func current() -> Snapshot {
        let workspace = NSWorkspace.shared

        let frontmost = workspace.frontmostApplication
        let focusedApp = frontmost?.localizedName

        // Apps with a regular UI presence that aren't hidden — i.e. ones the
        // user could plausibly see on screen.
        let visibleApps = workspace.runningApplications
            .filter { $0.activationPolicy == .regular && !$0.isHidden }
            .compactMap { $0.localizedName }
            .sorted()

        return Snapshot(
            focusedApp: focusedApp,
            focusedWindowTitle: focusedWindowTitle(of: frontmost),
            visibleApps: visibleApps
        )
    }

    /// The title of the focused window of the given app, via the Accessibility
    /// API. Returns nil if we lack permission or the app exposes no title.
    private static func focusedWindowTitle(of app: NSRunningApplication?) -> String? {
        guard let app else { return nil }

        let appElement = AXUIElementCreateApplication(app.processIdentifier)

        var window: AnyObject?
        guard AXUIElementCopyAttributeValue(
            appElement, kAXFocusedWindowAttribute as CFString, &window
        ) == .success, let window else { return nil }

        var title: AnyObject?
        guard AXUIElementCopyAttributeValue(
            window as! AXUIElement, kAXTitleAttribute as CFString, &title
        ) == .success, let title = title as? String, !title.isEmpty else { return nil }

        return title
    }

    /// Ask for Accessibility permission (needed to read window titles), showing
    /// the system prompt the first time. Safe to call on every launch.
    @discardableResult
    static func requestAccessibilityPermission() -> Bool {
        // Literal value of kAXTrustedCheckOptionPrompt; referencing the global
        // directly trips Swift 6's concurrency checking.
        let options = ["AXTrustedCheckOptionPrompt": true]
        return AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    /// A short natural-language description of the snapshot for the model.
    static func describe(_ snapshot: Snapshot) -> String {
        var lines: [String] = []
        if let focused = snapshot.focusedApp {
            lines.append("The user is currently focused on: \(focused)")
        }
        if let title = snapshot.focusedWindowTitle {
            lines.append("The focused window is titled: \(title)")
        }
        if !snapshot.visibleApps.isEmpty {
            lines.append("Apps currently open: \(snapshot.visibleApps.joined(separator: ", "))")
        }
        if lines.isEmpty {
            lines.append("Couldn't tell what the user is doing right now.")
        }
        return lines.joined(separator: "\n")
    }
}
