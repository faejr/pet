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
        let focusedApp = isUserFacing(frontmost) ? frontmost?.localizedName : nil

        // Apps with a regular UI presence that aren't hidden — i.e. ones the
        // user could plausibly see on screen. System background agents can slip
        // through the activation-policy filter, so drop those too.
        let visibleApps = workspace.runningApplications
            .filter { $0.activationPolicy == .regular && !$0.isHidden }
            .filter(isUserFacing)
            .compactMap { $0.localizedName }
            .sorted()

        return Snapshot(
            focusedApp: focusedApp,
            focusedWindowTitle: focusedWindowTitle(of: frontmost),
            visibleApps: visibleApps
        )
    }

    /// Bundle identifiers of macOS system processes that can pass the
    /// activation-policy filter but aren't apps the user meaningfully "opened" —
    /// commenting on them is just noise.
    private static let systemBundleIDs: Set<String> = [
        "com.apple.UniversalControl",
        "com.apple.controlcenter",
        "com.apple.notificationcenterui",
        "com.apple.systemuiserver",
        "com.apple.dock",
        "com.apple.WindowManager",
        "com.apple.loginwindow",
        "com.apple.Spotlight",
        "com.apple.coreservices.uiagent",
    ]

    /// Whether an app is something the user would recognise as "what I'm doing",
    /// as opposed to a background system agent.
    private static func isUserFacing(_ app: NSRunningApplication?) -> Bool {
        guard let app else { return false }
        guard let bundleID = app.bundleIdentifier else { return true }
        return !systemBundleIDs.contains(bundleID)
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
    /// the system prompt only if we don't already have it. Safe to call on
    /// every launch.
    @discardableResult
    static func requestAccessibilityPermission() -> Bool {
        // Already trusted? Don't show the prompt — otherwise it pops on every
        // launch. Only prompt when we actually lack permission.
        guard !AXIsProcessTrusted() else { return true }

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
