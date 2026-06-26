import AppKit
import ApplicationServices

/// One on-screen control pulled from an app's accessibility tree, flattened
/// into something simple enough to hand to the model and to point the cat at.
struct UIElement {
    let index: Int
    /// The AX role, e.g. "AXButton", "AXTextField", with the "AX" stripped.
    let role: String
    /// A human-readable label: title, description, or value — whichever exists.
    let label: String
    /// On-screen frame in AX coordinates (global, top-left origin).
    let frame: CGRect
}

/// Walks the focused window of an app and flattens its accessibility tree into a
/// short, capped list of labelled, on-screen controls — the raw material for
/// having the cat react to something specific the user is looking at.
@MainActor
enum AccessibilityTree {
    /// How many nodes to visit before giving up, so a deep tree can't stall us.
    private static let visitBudget = 2000
    /// How many elements to actually hand back.
    private static let maxElements = 40

    /// Flatten the focused window of `app` into a list of interesting controls.
    /// Returns an empty list if we lack permission or find nothing worth saying.
    static func fetch(of app: NSRunningApplication?) -> [UIElement] {
        guard let window = focusedWindow(of: app) else { return [] }
        return fetch(in: window)
    }

    /// The window the cat should peer into. Apps are inconsistent about which
    /// window attribute they expose, so try the focused one, then the main one,
    /// then just the first window — far more apps answer one of these than only
    /// the focused-window attribute.
    static func focusedWindow(of app: NSRunningApplication?) -> AXUIElement? {
        guard let app else { return nil }
        let appElement = AXUIElementCreateApplication(app.processIdentifier)

        for attribute in [kAXFocusedWindowAttribute, kAXMainWindowAttribute] {
            var value: AnyObject?
            if AXUIElementCopyAttributeValue(
                appElement, attribute as CFString, &value
            ) == .success, let value {
                return (value as! AXUIElement)
            }
        }

        var windows: AnyObject?
        if AXUIElementCopyAttributeValue(
            appElement, kAXWindowsAttribute as CFString, &windows
        ) == .success, let list = windows as? [AXUIElement], let first = list.first {
            return first
        }

        return nil
    }

    /// Structural and decorative roles that carry a label but aren't a thing the
    /// cat could meaningfully bat at — containers, scrollers, the window itself.
    /// Skipping these keeps the list full of actual controls and content.
    private static let boringRoles: Set<String> = [
        "Group", "SplitGroup", "Splitter", "ScrollArea", "ScrollBar",
        "LayoutArea", "LayoutItem", "Toolbar", "TabGroup", "Outline", "List",
        "Table", "Grid", "Unknown", "GenericElement", "ValueIndicator",
        "BusyIndicator", "GrowArea", "Window", "Sheet", "Drawer",
    ]

    /// Flatten a window's accessibility tree into a list of interesting controls.
    static func fetch(in root: AXUIElement) -> [UIElement] {
        var results: [UIElement] = []
        var seen: Set<String> = []
        var queue: [AXUIElement] = [root]
        var visited = 0

        // Breadth-first so we favour the broad, top-level controls a user would
        // actually notice over things buried deep in the hierarchy.
        while !queue.isEmpty, visited < visitBudget, results.count < maxElements {
            let element = queue.removeFirst()
            visited += 1
            queue.append(contentsOf: children(of: element))

            guard let candidate = describe(element, index: results.count) else { continue }

            // Collapse duplicates: a toolbar of identical "More" buttons or a
            // list of repeated labels should take one slot, not crowd out variety.
            let key = "\(candidate.role)|\(candidate.label.lowercased())"
            guard seen.insert(key).inserted else { continue }

            results.append(candidate)
        }

        return results
    }

    /// Turn an element into a `UIElement` if it's worth talking about: an actual
    /// control or piece of content with a readable label and a sane on-screen
    /// frame. Otherwise nil.
    private static func describe(_ element: AXUIElement, index: Int) -> UIElement? {
        let role = (string(element, kAXRoleAttribute) ?? "AXUnknown")
            .replacingOccurrences(of: "AX", with: "")
        guard !boringRoles.contains(role) else { return nil }

        guard let label = label(of: element), !label.isEmpty else { return nil }
        guard let frame = frame(of: element) else { return nil }

        // Skip zero-size elements and full-window containers — the cat wants a
        // specific button or field, not the whole canvas.
        guard frame.width > 4, frame.height > 4 else { return nil }
        guard frame.width < 2000 || frame.height < 1200 else { return nil }

        // One-line labels only; collapse and trim so the menu stays compact.
        let clean = label
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.count <= 120 else { return nil }

        // Drop trivial labels — a stray bullet or single glyph gives the cat
        // nothing to react to. Require something alphanumeric to chew on.
        guard clean.contains(where: { $0.isLetter || $0.isNumber }) else { return nil }
        guard clean.count >= 2 else { return nil }

        return UIElement(index: index, role: role, label: clean, frame: frame)
    }

    private static func children(of element: AXUIElement) -> [AXUIElement] {
        var value: AnyObject?
        guard AXUIElementCopyAttributeValue(
            element, kAXChildrenAttribute as CFString, &value
        ) == .success, let children = value as? [AXUIElement] else { return [] }
        return children
    }

    /// The best human-readable label for an element: title, then description,
    /// then a string value (e.g. the text in a field).
    private static func label(of element: AXUIElement) -> String? {
        if let title = string(element, kAXTitleAttribute), !title.isEmpty { return title }
        if let desc = string(element, kAXDescriptionAttribute), !desc.isEmpty { return desc }
        if let value = string(element, kAXValueAttribute), !value.isEmpty { return value }
        return nil
    }

    private static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: AnyObject?
        guard AXUIElementCopyAttributeValue(
            element, attribute as CFString, &value
        ) == .success else { return nil }
        return value as? String
    }

    /// The element's on-screen frame, reading the AX position and size values.
    static func frame(of element: AXUIElement) -> CGRect? {
        var posValue: AnyObject?
        var sizeValue: AnyObject?
        guard AXUIElementCopyAttributeValue(
            element, kAXPositionAttribute as CFString, &posValue
        ) == .success,
        AXUIElementCopyAttributeValue(
            element, kAXSizeAttribute as CFString, &sizeValue
        ) == .success else { return nil }

        var point = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(posValue as! AXValue, .cgPoint, &point),
              AXValueGetValue(sizeValue as! AXValue, .cgSize, &size) else { return nil }

        return CGRect(origin: point, size: size)
    }
}
