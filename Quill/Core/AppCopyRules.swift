import Foundation

/// Naming for a second copy of an app, installed alongside the first.
enum AppCopyRules {
	/// The first number, from 2, whose identifier isn't taken.
	static func next(identifier: String, name: String, taken: Set<String>) -> (identifier: String, name: String) {
		// Copying a copy counts on from it, so "app.2" gives "app.3" and not "app.2.2".
		var base = identifier, baseName = name
		if let dot = base.lastIndex(of: "."), let number = Int(base[base.index(after: dot)...]), number >= 2, name.hasSuffix(" \(number)") {
			base = String(base[..<dot])
			baseName = String(name.dropLast(" \(number)".count))
		}
		let used = Set(taken.map { $0.lowercased() })
		var number = 2
		while used.contains("\(base).\(number)".lowercased()) { number += 1 }
		return ("\(base).\(number)", "\(baseName) \(number)")
	}
}
