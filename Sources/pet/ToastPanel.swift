import AppKit
import Lottie

@MainActor
class ToastPanel {
    static func show(message: String, for duration: TimeInterval) async {
        let padding: CGFloat = 20
        let animSize: CGFloat = 48
        let gap: CGFloat = 8
        let font = NSFont.systemFont(ofSize: 16, weight: .medium)
        let textSize = (message as NSString).size(withAttributes: [.font: font])

        let contentWidth  = animSize + gap + textSize.width
        let contentHeight = max(animSize, textSize.height)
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
        bg.layer?.backgroundColor = NSColor(white: 0, alpha: 0.75).cgColor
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
        let labelY = padding + (contentHeight - textSize.height) / 2
        let label = NSTextField(labelWithString: message)
        label.font = font
        label.textColor = .white
        label.frame = NSRect(x: labelX, y: labelY, width: textSize.width, height: textSize.height)
        bg.addSubview(label)

        panel.contentView = bg
        panel.center()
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
