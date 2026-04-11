import AppKit
import Lottie

@MainActor
class ToastPanel {
    static func show(message: String, for duration: TimeInterval) async {
        let padding: CGFloat = 10
        let animSize: CGFloat = 48
        let gap: CGFloat = 8
        let maxTextWidth: CGFloat = 280
        let font = NSFont.systemFont(ofSize: 16, weight: .medium)
        let boundingRect = (message as NSString).boundingRect(
            with: NSSize(width: maxTextWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font]
        )
        let textWidth  = ceil(boundingRect.width)
        let textHeight = ceil(boundingRect.height)

        let contentWidth  = animSize + gap + textWidth
        let contentHeight = max(animSize, textHeight)
        let panelWidth    = padding + contentWidth + padding
        let panelHeight   = padding + contentHeight + padding

        let frame = NSRect(x: 0, y: 0, width: panelWidth, height: panelHeight)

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
        bg.layer?.backgroundColor = NSColor(white: 0, alpha: 0.55).cgColor
        bg.layer?.cornerRadius = 12

        // Animation view (left side)
        let animView = LottieAnimationView()
        animView.loopMode = .loop
        animView.contentMode = .scaleAspectFit
        let animY = padding + (contentHeight - animSize) / 2
        animView.frame = NSRect(x: padding, y: animY, width: animSize, height: animSize)
        bg.addSubview(animView)

        // Label (right of animation)
        let labelX = padding + animSize + gap
        let labelY = padding + (contentHeight - textHeight) / 2
        let label = NSTextField(wrappingLabelWithString: message)
        label.font = font
        label.textColor = .white
        label.frame = NSRect(x: labelX, y: labelY, width: textWidth, height: textHeight)
        bg.addSubview(label)

        panel.contentView = bg

        // Position near the cursor, nudged so the toast doesn't sit under the pointer
        let cursor = NSEvent.mouseLocation
        let offset: CGFloat = 16
        var origin = NSPoint(x: cursor.x + offset, y: cursor.y - panelHeight - offset)

        // Keep within the screen that contains the cursor
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(cursor) }) ?? NSScreen.main {
            let vis = screen.visibleFrame
            origin.x = min(origin.x, vis.maxX - panelWidth)
            origin.x = max(origin.x, vis.minX)
            origin.y = min(origin.y, vis.maxY - panelHeight)
            origin.y = max(origin.y, vis.minY)
        }
        panel.setFrameOrigin(origin)

        panel.alphaValue = 0
        panel.orderFrontRegardless()

        // Load dotLottie before showing (non-fatal if it fails)
        do {
            let dotLottieFile = try await DotLottieFile.named("cat", bundle: .module)
            animView.loadAnimation(from: dotLottieFile)
        } catch {
            // toast still shows text
        }

        await NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.2
            panel.animator().alphaValue = 1
        }

        animView.play()

        try? await Task.sleep(for: .seconds(duration))

        animView.stop()

        await NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.4
            panel.animator().alphaValue = 0
        }

        try? await Task.sleep(for: .seconds(0.4))
    }
}
