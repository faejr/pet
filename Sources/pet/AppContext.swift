import AppKit

/// Gathers a snapshot of what the user is currently doing, to feed to the pet.
@MainActor
enum AppContext {
    struct Snapshot {
        var focusedApp: String?
        var visibleApps: [String]
    }

    static func current() -> Snapshot {
        let workspace = NSWorkspace.shared

        let focusedApp = workspace.frontmostApplication?.localizedName

        // Apps with a regular UI presence that aren't hidden — i.e. ones the
        // user could plausibly see on screen.
        let visibleApps = workspace.runningApplications
            .filter { $0.activationPolicy == .regular && !$0.isHidden }
            .compactMap { $0.localizedName }
            .sorted()

        return Snapshot(focusedApp: focusedApp, visibleApps: visibleApps)
    }

    /// A short natural-language description of the snapshot for the model.
    static func describe(_ snapshot: Snapshot) -> String {
        var lines: [String] = []
        if let focused = snapshot.focusedApp {
            lines.append("The user is currently focused on: \(focused)")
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
