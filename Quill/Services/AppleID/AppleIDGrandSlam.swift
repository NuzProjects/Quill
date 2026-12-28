import Foundation

enum GrandSlamError: LocalizedError {
	case apple(code: Int, message: String)
	case badResponse(String)
	case wrongCode
	case cancelled
	case twoFactorFailed
	case unavailable(Int)

	var errorDescription: String? {
		switch self {
		case .apple(let code, let message):
			if code == -22406 { return String.localized("The Apple ID or password is incorrect.") }
			if code == -20970 { return String.localized("Apple didn't recognize this Apple ID. Check it for typos, or use the account's email address instead of a phone number.") + " (\(code))" }
			return "\(message) (\(code))"
		case .badResponse(let step): return String(format: String.localized("Apple sent an unexpected reply (%@). Try again."), step)
		case .wrongCode: return String.localized("That verification code is incorrect.")
		case .cancelled: return String.localized("Sign-in was cancelled.")
		case .twoFactorFailed: return String.localized("Two-factor verification didn't complete. Try signing in again.")
		case .unavailable(let status): return String(format: String.localized("Apple's sign-in service is busy right now (HTTP %lld). Try again in a minute."), status)
		}
	}
}

struct GrandSlamLogin {
	let adsid: String
	let idmsToken: String
	let sessionKey: Data
	let cookie: Data
	var name: String? = nil

	var identityToken: String {
		Data("\(adsid):\(idmsToken)".utf8).base64EncodedString()
	}
}

typealias VerificationCodeProvider = (_ sentBySMS: Bool) async -> String?

final class GrandSlamLookup {
	static let xcodeVersion = "26.5 (17F42)"

	static func plist(_ data: Data, step: String) throws -> [String: Any] {
		var bytes = [UInt8](data)
		if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { bytes.removeFirst(3) }
		while let first = bytes.first, first == 0 || first == 0x20 || first == 0x09 || first == 0x0A || first == 0x0D { bytes.removeFirst() }
		let trimmed = Data(bytes)
		if let value = try? PropertyListSerialization.propertyList(from: trimmed, format: nil) as? [String: Any] {
			return value
		}
		let wrapped = Data("<?xml version=\"1.0\" encoding=\"UTF-8\"?><plist version=\"1.0\">".utf8) + trimmed + Data("</plist>".utf8)
		if let value = try? PropertyListSerialization.propertyList(from: wrapped, format: nil) as? [String: Any] {
			return value
		}
		DevLog.shared.log(.warning, "Apple ID \(step): reply wasn't a plist (\(data.count) bytes)", category: "AppleID")
		throw GrandSlamError.badResponse(step)
	}

	static func send(_ request: URLRequest, step: String, attempts: Int = 3) async throws -> Data {
		var lastStatus = 0
		for attempt in 0..<attempts {
			let session = Self.session()
			defer { session.finishTasksAndInvalidate() }
			let (data, response) = try await session.data(for: request)
			let status = (response as? HTTPURLResponse)?.statusCode ?? 0
			if [502, 503, 504].contains(status) {
				lastStatus = status
				DevLog.shared.log(.warning, "Apple ID \(step): HTTP \(status), attempt \(attempt + 1)", category: "AppleID")
				if attempt + 1 < attempts { try await Task.sleep(nanoseconds: 3_000_000_000) }
				continue
			}
			if status >= 400 {
				DevLog.shared.log(.warning, "Apple ID \(step): HTTP \(status)", category: "AppleID")
			}
			return data
		}
		throw GrandSlamError.unavailable(lastStatus)
	}
	private static let lookupURL = URL(string: "https://gsa.apple.com/grandslam/GsService2/lookup")!

	let anisette: AnisetteProvider
	private var _endpoints: [String: String]?

	init(anisette: AnisetteProvider) {
		self.anisette = anisette
	}

	static func session() -> URLSession {
		let configuration = URLSessionConfiguration.ephemeral
		configuration.httpShouldUsePipelining = false
		configuration.httpMaximumConnectionsPerHost = 1
		configuration.timeoutIntervalForRequest = 25
		configuration.timeoutIntervalForResource = 60
		return URLSession(configuration: configuration)
	}

