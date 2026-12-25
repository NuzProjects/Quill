import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

/// The other end of a WireGuard tunnel, just enough of it to loop this device back to itself.
///
/// The WireGuard app sends everything for 10.7.0.1 to Quill on 127.0.0.1. Quill swaps each packet's
/// source and destination and sends it back, so it arrives as if another computer on 10.7.0.1 had
/// connected. That's what idevice needs, without the VPN entitlement free Apple IDs don't get.
final class WireGuardLoopback {
	static let port: UInt16 = 51820
	private static let deviceAddress: [UInt8] = [10, 7, 0, 1]

	// Fixed keys, so the tunnel still works after Quill is reinstalled. They protect nothing:
	// both ends are on this device and the only traffic is the device talking to itself.
	private static let privateKey = Data(base64Encoded: "kJuWEQfA2MEu7Us7XMCt6ATuPnIYe1U4k4Oija8N9n0=")!
	private static let publicKey = Data(base64Encoded: "foHkFSDmi3we6yewwhR+Fjatc2JhejM0aS4xEJqe9CI=")!
	private static let peerKey = Data(base64Encoded: "egfmX531HWx/y1nQD19eSOytMwjb84EoLQKCdhUHpHs=")!

	/// The file the WireGuard app imports.
	static let configuration = """
		[Interface]
		PrivateKey = cH5vqRZSfbfolc0YA+xP9qcvrfQhn4lX+lDX39/5VVo=
		Address = 10.7.0.10/24

		[Peer]
		PublicKey = foHkFSDmi3we6yewwhR+Fjatc2JhejM0aS4xEJqe9CI=
		AllowedIPs = 10.7.0.1/32
		Endpoint = 127.0.0.1:51820

		"""

	private struct Session {
		let index: Data
		let peerIndex: Data
		let receiveKey: SymmetricKey
		let sendKey: SymmetricKey
		var counter: UInt64 = 0
	}

	/// Newest last. WireGuard rekeys every two minutes and may still be using the one before.
	private var sessions: [Session] = []
	private let ephemeral: () -> Data
	private let index: () -> UInt32

	init(
		ephemeral: @escaping () -> Data = { Curve25519.KeyAgreement.PrivateKey().rawRepresentation },
		index: @escaping () -> UInt32 = { UInt32.random(in: .min ... .max) }
	) {
		self.ephemeral = ephemeral
		self.index = index
	}

	/// What to send back for a datagram from the WireGuard app, or nil to stay quiet.
	func reply(to datagram: Data) -> Data? {
		let message = Data(datagram) // indices start at 0
		guard message.count >= 32, message[1] == 0, message[2] == 0, message[3] == 0 else { return nil }
		switch message[0] {
		case 1: return try? _handshake(message)
		case 4: return try? _transport(message)
		default: return nil
		}
	}

	// MARK: - Handshake (Noise_IKpsk2, responder side)

	private func _handshake(_ message: Data) throws -> Data? {
		guard
			message.count == 148,
			Self._mac(to: Self.publicKey, message.prefix(116)) == message.subdata(in: 116..<132)
		else { return nil }

		let privateKey = try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: Self.privateKey)
		var chain = BLAKE2s.hash(Data("Noise_IKpsk2_25519_ChaChaPoly_BLAKE2s".utf8))
		var hash = BLAKE2s.hash(chain + Data("WireGuard v1 zx2c4 Jason@zx2c4.com".utf8))
		hash = BLAKE2s.hash(hash + Self.publicKey)

		let peerIndex = message.subdata(in: 4..<8)
		let peerEphemeral = message.subdata(in: 8..<40)
		chain = Self._kdf(chain, peerEphemeral, 1)[0]
		hash = BLAKE2s.hash(hash + peerEphemeral)

		var keys = Self._kdf(chain, try Self._agree(privateKey, peerEphemeral), 2)
		chain = keys[0]
		let encryptedStatic = message.subdata(in: 40..<88)
		let peerStatic = try Self._open(encryptedStatic, SymmetricKey(data: keys[1]), 0, hash)
		guard peerStatic == Self.peerKey else { return nil }
		hash = BLAKE2s.hash(hash + encryptedStatic)

		keys = Self._kdf(chain, try Self._agree(privateKey, peerStatic), 2)
		chain = keys[0]
		let encryptedTime = message.subdata(in: 88..<116)
		_ = try Self._open(encryptedTime, SymmetricKey(data: keys[1]), 0, hash)
		hash = BLAKE2s.hash(hash + encryptedTime)

