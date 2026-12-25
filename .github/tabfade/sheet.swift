import AVFoundation
import AppKit

// Turns a recording into one contact sheet of the top of the screen, one frame every 0.1 s after things move.
let args = CommandLine.arguments
let asset = AVURLAsset(url: URL(fileURLWithPath: args[1]))
let generator = AVAssetImageGenerator(asset: asset)
generator.requestedTimeToleranceBefore = .zero
generator.requestedTimeToleranceAfter = .zero
generator.appliesPreferredTrackTransform = true
let length = CMTimeGetSeconds(asset.duration)
var frames: [(Double, CGImage, [UInt8])] = []
func thumb(_ image: CGImage) -> [UInt8] {
	var pixels = [UInt8](repeating: 0, count: 40 * 30)
	let ctx = CGContext(data: &pixels, width: 40, height: 30, bitsPerComponent: 8, bytesPerRow: 40, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
	ctx.draw(image, in: CGRect(x: 0, y: 0, width: 40, height: 30))
	return pixels
}
var t = 0.0
while t < length, frames.count < 60 {
	if let full = try? generator.copyCGImage(at: CMTime(seconds: t, preferredTimescale: 600), actualTime: nil),
	   let top = full.cropping(to: CGRect(x: 0, y: 0, width: full.width, height: full.height / 4)) {
		let small = thumb(top)
		if frames.last.map({ zip($0.2, small).contains { abs(Int($0) - Int($1)) > 6 } }) ?? true { frames.append((t, top, small)) }
	}
	t += 0.066
}
let cols = 5, w = 300, h = w * frames[0].1.height / frames[0].1.width
let rows = (frames.count + cols - 1) / cols
let sheet = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: cols * (w + 6), pixelsHigh: rows * (h + 6), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: sheet)
NSColor.red.setFill()
NSRect(x: 0, y: 0, width: sheet.pixelsWide, height: sheet.pixelsHigh).fill()
for (i, f) in frames.enumerated() {
	let rect = NSRect(x: (i % cols) * (w + 6), y: (rows - 1 - i / cols) * (h + 6), width: w, height: h)
	NSGraphicsContext.current!.cgContext.draw(f.1, in: rect)
	String(format: "%.2f", f.0).draw(at: NSPoint(x: rect.midX - 15, y: rect.minY + 4), withAttributes: [.foregroundColor: NSColor.yellow, .font: NSFont.systemFont(ofSize: 14)])
}
try! sheet.representation(using: .jpeg, properties: [.compressionFactor: 0.65])!.write(to: URL(fileURLWithPath: args[2]))
