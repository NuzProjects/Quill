import Foundation
import CryptoKit
import Network
import SwiftASN1
import UIKit
import X509

// `X509.` is spelled out: Quill has its own `Certificate` type, for provisioning profiles.

/// A certificate for the install server, made on this device, so installing doesn't depend on
/// a hosted one. It only names 127.0.0.1, and the key that could issue more is never saved.
enum LocalCertificate {
	private static var _folder: URL {
		URL.applicationSupportDirectory.appendingPathComponent("LocalCertificate", isDirectory: true)
	}

	/// The server's certificate followed by the one the person trusts.
	static var chainURL: URL { _folder.appendingPathComponent("server.crt") }
	static var keyURL: URL { _folder.appendingPathComponent("server.pem") }
	private static var _rootURL: URL { _folder.appendingPathComponent("Quill.cer") }

	static var exists: Bool {
		[chainURL, keyURL, _rootURL].allSatisfy { FileManager.default.fileExists(atPath: $0.path) }
	}

	static var isTrusted: Bool {
		guard let pem = try? String(contentsOf: chainURL, encoding: .utf8) else { return false }
		return ServerInstaller.isTrusted(pem: pem)
	}

	/// Replaces the certificate. The new one has to be installed and trusted again.
	static func make() throws {
		let now = Date()
		// iOS refuses server certificates that last longer than 825 days.
		let end = now.addingTimeInterval(820 * 86_400)
		let start = now.addingTimeInterval(-86_400)

		let rootKey = X509.Certificate.PrivateKey(P256.Signing.PrivateKey())
		let rootName = try DistinguishedName {
			CommonName("Quill Local Install (\(UIDevice.current.model))")
		}
		let root = try X509.Certificate(
			version: .v3,
			serialNumber: X509.Certificate.SerialNumber(),
			publicKey: rootKey.publicKey,
			notValidBefore: start,
			notValidAfter: end,
			issuer: rootName,
			subject: rootName,
			signatureAlgorithm: .ecdsaWithSHA256,
			extensions: try X509.Certificate.Extensions {
				Critical(BasicConstraints.isCertificateAuthority(maxPathLength: 0))
				Critical(KeyUsage(keyCertSign: true))
			},
			issuerPrivateKey: rootKey
		)

		let key = P256.Signing.PrivateKey()
		let leaf = try X509.Certificate(
			version: .v3,
			serialNumber: X509.Certificate.SerialNumber(),
			publicKey: X509.Certificate.PrivateKey(key).publicKey,
			notValidBefore: start,
			notValidAfter: end,
			issuer: rootName,
			subject: try DistinguishedName { CommonName("127.0.0.1") },
			signatureAlgorithm: .ecdsaWithSHA256,
			extensions: try X509.Certificate.Extensions {
				Critical(BasicConstraints.notCertificateAuthority)
				KeyUsage(digitalSignature: true)
				try ExtendedKeyUsage([.serverAuth])
				SubjectAlternativeNames([.ipAddress(ASN1OctetString(contentBytes: [127, 0, 0, 1]))])
			},
			issuerPrivateKey: rootKey
		)

		var serializer = DER.Serializer()
		try serializer.serialize(root)

		try FileManager.default.createDirectory(at: _folder, withIntermediateDirectories: true)
		try Data(serializer.serializedBytes).write(to: _rootURL, options: .atomic)
		let chain = try leaf.serializeAsPEM().pemString + "\n" + root.serializeAsPEM().pemString + "\n"
		try Data(chain.utf8).write(to: chainURL, options: .atomic)
		try Data(key.pemRepresentation.utf8).write(to: keyURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
	}

	/// Hands the certificate to Safari, which is what lets iOS offer to install it.
	@MainActor
	static func offerToInstall() throws {
		let certificate = try Data(contentsOf: _rootURL)
		let parameters = NWParameters.tcp
		parameters.requiredInterfaceType = .loopback
		let listener = try NWListener(using: parameters)

		// Safari comes to the front, so Quill needs a moment more to answer it.
		var task = UIBackgroundTaskIdentifier.invalid
		let stop = {
			listener.cancel()
			if task != .invalid {
				UIApplication.shared.endBackgroundTask(task)
				task = .invalid
			}
		}
		task = UIApplication.shared.beginBackgroundTask(expirationHandler: stop)

		listener.newConnectionHandler = { connection in
			connection.start(queue: .main)
			connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { _, _, _, _ in
				let header = "HTTP/1.1 200 OK\r\nContent-Type: application/x-x509-ca-cert\r\nContent-Disposition: attachment; filename=\"Quill.cer\"\r\nContent-Length: \(certificate.count)\r\nConnection: close\r\n\r\n"
				connection.send(content: Data(header.utf8) + certificate, completion: .contentProcessed { _ in connection.cancel() })
			}
		}
		listener.stateUpdateHandler = { state in
			if case .ready = state, let port = listener.port, let url = URL(string: "http://127.0.0.1:\(port.rawValue)/Quill.cer") {
				UIApplication.shared.open(url)
			}
		}
		listener.start(queue: .main)
		DispatchQueue.main.asyncAfter(deadline: .now() + 25, execute: stop)
	}
}
