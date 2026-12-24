// Copyright © 2024 Lakr Aream. All Rights Reserved.
// ORIGINALLY LICENSED UNDER GPL-3.0, MODIFIED FOR USE FOR FEATHER

import Foundation
import Vapor
import NIOSSL
import NIOTLS
import SwiftUI
import IDeviceSwift

class ServerInstaller: Identifiable, ObservableObject {
	let id = UUID()
	private(set) var port = Int.random(in: 4000...8000)
	private var _needsShutdown = false

	/// Serves the app over Wi-Fi to a second device instead of installing it here.
	let forAnotherDevice: Bool
	var packageUrl: URL?
	var app: AppInfoPresentable
	@ObservedObject var viewModel: InstallerStatusViewModel
	private var _server: Application?
	private(set) var startError: Error?

	init(app: AppInfoPresentable, viewModel: InstallerStatusViewModel, forAnotherDevice: Bool = false) {
		self.forAnotherDevice = forAnotherDevice
		self.app = app
		self.viewModel = viewModel
		var lastError: Error = ServerStartError.unavailable
		for attempt in 0..<5 {
			if attempt > 0 { port = Int.random(in: 4000...8000) }
			do {
				_server = try setupApp(port: port)
				try _configureRoutes()
				try _server?.server.start()
				_needsShutdown = true
				return
			} catch {
				lastError = error
				_server?.shutdown()
				_server = nil
			}
		}
		DevLog.shared.error(lastError, while: "Starting the install server", category: "Install")
		startError = lastError
	}

	enum ServerStartError: LocalizedError {
		case unavailable
		var errorDescription: String? { .localized("Quill couldn't start its install server. Close and reopen Quill, then try again.") }
	}

	deinit {
		_shutdownServer()
	}

	private func _configureRoutes() throws {
		_server?.get("*") { [weak self] req in
			guard let self else { return Response(status: .badGateway) }
			switch req.url.path {
			case plistEndpoint.path:
				self._updateStatus(.sendingManifest)
				return Response(status: .ok, version: req.version, headers: [
					"Content-Type": "text/xml",
				], body: .init(data: installManifestData))
			case displayImageSmallEndpoint.path:
				return Response(status: .ok, version: req.version, headers: [
					"Content-Type": "image/png",
				], body: .init(data: displayImageSmallData))
			case displayImageLargeEndpoint.path:
				return Response(status: .ok, version: req.version, headers: [
					"Content-Type": "image/png",
				], body: .init(data: displayImageLargeData))
			case payloadEndpoint.path:
				guard let packageUrl = packageUrl else {
					return Response(status: .notFound)
				}

				let size = (try? FileManager.default.attributesOfItem(atPath: packageUrl.path)[.size] as? NSNumber)?.int64Value ?? 0
				let header = req.headers.first(name: .range)
				let expected = PayloadRange.bytes(header: header, size: size)
				if self._began() { self._updateStatus(.sendingPayload) }
				DevLog.shared.log(.info, "iOS asked for the app (\(header ?? "whole file"), \(expected) of \(size) bytes)", category: "Install")

				return req.fileio.streamFile(
					at: packageUrl.path
				) { result in
					switch result {
					case .success:
						if self._finished(delivering: expected, of: size) { self._updateStatus(.installing) }
					case .failure(let error):
						self._failed(error, size: size)
					}
				}
			case sharePath where self.forAnotherDevice:
				var headers = HTTPHeaders()
				headers.add(name: .contentType, value: "text/html; charset=utf-8")
				let page = DeviceShare.page(appName: self.app.name ?? "App", installLink: self.iTunesLinkExternal)
				return Response(status: .ok, headers: headers, body: .init(string: page))
			// Not while sharing: anyone on the Wi-Fi could guess it, while the other page needs the QR code.
			case "/install" where !self.forAnotherDevice:
				var headers = HTTPHeaders()
				headers.add(name: .contentType, value: "text/html")
				return Response(status: .ok, headers: headers, body: .init(string: self.html))
			default:
				return Response(status: .notFound)
			}
		}
	}

	// iOS reads big apps in several overlapping requests and cancels some of them, so one cut-off
	// request isn't a failed install. Count what was delivered and only give up when none are left running.
	private let _lock = NSLock()
	private var _active = 0
	private var _delivered: Int64 = 0

	/// Notes that a request started. False once the whole app has already been delivered.
	private func _began() -> Bool {
		_lock.lock(); defer { _lock.unlock() }
		_active += 1
		return _delivered == 0
	}

	/// Notes a request that finished. True once every byte of the app has been delivered.
	private func _finished(delivering bytes: Int64, of size: Int64) -> Bool {
		_lock.lock(); defer { _lock.unlock() }
		_active = max(0, _active - 1)
		_delivered += bytes
		return size > 0 && _delivered >= size
	}

	private func _failed(_ error: Error, size: Int64) {
		_lock.lock()
		_active = max(0, _active - 1)
		_lock.unlock()
		DevLog.shared.log(.warning, "iOS closed a download of the app early: \(InstallErrorExplainer.rawMessage(for: error))", category: "Install")

		DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
			guard let self else { return }
			self._lock.lock()
			let stalled = self._active == 0 && self._delivered < size
			let delivered = self._delivered
			self._lock.unlock()
			guard stalled, case .sendingPayload = self.viewModel.status else { return }
			DevLog.shared.log(.error, "iOS stopped downloading the app after \(delivered) of \(size) bytes", category: "Install")
			self.viewModel.status = .broken(error)
		}
	}

	private func _shutdownServer() {
		guard _needsShutdown else { return }

		_needsShutdown = false
		_server?.server.shutdown()
		_server?.shutdown()
	}

	private func _updateStatus(_ newStatus: InstallerStatusViewModel.InstallerStatus) {
		DispatchQueue.main.async {
			self.viewModel.status = newStatus
		}
	}

	var sharePath: String { "/\(id.uuidString)" }

	/// Sharing always uses plain HTTP on the Wi-Fi address, whatever the installation settings say.
	func getServerMethod() -> Int {
		if forAnotherDevice { return 1 }
		return UserDefaults.standard.object(forKey: "Feather.serverMethod") as? Int ?? 1
	}

	func getIPFix() -> Bool {
		!forAnotherDevice && UserDefaults.standard.bool(forKey: "Feather.ipFix")
	}
}
