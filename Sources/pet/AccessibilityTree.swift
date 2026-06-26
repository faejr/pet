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
        guard let app else { return [] }

        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        var window: AnyObject?
        guard AXUIElementCopyAttributeValue(
            appElement, kAXFocusedWindowAttribute as CFString, &window
        ) == .success, let window else { return [] }
        let root = window as! AXUIElement

        var results: [UIElement] = []
        var queue: [AXUIElement] = [root]
        var visited = 0

        // Breadth-first so we favour the broad, top-level controls a user would
        // actually notice over things buried deep in the hierarchy.
        while !queue.isEmpty, visited < visitBudget, results.count < maxElements {
            let element = queue.removeFirst()
            visited += 1

            if let candidate = describe(element, index: results.count) {
                results.append(candidate)
            }
            queue.append(contentsOf: children(of: element))
        }

        return results
    }

    /// Turn an element into a `UIElement` if it's worth talking about: it has a
    /// readable label and a sane on-screen frame. Otherwise nil.
    private static func describe(_ element: AXUIElement, index: Int) -> UIElement? {
        guard let label = label(of: element), !label.isEmpty else { return nil }
        guard let frame = frame(of: element) else { return nil }

        // Skip zero-size elements and full-window containers — the cat wants a
        // specific button or field, not the whole canvas.
        guard frame.width > 4, frame.height > 4 else { return nil }
        guard frame.width < 2000 || frame.height < 1200 else { return nil }

        let role = (string(element, kAXRoleAttribute) ?? "AXUnknown")
            .replacingOccurrences(of: "AX", with: "")

        // One-line labels only; collapse and trim so the menu stays compact.
        let clean = label
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.count <= 120 else { return nil }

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
    private static func frame(of element: AXUIElement) -> CGRect? {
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
