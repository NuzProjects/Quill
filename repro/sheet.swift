import AVFoundation
import AppKit

let asset = AVURLAsset(url: URL(fileURLWithPath: CommandLine.arguments[1]))
let sem = DispatchSemaphore(value: 0)
Task {
	let track = try! await asset.loadTracks(withMediaType: .video)[0]
	let reader = try! AVAssetReader(asset: asset)
	let out = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
	reader.add(out); reader.startReading()
	let ci = CIContext()
	var frames: [(Double, CGImage, [UInt8])] = []
	while let s = out.copyNextSampleBuffer() {
		guard let pb = CMSampleBufferGetImageBuffer(s), CMSampleBufferGetPresentationTimeStamp(s).seconds > 6 else { continue }
		let img = CIImage(cvPixelBuffer: pb)
		let e = img.extent
		let crop = CGRect(x: 0, y: e.height * 0.38, width: e.width, height: e.height * 0.52)
		let cg = ci.createCGImage(img, from: crop)!
		var px = [UInt8](repeating: 0, count: 40 * 80)
		let c = CGContext(data: &px, width: 40, height: 80, bitsPerComponent: 8, bytesPerRow: 40, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
		c.draw(cg, in: CGRect(x: 0, y: 0, width: 40, height: 80))
		// keep only frames that differ from the last kept one
		if let last = frames.last, zip(last.2, px).filter({ abs(Int($0) - Int($1)) > 8 }).count < 4 { continue }
		frames.append((CMSampleBufferGetPresentationTimeStamp(s).seconds, cg, px))
	}
	// Spread at most 32 of the changed frames over the recording
	let n = frames.count
	let pick = n <= 40 ? Array(0..<n) : (0..<40).map { $0 * (n - 1) / 39 }
	let w = 220, h = Int(220.0 * Double(frames[0].1.height) / Double(frames[0].1.width))
	let cols = 8, rows = (pick.count + cols - 1) / cols
	let c = CGContext(data: nil, width: w * cols, height: h * rows, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
	c.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: w * cols, height: h * rows))
	for (i, f) in pick.enumerated() {
		c.draw(frames[f].1, in: CGRect(x: (i % cols) * w, y: (rows - 1 - i / cols) * h, width: w - 3, height: h - 3))
	}
	let data = NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .jpeg, properties: [.compressionFactor: 0.45])!
	try! data.write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
	print("changed frames: \(n)")
	sem.signal()
}
sem.wait()
