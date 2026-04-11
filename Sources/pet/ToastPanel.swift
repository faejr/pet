import AppKit

@MainActor
class ToastPanel {
    static func show(message: String, for duration: TimeInterval) async {
        let padding: CGFloat = 20
        let font = NSFont.systemFont(ofSize: 16, weight: .medium)
        let textSize = (message as NSString).size(withAttributes: [.font: font])

        let frame = NSRect(
            x: 0, y: 0,
            width: textSize.width + padding * 2,
            height: textSize.height + padding * 2
        )

        let panel = NSPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.ignoresMouseEvents = true
        panel.hasShadow = false

        let bg = NSView(frame: frame)
        bg.wantsLayer = true
        bg.layer?.backgroundColor = NSColor(white: 0, alpha: 0.75).cgColor
        bg.layer?.cornerRadius = 12

        let label = NSTextField(labelWithString: message)
        label.font = font
        label.textColor = .white
        label.frame = NSRect(x: padding, y: padding, width: textSize.width, height: textSize.height)

        bg.addSubview(label)
        panel.contentView = bg
        panel.center()
        panel.alphaValue = 0
        panel.orderFrontRegardless()

        await NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.2
            panel.animator().alphaValue = 1
        }

        try? await Task.sleep(for: .seconds(duration))

        await NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.4
            panel.animator().alphaValue = 0
        }

        try? await Task.sleep(for: .seconds(0.4))
    }
}
