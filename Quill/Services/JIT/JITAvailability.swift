import Foundation

/// Where built-in JIT can run. The engine needs the newer idevice calls, which are
/// only linked into the iPhone and iPad build (see scripts/use-jit-idevice.sh).
enum JITAvailability {
	static var isSupported: Bool {
		#if targetEnvironment(simulator) || targetEnvironment(macCatalyst)
		return false
		#else
		if #available(iOS 17.4, *) { return true }
		return false
		#endif
	}
}

/// An installed app that JIT can be turned on for.
struct JITApp: Identifiable, Hashable {
	let bundleID: String
	let name: String

	var id: String { bundleID }
}

enum JITError: LocalizedError {
	case unsupported
	case noPairingFile
	case unreachable(String)
	case device(String)
	case diskImage(String)

	var errorDescription: String? {
		switch self {
		case .unsupported:
			return String.localized("Built-in JIT needs iOS 17.4 or later on an iPhone or iPad.")
		case .noPairingFile:
			return String.localized("Import your pairing file first. Built-in JIT uses it to talk to your device.")
		case .unreachable(let detail):
			return String.localized("Quill couldn't reach your device. Connect LocalDevVPN while on Wi-Fi or in Airplane Mode, then try again.") + "\n\n" + detail
		case .device(let detail):
			return detail
		case .diskImage(let detail):
			return String.localized("Quill couldn't set up the developer disk image.") + "\n\n" + detail
		}
	}
}
