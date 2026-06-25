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
        let outerPad: CGFloat = 12      // breathing room for the drop shadow
        let animSize: CGFloat = 56
        let gap: CGFloat = 4            // space between cat and the tail's tip
        let tailSize: CGFloat = 12      // how far the tail pokes out toward the cat
        let bubblePad: CGFloat = 14     // text inset inside the bubble
        let cornerRadius: CGFloat = 14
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

        let bubbleWidth  = bubblePad + textWidth + bubblePad
        let bubbleHeight = bubblePad + textHeight + bubblePad
        let contentHeight = max(animSize, bubbleHeight)
        let panelWidth  = outerPad + animSize + gap + tailSize + bubbleWidth + outerPad
        let panelHeight = outerPad + contentHeight + outerPad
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

        // The cat floats on its own, no box behind it.
        let animView = LottieAnimationView()
        animView.loopMode = .loop
        animView.contentMode = .scaleAspectFit
        animView.frame = NSRect(
            x: outerPad,
            y: outerPad + (contentHeight - animSize) / 2,
            width: animSize,
            height: animSize
        )
        bg.addSubview(animView)

        // The bubble: a rounded rect with a tail that points back at the cat.
        let bubbleRect = NSRect(
            x: outerPad + animSize + gap + tailSize,
            y: outerPad + (contentHeight - bubbleHeight) / 2,
            width: bubbleWidth,
            height: bubbleHeight
        )
        let catCenterY = animView.frame.midY
        let bubblePath = speechBubblePath(
            bubble: bubbleRect,
            cornerRadius: cornerRadius,
            tailSize: tailSize,
            tailTipY: catCenterY
        )

        let bubbleLayer = CAShapeLayer()
        bubbleLayer.path = bubblePath
        bubbleLayer.fillColor = NSColor(white: 0, alpha: 0.6).cgColor
        bubbleLayer.shadowColor = NSColor.black.cgColor
        bubbleLayer.shadowOpacity = 0.35
        bubbleLayer.shadowRadius = 8
        bubbleLayer.shadowOffset = CGSize(width: 0, height: -3)
        bg.layer?.addSublayer(bubbleLayer)

        label.frame = NSRect(
            x: bubbleRect.minX + bubblePad,
            y: bubbleRect.minY + bubblePad,
            width: textWidth,
            height: textHeight
        )
        bg.addSubview(label)

        panel.contentView = bg
        return (panel, animView)
    }

    /// Rounded-rect bubble with a triangular tail jutting out of its left edge,
    /// its tip aimed at `tailTipY` (the cat's vertical center).
    private static func speechBubblePath(
        bubble: NSRect,
        cornerRadius: CGFloat,
        tailSize: CGFloat,
        tailTipY: CGFloat
    ) -> CGPath {
        let path = CGMutablePath()
        path.addRoundedRect(in: bubble, cornerWidth: cornerRadius, cornerHeight: cornerRadius)

        // Keep the tail's base on the straight part of the left edge so it
        // doesn't collide with the rounded corners, then aim the tip at the cat.
        let tailHalf: CGFloat = 9
        let minBaseY = bubble.minY + cornerRadius + tailHalf
        let maxBaseY = bubble.maxY - cornerRadius - tailHalf
        let baseY = min(max(tailTipY, minBaseY), maxBaseY)
        let tipY = min(max(tailTipY, bubble.minY + cornerRadius), bubble.maxY - cornerRadius)

        path.move(to: CGPoint(x: bubble.minX, y: baseY + tailHalf))
        path.addLine(to: CGPoint(x: bubble.minX - tailSize, y: tipY))
        path.addLine(to: CGPoint(x: bubble.minX, y: baseY - tailHalf))
        path.closeSubpath()
        return path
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
