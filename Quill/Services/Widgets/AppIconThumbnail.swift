import UIKit

enum AppIconThumbnail {
	/// An app's icon as a small PNG, for widgets and Spotlight.
	static func png(of app: URL) -> Data? {
		guard let image = iconTest(app) else { return nil }
		let size = CGSize(width: 120, height: 120)
		let format = UIGraphicsImageRendererFormat()
		format.scale = 1
		return UIGraphicsImageRenderer(size: size, format: format).image { _ in
			image.draw(in: CGRect(origin: .zero, size: size))
		}.pngData()
	}
}
