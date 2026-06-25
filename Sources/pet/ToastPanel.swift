import AppKit
import Lottie

@MainActor
class ToastPanel {
    static func show(message: String, for duration: TimeInterval) async {
        let (panel, animView) = makePanel(message: message)
        let size = panel.frame.size
        positionPanel(panel, size: size)

        panel.alphaValue = 0
        panel.orderFrontRegardless()

        // Trail the cursor while the toast is up. It's an accessory app so the
        // cursor lives in other apps — a global monitor is what sees those moves.
        let moveMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.mouseMoved, .leftMouseDragged, .rightMouseDragged]
        ) { _ in
            MainActor.assumeIsolated {
                positionPanel(panel, size: size)
            }
        }
        defer {
            if let moveMonitor {
                NSEvent.removeMonitor(moveMonitor)
            }
        }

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
        let attributedMessage = MessageText.attributed(message, font: font, color: .white)

        // Build the label up front and let it measure itself, constrained to
        // maxTextWidth. Asking the text field for its fittingSize wraps and
        // sizes exactly the way it'll render, so nothing gets clipped.
        let label = NSTextField(wrappingLabelWithString: "")
        label.attributedStringValue = attributedMessage
        label.preferredMaxLayoutWidth = maxTextWidth
        let textSize = label.fittingSize
        let textWidth  = ceil(textSize.width)
        let textHeight = ceil(textSize.height)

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