	func endpoint(_ key: String) async throws -> URL {
		if _endpoints == nil {
			let info = try await anisette.clientInfo()
			var request = URLRequest(url: Self.lookupURL)
			request.setValue(info.userAgent, forHTTPHeaderField: "User-Agent")
			request.setValue(Locale.current.identifier, forHTTPHeaderField: "X-Apple-I-Locale")
			request.setValue(TimeZone.current.identifier, forHTTPHeaderField: "X-Apple-I-TimeZone")
			request.setValue(info.clientInfo, forHTTPHeaderField: "X-MMe-Client-Info")
			request.setValue(anisette.deviceID, forHTTPHeaderField: "X-Mme-Device-Id")
			SignInRules.requestHeaders.forEach { request.setValue($1, forHTTPHeaderField: $0) }
			let data = try await Self.send(request, step: "lookup")
			guard let urls = try Self.plist(data, step: "lookup")["urls"] as? [String: String] else {
				throw GrandSlamError.badResponse("lookup")
			}
			_endpoints = urls
		}
		guard let value = _endpoints?[key], let url = URL(string: value) else { throw GrandSlamError.badResponse("lookup") }
		return url
	}

	func provisioningRequest(endpoint key: String, body: [String: Any], headers: [String: String]) async throws -> [String: Any] {
		var request = URLRequest(url: try await endpoint(key))
		request.httpMethod = "POST"
		request.setValue("text/x-xml-plist", forHTTPHeaderField: "Content-Type")
		request.setValue("en_US", forHTTPHeaderField: "Accept-Language")
		if let region = Locale.current.regionCode { request.setValue(region, forHTTPHeaderField: "X-MMe-Country") }
		SignInRules.requestHeaders.forEach { request.setValue($1, forHTTPHeaderField: $0) }
		headers.forEach { request.setValue($1, forHTTPHeaderField: $0) }
		request.httpBody = try PropertyListSerialization.data(fromPropertyList: ["Header": [String: Any](), "Request": body], format: .xml, options: 0)
		let data = try await Self.send(request, step: key)
		return try Self.operationResponse(data, step: key)
	}

	static func operationResponse(_ data: Data, step: String) throws -> [String: Any] {
		guard let response = try plist(data, step: step)["Response"] as? [String: Any] else {
			throw GrandSlamError.badResponse(step)
		}
		if let status = response["Status"] as? [String: Any], let code = (status["ec"] as? NSNumber)?.intValue, code != 0 {
			throw GrandSlamError.apple(code: code, message: (status["em"] as? String) ?? "")
		}
		return response
	}
}

final class GrandSlamClient {
	private let _lookup: GrandSlamLookup

	init(lookup: GrandSlamLookup) {
		self._lookup = lookup
	}

	private func _operation(_ name: String, username: String, parameters: [String: Any], attempts: Int = 3) async throws -> [String: Any] {
		let headers = try await _lookup.anisette.headers(lookup: _lookup)
		var anisette = headers.dictionary
		anisette["X-MMe-Client-Info"] = nil
		var clientData: [String: Any] = [
			"bootstrap": true,
			"icscrec": true,
			"pbe": false,
			"prkgen": true,
			"svct": "iCloud",
			"loc": anisette["X-Apple-Locale"] ?? "en_US"
		]
		SignInRules.clientData.forEach { clientData[$0] = $1 }
		anisette.forEach { clientData[$0] = $1 }
		if let routing = anisette["X-Apple-I-MD-RINFO"], let number = Int64(routing) {
			clientData["X-Apple-I-MD-RINFO"] = NSNumber(value: number)
		}

		var body: [String: Any] = ["o": name, "u": username, "cpd": clientData]
		parameters.forEach { body[$0] = $1 }

		var request = URLRequest(url: try await _lookup.endpoint("gsService"))
		request.httpMethod = "POST"
		request.setValue("text/x-xml-plist", forHTTPHeaderField: "Content-Type")
		request.setValue("*/*", forHTTPHeaderField: "Accept")
		request.setValue(headers.userAgent, forHTTPHeaderField: "User-Agent")
		request.setValue(headers.clientInfo, forHTTPHeaderField: "X-MMe-Client-Info")
		SignInRules.requestHeaders.forEach { request.setValue($1, forHTTPHeaderField: $0) }
		request.httpBody = try PropertyListSerialization.data(
			fromPropertyList: ["Header": ["Version": "1.0.1"], "Request": body],
			format: .xml,
			options: 0
		)
		let data = try await GrandSlamLookup.send(request, step: name, attempts: attempts)
		return try GrandSlamLookup.operationResponse(data, step: name)
	}

