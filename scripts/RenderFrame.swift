import AppKit
import Lottie

// Renders frame 0 of a Lottie animation, crops tightly to the cat (ignoring the
// stray floating element in the top-left), and writes a square PNG of the given
// size. Usage: RenderFrame <json> <out.png> <size>
let args = CommandLine.arguments
let jsonPath = args[1]
let outPath = args[2]
let outSize = Int(args[3])!

guard let animation = LottieAnimation.filepath(jsonPath) else {
    fputs("could not load animation\n", stderr); exit(1)
}

let view = LottieAnimationView(
    animation: animation,
    configuration: LottieConfiguration(renderingEngine: .mainThread)
)
let w = animation.size.width, h = animation.size.height
view.frame = CGRect(x: 0, y: 0, width: w, height: h)
view.currentFrame = 0
view.layoutSubtreeIfNeeded()
view.forceDisplayUpdate()

// Render the frame to a known-size RGBA bitmap we can inspect pixel by pixel.
let pw = Int(w), ph = Int(h)
let cs = CGColorSpaceCreateDeviceRGB()
guard let ctx = CGContext(data: nil, width: pw, height: ph, bitsPerComponent: 8,
                          bytesPerRow: pw * 4, space: cs,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
    fputs("no context\n", stderr); exit(1)
}
// CALayer renders top-down; flip so the cat is upright in the bitmap.
ctx.translateBy(x: 0, y: CGFloat(ph))
ctx.scaleBy(x: 1, y: -1)
view.layer?.render(in: ctx)
guard let frame = ctx.makeImage(), let data = ctx.data else {
    fputs("render failed\n", stderr); exit(1)
}

// Find the cat's bounding box from opaque pixels, ignoring the stray blob that
// floats in the top-left corner of the frame.
let buf = data.bindMemory(to: UInt8.self, capacity: pw * ph * 4)
var minX = pw, minY = ph, maxX = 0, maxY = 0
for y in 0..<ph {
    for x in 0..<pw {
        let alpha = buf[(y * pw + x) * 4 + 3]
        guard alpha > 20 else { continue }
        if Double(x) < Double(pw) * 0.30 && Double(y) < Double(ph) * 0.40 { continue }
        minX = min(minX, x); minY = min(minY, y)
        maxX = max(maxX, x); maxY = max(maxY, y)
    }
}
let crop = CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
guard let cat = frame.cropping(to: crop) else { fputs("crop failed\n", stderr); exit(1) }

// Center the cropped cat on a square transparent canvas with a little padding.
let canvas = NSImage(size: NSSize(width: outSize, height: outSize))
canvas.lockFocus()
let pad = CGFloat(outSize) * 0.10
let avail = CGFloat(outSize) - pad * 2
let cw = CGFloat(cat.width), ch = CGFloat(cat.height)
let scale = min(avail / cw, avail / ch)
let dw = cw * scale, dh = ch * scale
let rect = NSRect(x: (CGFloat(outSize) - dw) / 2, y: (CGFloat(outSize) - dh) / 2, width: dw, height: dh)
NSGraphicsContext.current?.imageInterpolation = .high
NSImage(cgImage: cat, size: .zero).draw(in: rect)
canvas.unlockFocus()

guard let tiff = canvas.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiff),
      let png = bitmap.representation(using: .png, properties: [:]) else {
    fputs("encode failed\n", stderr); exit(1)
}
try! png.write(to: URL(fileURLWithPath: outPath))
