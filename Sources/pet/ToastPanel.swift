import AppKit
import Lottie

@MainActor
class ToastPanel {
    static func show(message: String, for duration: TimeInterval) async {
        let (panel, animView) = makePanel(message: message)
        positionPanel(panel, size: panel.frame.size)

        panel.alphaValue = 0
        panel.orderFrontRegardless()

        await loadAnimation(into: animView)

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

    private static func makePanel(message: String) -> (NSPanel, LottieAnimationView) {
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

        let animView = LottieAnimationView()
        animView.loopMode = .loop
        animView.contentMode = .scaleAspectFit
        animView.frame = NSRect(
            x: padding,
            y: padding + (contentHeight - animSize) / 2,
            width: animSize,
            height: animSize
        )
        bg.addSubview(animView)

        let label = NSTextField(wrappingLabelWithString: message)
        label.font = font
        label.textColor = .white
        label.frame = NSRect(
            x: padding + animSize + gap,
            y: padding + (contentHeight - textHeight) / 2,
            width: textWidth,
            height: textHeight
        )
        bg.addSubview(label)

        panel.contentView = bg
        return (panel, animView)
    }

    private static func positionPanel(_ panel: NSPanel, size: CGSize) {
        let cursor = NSEvent.mouseLocation
        let offset: CGFloat = 16
        var origin = NSPoint(x: cursor.x + offset, y: cursor.y - size.height - offset)

        if let screen = NSScreen.screens.first(where: { $0.frame.contains(cursor) }) ?? NSScreen.main {
            let vis = screen.visibleFrame
            origin.x = min(origin.x, vis.maxX - size.width)
            origin.x = max(origin.x, vis.minX)
            origin.y = min(origin.y, vis.maxY - size.height)
            origin.y = max(origin.y, vis.minY)
        }

        panel.setFrameOrigin(origin)
    }

    private static func loadAnimation(into animView: LottieAnimationView) async {
        do {
            let dotLottieFile = try await DotLottieFile.named("cat", bundle: .module)
            animView.loadAnimation(from: dotLottieFile)
        } catch {
            // toast still shows without animation
        }
    }
}
