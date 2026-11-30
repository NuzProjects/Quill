import Foundation
import CryptoKit
import CommonCrypto

/// Encrypts and decrypts password-protected backups.
///
/// File layout: "QUILLBK1", a 16-byte salt, the PBKDF2 round count (UInt32, big-endian),
/// then chunks of [final flag (1 byte)][sealed length (UInt32, big-endian)][AES-GCM box].
/// Each chunk's index and final flag are authenticated, so chunks can't be reordered,
/// dropped or cut off without the restore failing.
enum BackupCrypto {
	static let fileExtension = "quillbackup"
	private static let _magic = Data("QUILLBK1".utf8)
	private static let _chunkSize = 1 << 20
	private static let _rounds: UInt32 = 310_000

	enum Failure: LocalizedError {
		case notABackup, wrongPassword, damaged, keyDerivation
		var errorDescription: String? {
			switch self {
			case .notABackup: return .localized("This file isn't a Quill backup.")
			case .wrongPassword: return .localized("That password is wrong. Try again with the password you set when you made the backup.")
			case .damaged: return .localized("This backup is damaged or incomplete, so it can't be restored. Make a new backup if you can.")
			case .keyDerivation: return .localized("Quill couldn't prepare the encryption key. Try again.")
			}
		}
	}

	static func encrypt(_ source: URL, to destination: URL, password: String) throws {
		var salt = Data(count: 16)
		let status = salt.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!) }
		guard status == errSecSuccess else { throw Failure.keyDerivation }
		let key = try _key(password: password, salt: salt, rounds: _rounds)

		FileManager.default.createFile(atPath: destination.path, contents: nil)
		let input = try FileHandle(forReadingFrom: source)
		defer { try? input.close() }
		let output = try FileHandle(forWritingTo: destination)
		defer { try? output.close() }

		var header = _magic
		header.append(salt)
		header.append(_be32(_rounds))
		try output.write(contentsOf: header)

		var index: UInt64 = 0
		var current = try input.read(upToCount: _chunkSize) ?? Data()
		while true {
			let finished: Bool = try autoreleasepool {
				let next = try input.read(upToCount: _chunkSize) ?? Data()
				let isFinal = next.isEmpty
				let box = try AES.GCM.seal(current, using: key, authenticating: _aad(index: index, isFinal: isFinal))
				guard let sealed = box.combined else { throw Failure.damaged }
				var chunk = Data([isFinal ? 1 : 0])
				chunk.append(_be32(UInt32(sealed.count)))
				chunk.append(sealed)
				try output.write(contentsOf: chunk)
				current = next
				index += 1
				return isFinal
			}
			if finished { break }
		}
	}

	static func decrypt(_ source: URL, to destination: URL, password: String) throws {
		let input = try FileHandle(forReadingFrom: source)
		defer { try? input.close() }
		guard let magic = try input.read(upToCount: _magic.count), magic == _magic else { throw Failure.notABackup }
		guard let salt = try input.read(upToCount: 16), salt.count == 16,
			  let roundBytes = try input.read(upToCount: 4), roundBytes.count == 4 else { throw Failure.damaged }
		let rounds = _readBE32(roundBytes)
		guard rounds >= 10_000, rounds <= 10_000_000 else { throw Failure.damaged }
		let key = try _key(password: password, salt: salt, rounds: rounds)

		FileManager.default.createFile(atPath: destination.path, contents: nil)
		let output = try FileHandle(forWritingTo: destination)
		defer { try? output.close() }

		var index: UInt64 = 0
		var sawFinal = false
		while true {
			guard let flag = try input.read(upToCount: 1), flag.count == 1 else { break }
			guard !sawFinal, flag[flag.startIndex] <= 1 else { throw Failure.damaged }
			let isFinal = flag[flag.startIndex] == 1
			guard let lengthBytes = try input.read(upToCount: 4), lengthBytes.count == 4 else { throw Failure.damaged }
			let length = Int(_readBE32(lengthBytes))
			guard length >= 28, length <= _chunkSize + 28 else { throw Failure.damaged }
			guard let sealed = try input.read(upToCount: length), sealed.count == length else { throw Failure.damaged }
			let plain: Data
			do {
				plain = try AES.GCM.open(AES.GCM.SealedBox(combined: sealed), using: key, authenticating: _aad(index: index, isFinal: isFinal))
			} catch {
				// The very first chunk failing almost always means the password is wrong.
				throw index == 0 ? Failure.wrongPassword : Failure.damaged
			}
			try output.write(contentsOf: plain)
			index += 1
			sawFinal = isFinal
		}
		guard sawFinal else { throw Failure.damaged }
	}

	/// Whether a file starts like an encrypted backup.
	static func isEncryptedBackup(_ url: URL) -> Bool {
		guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
		defer { try? handle.close() }
		return (try? handle.read(upToCount: _magic.count)) == _magic
	}

	private static func _key(password: String, salt: Data, rounds: UInt32) throws -> SymmetricKey {
		let passwordData = Data(password.utf8)
		var derived = Data(count: 32)
		let status = derived.withUnsafeMutableBytes { derivedBytes in
			salt.withUnsafeBytes { saltBytes in
				passwordData.withUnsafeBytes { passwordBytes in
					CCKeyDerivationPBKDF(
						CCPBKDFAlgorithm(kCCPBKDF2),
						passwordBytes.baseAddress?.assumingMemoryBound(to: Int8.self),
						passwordData.count,
						saltBytes.baseAddress?.assumingMemoryBound(to: UInt8.self),
						salt.count,
						CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
						rounds,
						derivedBytes.baseAddress?.assumingMemoryBound(to: UInt8.self),
						32
					)
				}
			}
		}
		guard status == kCCSuccess else { throw Failure.keyDerivation }
		return SymmetricKey(data: derived)
	}

	private static func _aad(index: UInt64, isFinal: Bool) -> Data {
		var data = Data()
		for shift in stride(from: 56, through: 0, by: -8) { data.append(UInt8(truncatingIfNeeded: index >> UInt64(shift))) }
		data.append(isFinal ? 1 : 0)
		return data
	}

	private static func _be32(_ value: UInt32) -> Data {
		Data([UInt8(truncatingIfNeeded: value >> 24), UInt8(truncatingIfNeeded: value >> 16), UInt8(truncatingIfNeeded: value >> 8), UInt8(truncatingIfNeeded: value)])
	}

	private static func _readBE32(_ data: Data) -> UInt32 {
		let bytes = [UInt8](data)
		return UInt32(bytes[0]) << 24 | UInt32(bytes[1]) << 16 | UInt32(bytes[2]) << 8 | UInt32(bytes[3])
	}
}