		let ours = try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: ephemeral())
		let oursPublic = ours.publicKey.rawRepresentation
		chain = Self._kdf(chain, oursPublic, 1)[0]
		hash = BLAKE2s.hash(hash + oursPublic)
		chain = Self._kdf(chain, try Self._agree(ours, peerEphemeral), 1)[0]
		chain = Self._kdf(chain, try Self._agree(ours, peerStatic), 1)[0]
		keys = Self._kdf(chain, Data(count: 32), 3) // no preshared key
		chain = keys[0]
		hash = BLAKE2s.hash(hash + keys[1])
		let empty = try Self._seal(Data(), SymmetricKey(data: keys[2]), 0, hash)

		let ourIndex = Self._littleEndian(index())
		var response = Data([2, 0, 0, 0])
		for part in [ourIndex, peerIndex, oursPublic, empty] { response.append(part) }
		response += Self._mac(to: peerStatic, response)
		response += Data(count: 16)

		let transport = Self._kdf(chain, Data(), 2)
		sessions.removeAll { $0.index == ourIndex }
		sessions.append(Session(
			index: ourIndex,
			peerIndex: peerIndex,
			receiveKey: SymmetricKey(data: transport[0]),
			sendKey: SymmetricKey(data: transport[1])
		))
		if sessions.count > 3 { sessions.removeFirst() }
		return response
	}

	// MARK: - Data

	private func _transport(_ message: Data) throws -> Data? {
		let index = message.subdata(in: 4..<8)
		guard let position = sessions.lastIndex(where: { $0.index == index }) else { return nil }

		var counter: UInt64 = 0
		for offset in (8..<16).reversed() { counter = counter << 8 | UInt64(message[offset]) }

		var packet = try Self._open(message.subdata(in: 16..<message.count), sessions[position].receiveKey, counter, Data())
		// Only IPv4 for the loopback address. An empty packet is a keepalive.
		guard packet.count >= 20, packet[0] >> 4 == 4, packet.subdata(in: 16..<20).elementsEqual(Self.deviceAddress) else { return nil }

		// Swapping the addresses leaves the IP and TCP checksums correct.
		let source = packet.subdata(in: 12..<16)
		packet.replaceSubrange(12..<16, with: Self.deviceAddress)
		packet.replaceSubrange(16..<20, with: source)

		let sent = sessions[position].counter
		sessions[position].counter += 1
		var reply = Data([4, 0, 0, 0])
		reply += sessions[position].peerIndex
		reply += Self._littleEndian(sent)
		reply += try Self._seal(packet, sessions[position].sendKey, sent, Data())
		return reply
	}

	// MARK: - Primitives

	private static func _agree(_ key: Curve25519.KeyAgreement.PrivateKey, _ publicKey: Data) throws -> Data {
		let secret = try key.sharedSecretFromKeyAgreement(with: .init(rawRepresentation: publicKey))
		return secret.withUnsafeBytes { Data($0) }
	}

	private static func _nonce(_ counter: UInt64) throws -> ChaChaPoly.Nonce {
		try ChaChaPoly.Nonce(data: Data(count: 4) + _littleEndian(counter))
	}

	private static func _seal(_ plain: Data, _ key: SymmetricKey, _ counter: UInt64, _ authenticating: Data) throws -> Data {
		let box = try ChaChaPoly.seal(plain, using: key, nonce: _nonce(counter), authenticating: authenticating)
		return Data(box.ciphertext) + Data(box.tag)
	}

	private static func _open(_ sealed: Data, _ key: SymmetricKey, _ counter: UInt64, _ authenticating: Data) throws -> Data {
		let box = try ChaChaPoly.SealedBox(nonce: _nonce(counter), ciphertext: sealed.dropLast(16), tag: sealed.suffix(16))
		return Data(try ChaChaPoly.open(box, using: key, authenticating: authenticating))
	}

	private static func _mac(to publicKey: Data, _ message: Data) -> Data {
		BLAKE2s.hash(message, key: BLAKE2s.hash(Data("mac1----".utf8) + publicKey), length: 16)
	}

	private static func _hmac(_ key: Data, _ message: Data) -> Data {
		var block = [UInt8](key) // every key here is 32 bytes, under the 64-byte block
		block += [UInt8](repeating: 0, count: 64 - block.count)
		let inner = BLAKE2s.hash(Data(block.map { $0 ^ 0x36 }) + message)
		return BLAKE2s.hash(Data(block.map { $0 ^ 0x5c }) + inner)
	}

	private static func _kdf(_ key: Data, _ input: Data, _ count: Int) -> [Data] {
		let secret = _hmac(key, input)
		var output: [Data] = []
		var previous = Data()
		for number in 1...count {
			previous = _hmac(secret, previous + Data([UInt8(number)]))
			output.append(previous)
		}
		return output
	}

	private static func _littleEndian<T: FixedWidthInteger>(_ value: T) -> Data {
		withUnsafeBytes(of: value.littleEndian) { Data($0) }
	}
}