	func authenticate(username: String, password: String, code: VerificationCodeProvider) async throws -> GrandSlamLogin {
		try await _authenticate(username: username.lowercased(), password: password, code: code, isRetry: false)
	}

	private func _authenticate(username: String, password: String, code: VerificationCodeProvider, isRetry: Bool) async throws -> GrandSlamLogin {
		var srp = SRPClient()
		let protocols = ["s2k", "s2k_fo"]
		let parameters: [String: Any] = ["ps": protocols, "A2k": srp.publicKey]
		let start = try await _start(username: username, parameters: parameters, isRetry: isRetry)
		guard
			let selected = start["sp"] as? String,
			let cookie = start["c"] as? String,
			let salt = start["s"] as? Data,
			let iterations = (start["i"] as? NSNumber)?.intValue,
			let serverKey = start["B"] as? Data
		else {
			DevLog.shared.log(.warning, "Apple ID init: reply was missing fields, got \(start.keys.sorted().joined(separator: ", "))", category: "AppleID")
			throw GrandSlamError.badResponse("init")
		}

		let proof = try srp.clientProof(
			username: username,
			password: password,
			salt: salt,
			iterations: iterations,
			legacy: selected == "s2k_fo",
			serverPublicKey: serverKey
		)
		let complete = try await _operation("complete", username: username, parameters: ["c": cookie, "M1": proof])
		guard
			let serverProof = complete["M2"] as? Data,
			serverProof == srp.expectedServerProof,
			let encrypted = complete["spd"] as? Data
		else { throw GrandSlamError.badResponse("complete") }

		let decrypted = try srp.decrypt(encrypted)
		let spd = try GrandSlamLookup.plist(decrypted, step: "session")
		guard
			let adsid = spd["adsid"] as? String,
			let idmsToken = spd["GsIdmsToken"] as? String,
			let sessionKey = spd["sk"] as? Data,
			let loginCookie = spd["c"] as? Data
		else { throw GrandSlamError.badResponse("session") }
		let fullName = [spd["fn"] as? String, spd["ln"] as? String].compactMap { $0 }.joined(separator: " ").trimmingCharacters(in: .whitespaces)
		let login = GrandSlamLogin(adsid: adsid, idmsToken: idmsToken, sessionKey: sessionKey, cookie: loginCookie, name: fullName.isEmpty ? nil : fullName)

		let status = complete["Status"] as? [String: Any]
		let mode = (status?["au"] as? String) ?? (spd["url"] as? String)
		let needsSecondFactor = mode == "trustedDeviceSecondaryAuth" || mode == "secondaryAuth" || (spd["status-code"] as? NSNumber)?.intValue == 409
		guard needsSecondFactor else { return login }
		guard !isRetry else { throw GrandSlamError.twoFactorFailed }

		try await _secondFactor(mode: mode, login: login, code: code)
		return try await _authenticate(username: username, password: password, code: code, isRetry: true)
	}

	/// The first request that names the account. Apple may refuse the helper's identity here, before looking at
	/// the password, and waiting doesn't change its mind, so a new identity is tried instead.
	private func _start(username: String, parameters: [String: Any], isRetry: Bool) async throws -> [String: Any] {
		let anisette = _lookup.anisette
		let began = Date()
		var tried = 1
		while true {
			do {
				let start = try await _operation("init", username: username, parameters: parameters, attempts: anisette.isEstablished ? 3 : 1)
				anisette.markEstablished()
				return start
			} catch let error as GrandSlamError {
				let isRefusal: Bool
				switch error {
				case .unavailable(let status): isRefusal = SignInRules.isIdentityRefusal(httpStatus: status)
				case .apple(let code, _): isRefusal = SignInRules.isIdentityRefusal(appleCode: code)
				default: isRefusal = false
				}
				// After the code, a new identity would only ask for another one.
				guard isRefusal, !isRetry, SignInRules.canTryAnotherIdentity(tried: tried, elapsed: Date().timeIntervalSince(began)) else { throw error }
				DevLog.shared.log(.warning, "Apple ID init: identity \(tried) refused, trying another", category: "AppleID")
				anisette.renewIdentity()
				tried += 1
			}
		}
	}

