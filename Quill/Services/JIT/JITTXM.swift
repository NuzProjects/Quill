import Foundation

/// Whether this device guards memory with TXM. If it does, attaching a debugger isn't enough
/// and the app has to cooperate through the JIT script.
enum JITTXM {
	static var isPresent: Bool {
		guard #available(iOS 26, *) else { return false }
		// If the device tree can't be read, run the script: it also turns JIT on without TXM.
		return memoryMapKeys()?.contains("TXM") ?? true
	}

	private static func memoryMapKeys() -> [String]? {
		typealias EntryFromPath = @convention(c) (UInt32, UnsafePointer<CChar>) -> UInt32
		typealias CreateProperty = @convention(c) (UInt32, CFString, CFAllocator?, UInt32) -> Unmanaged<CFTypeRef>?
		typealias Release = @convention(c) (UInt32) -> Int32

		guard
			let iokit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW),
			let entrySymbol = dlsym(iokit, "IORegistryEntryFromPath"),
			let propertySymbol = dlsym(iokit, "IORegistryEntryCreateCFProperty"),
			let releaseSymbol = dlsym(iokit, "IOObjectRelease")
		else { return nil }

		let entry = unsafeBitCast(entrySymbol, to: EntryFromPath.self)(0, "IODeviceTree:/chosen/memory-map")
		guard entry != 0 else { return nil }
		defer { _ = unsafeBitCast(releaseSymbol, to: Release.self)(entry) }

		let property = unsafeBitCast(propertySymbol, to: CreateProperty.self)(entry, "IORegistryEntryPropertyKeys" as CFString, nil, 0)
		return property?.takeRetainedValue() as? [String]
	}
}