/// BLAKE2s (RFC 7693), which WireGuard uses and CryptoKit doesn't have.
enum BLAKE2s {
	private static let iv: [UInt32] = [
		0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
	]

	private static let sigma: [[Int]] = [
		[0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15],
		[14, 10, 4, 8, 9, 15, 13, 6, 1, 12, 0, 2, 11, 7, 5, 3],
		[11, 8, 12, 0, 5, 2, 15, 13, 10, 14, 3, 6, 7, 1, 9, 4],
		[7, 9, 3, 1, 13, 12, 11, 14, 2, 6, 5, 10, 4, 0, 15, 8],
		[9, 0, 5, 7, 2, 4, 10, 15, 14, 1, 11, 12, 6, 8, 3, 13],
		[2, 12, 6, 10, 0, 11, 8, 3, 4, 13, 7, 5, 15, 14, 1, 9],
		[12, 5, 1, 15, 14, 13, 4, 10, 0, 7, 6, 3, 9, 2, 8, 11],
		[13, 11, 7, 14, 12, 1, 3, 9, 5, 0, 15, 4, 8, 6, 2, 10],
		[6, 15, 14, 9, 11, 3, 0, 8, 12, 2, 13, 7, 1, 4, 10, 5],
		[10, 2, 8, 4, 7, 6, 1, 5, 15, 11, 9, 14, 3, 12, 13, 0],
	]

	static func hash(_ message: Data, key: Data = Data(), length: Int = 32) -> Data {
		var state = iv
		state[0] ^= 0x01010000 ^ UInt32(key.count) << 8 ^ UInt32(length)

		var input = [UInt8]()
		if !key.isEmpty {
			input = [UInt8](key) + [UInt8](repeating: 0, count: 64 - key.count)
		}
		input += message

		var offset = 0
		while input.count - offset > 64 {
			_compress(&state, input[offset..<offset + 64], total: offset + 64, last: false)
			offset += 64
		}
		var block = [UInt8](input[offset...])
		block += [UInt8](repeating: 0, count: 64 - block.count)
		_compress(&state, block[...], total: input.count, last: true)

		var digest = Data()
		for word in state {
			withUnsafeBytes(of: word.littleEndian) { digest.append(contentsOf: $0) }
		}
		return digest.prefix(length)
	}

	private static func _compress(_ state: inout [UInt32], _ block: ArraySlice<UInt8>, total: Int, last: Bool) {
		var words = [UInt32](repeating: 0, count: 16)
		for (position, byte) in block.enumerated() {
			words[position / 4] |= UInt32(byte) << (8 * (position % 4))
		}

		var v = state + iv
		v[12] ^= UInt32(truncatingIfNeeded: total)
		v[13] ^= UInt32(truncatingIfNeeded: UInt64(total) >> 32)
		if last { v[14] = ~v[14] }

		func rotate(_ value: UInt32, _ bits: UInt32) -> UInt32 {
			value >> bits | value << (32 - bits)
		}
		func mix(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ x: UInt32, _ y: UInt32) {
			v[a] = v[a] &+ v[b] &+ x
			v[d] = rotate(v[d] ^ v[a], 16)
			v[c] = v[c] &+ v[d]
			v[b] = rotate(v[b] ^ v[c], 12)
			v[a] = v[a] &+ v[b] &+ y
			v[d] = rotate(v[d] ^ v[a], 8)
			v[c] = v[c] &+ v[d]
			v[b] = rotate(v[b] ^ v[c], 7)
		}

		for s in sigma {
			mix(0, 4, 8, 12, words[s[0]], words[s[1]])
			mix(1, 5, 9, 13, words[s[2]], words[s[3]])
			mix(2, 6, 10, 14, words[s[4]], words[s[5]])
			mix(3, 7, 11, 15, words[s[6]], words[s[7]])
			mix(0, 5, 10, 15, words[s[8]], words[s[9]])
			mix(1, 6, 11, 12, words[s[10]], words[s[11]])
			mix(2, 7, 8, 13, words[s[12]], words[s[13]])
			mix(3, 4, 9, 14, words[s[14]], words[s[15]])
		}

		for i in 0..<8 { state[i] ^= v[i] ^ v[i + 8] }
	}
}