	private func _secondFactorRequest(_ url: URL, login: GrandSlamLogin, method: String = "GET", json: [String: Any]? = nil, extra: [String: String] = [:]) async throws -> (Int, Data) {
		let headers = try await _lookup.anisette.headers(lookup: _lookup)
		var request = URLRequest(url: url)
		request.httpMethod = method
		request.setValue("application/x-buddyml", forHTTPHeaderField: "Accept")
		request.setValue("application/x-plist", forHTTPHeaderField: "Content-Type")
		request.setValue(headers.userAgent, forHTTPHeaderField: "User-Agent")
		SignInRules.requestHeaders.forEach { request.setValue($1, forHTTPHeaderField: $0) }
		request.setValue(GrandSlamLookup.xcodeVersion, forHTTPHeaderField: "X-Xcode-Version")
		request.setValue(login.identityToken, forHTTPHeaderField: "X-Apple-Identity-Token")
		headers.dictionary.forEach { request.setValue($1, forHTTPHeaderField: $0) }
		if let json {
			request.setValue("application/json", forHTTPHeaderField: "Content-Type")
			request.setValue("application/json", forHTTPHeaderField: "Accept")
			request.httpBody = try JSONSerialization.data(withJSONObject: json)
		}
		extra.forEach { request.setValue($1, forHTTPHeaderField: $0) }
		let session = GrandSlamLookup.session()
		defer { session.finishTasksAndInvalidate() }
		let (data, response) = try await session.data(for: request)
		return ((response as? HTTPURLResponse)?.statusCode ?? 0, data)
	}

	private func _secondFactor(mode: String?, login: GrandSlamLogin, code: VerificationCodeProvider) async throws {
		if mode == "secondaryAuth" {
			let phone = ["id": 1]
			let (status, _) = try await _secondFactorRequest(
				URL(string: "https://gsa.apple.com/auth/verify/phone")!,
				login: login,
				method: "PUT",
				json: ["phoneNumber": phone, "mode": "sms"]
			)
			if (200..<300).contains(status) {
				guard let entered = await code(true) else { throw GrandSlamError.cancelled }
				let (verifyStatus, _) = try await _secondFactorRequest(
					URL(string: "https://gsa.apple.com/auth/verify/phone/securitycode")!,
					login: login,
					method: "POST",
					json: ["securityCode": ["code": entered], "phoneNumber": phone, "mode": "sms"]
				)
				guard (200..<300).contains(verifyStatus) else { throw GrandSlamError.wrongCode }
				return
			}
		}

		_ = try? await _secondFactorRequest(try await _lookup.endpoint("trustedDeviceSecondaryAuth"), login: login)
		guard let entered = await code(false) else { throw GrandSlamError.cancelled }
		let (_, data) = try await _secondFactorRequest(
			try await _lookup.endpoint("validateCode"),
			login: login,
			extra: ["security-code": entered]
		)
		if
			let plist = try? GrandSlamLookup.plist(data, step: "validate"),
			let errorCode = (plist["ec"] as? NSNumber)?.intValue, errorCode != 0
		{
			throw GrandSlamError.wrongCode
		}
	}

	func xcodeToken(for login: GrandSlamLogin) async throws -> (token: String, expiry: Date) {
		let app = "com.apple.gs.xcode.auth"
		let checksum = AppleIDCrypto.hmac(key: login.sessionKey, Data("apptokens".utf8) + Data(login.adsid.utf8) + Data(app.utf8))
		let response = try await _operation("apptokens", username: login.adsid, parameters: [
			"app": [app],
			"c": login.cookie,
			"t": login.idmsToken,
			"checksum": checksum
		])
		guard let encrypted = response["et"] as? Data else { throw GrandSlamError.badResponse("token") }
		let decrypted = try AppleIDCrypto.decryptGCM(encrypted, key: login.sessionKey)
		let plist = try GrandSlamLookup.plist(decrypted, step: "token")
		guard
			let tokens = plist["t"] as? [String: Any],
			let entry = tokens[app] as? [String: Any],
			let token = entry["token"] as? String
		else { throw GrandSlamError.badResponse("token") }
		let expiry = (entry["expiry"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue / 1000) } ?? Date().addingTimeInterval(3600 * 12)
		return (token, expiry)
	}
}
