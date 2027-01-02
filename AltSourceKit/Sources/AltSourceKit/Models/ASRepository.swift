import Foundation
import SwiftUI

public struct ASRepository: Sendable, Decodable, Hashable, Identifiable {
	public var id: String?
	public var name: String?

	public var subtitle: String?
	public var description: String?
	public var website: URL?
	public var iconURL: URL?
	public var headerURL: URL?
	public var tintColor: Color?

	public var patreonURL: URL?
	public var userInfo: UserInfo?

	public var apps: [App]
	public var featuredApps: [App.ID]?
	public var news: [News]?

	public init(from decoder: any Decoder) throws {
		let container = try decoder.container(keyedBy: CodingKeys.self)
		self.id = try container.decodeIfPresent(String.self, forKey: .id)
		self.name = try container.decodeIfPresent(String.self, forKey: .name)

		self.subtitle = try container.decodeIfPresent(
			String.self,
			forKey: .subtitle
		)
		self.description = try container.decodeIfPresent(
			String.self,
			forKey: .description
		)
		self.website = try container.decodeIfPresent(URL.self, forKey: .website)
		self.iconURL = try container.decodeIfPresent(
			URL.self,
			forKey: .iconURL
		)
		self.headerURL = try container.decodeIfPresent(
			URL.self,
			forKey: .headerURL
		)
		self.tintColor =
			try container.decodeIfPresent(Color.self, forKey: .tintColor)

		let patreonString = try container.decodeIfPresent(String.self, forKey: .patreonURL)

		if
			let string = patreonString,
			!string.isEmpty,
			let url = URL(string: string)
		{
			self.patreonURL = url
		} else {
			self.patreonURL = nil
		}

		self.userInfo = try container.decodeIfPresent(
			UserInfo.self,
			forKey: .userInfo
		)

		let decodedApps = try container.decodeIfPresent([App].self, forKey: .apps)
		guard
			let apps = decodedApps,
			!apps.isEmpty
		else {
			throw NSError(
				domain: "QuillSources",
				code: 44521,
				userInfo: [
					NSLocalizedDescriptionKey: "This source does not contain any apps."
				]
			)
		}

		self.apps = apps
		self.featuredApps =
			try container.decodeIfPresent([App.ID].self, forKey: .featuredApps) ?? []
		self.news = try container.decodeIfPresent([News].self, forKey: .news) ?? []
	}

	public enum CodingKeys: String, CodingKey {
		case id = "identifier"
		case name,
			 subtitle,
			 description,
			 website,
			 patreonURL,
			 userInfo,
			 iconURL,
			 headerURL,
			 tintColor,
			 apps,
			 featuredApps,
			 news
	}

	public var currentIconURL: URL? {
		iconURL ?? apps.first?.iconURL
	}
}

extension ASRepository {
	public struct News: Sendable, Decodable, Hashable, Identifiable {
		public var id: String
		public var title: String
		public var caption: String
		public var tintColor: Color?
		public var imageURL: URL?
		public var url: URL?
		public var appID: App.ID?
		public var date: DateParsed?
		public var notify: Bool

		public init(from decoder: any Decoder) throws {
			let container = try decoder.container(keyedBy: CodingKeys.self)
			self.id = try container.decode(String.self, forKey: .id)
			self.title = try container.decode(String.self, forKey: .title)
			self.caption = try container.decode(String.self, forKey: .caption)
			self.tintColor = try container.decodeIfPresent(
				Color.self,
				forKey: .tintColor
			)
			self.imageURL = try container.decodeIfPresent(URL.self, forKey: .imageURL)
			self.url = try container.decodeIfPresent(URL.self, forKey: .url)
			self.appID = try container.decodeIfPresent(App.ID.self, forKey: .appID)
			self.date = try container.decodeIfPresent(DateParsed.self, forKey: .date)
			self.notify =
				try container.decodeIfPresent(Bool.self, forKey: .notify) ?? false
		}

		public enum CodingKeys: String, CodingKey {
			case id = "identifier"
			case title, caption, tintColor, imageURL, url, appID, date, notify
		}
	}
}

extension ASRepository {
	public struct Permission: Decodable, Hashable, Sendable {
		public var type: String
		public var usageDescription: String
	}
}

extension ASRepository {
	public struct AppPermissions: Decodable, Hashable, Sendable {
		public var entitlements: [Entitlement]?
		public var privacy: [Privacy]?

		public struct Entitlement: Decodable, Hashable, Sendable {
			public var name: String

			public init(from decoder: any Decoder) throws {
				let container = try decoder.singleValueContainer()
				self.name = try container.decode(String.self)
			}
		}

		public struct Privacy: Decodable, Hashable, Sendable {
			public var name: String
			public var usageDescription: String
		}

		public struct PrivacyDictionary: Decodable, Hashable, Sendable {
			private var _permissions: [String: String]

			public var privacyArray: [Privacy] {
				_permissions.map { Privacy(name: $0.key, usageDescription: $0.value) }
			}

			public init(from decoder: any Decoder) throws {
				let container = try decoder.singleValueContainer()
				self._permissions = try container.decode([String: String].self)
			}
		}

		public init(from decoder: any Decoder) throws {
			let container = try decoder.container(keyedBy: CodingKeys.self)
			self.entitlements = try? container.decodeIfPresent(
				[Entitlement].self,
				forKey: .entitlements
			)
			self.privacy = try? container.decodeIfPresent(
				[Privacy].self,
				forKey: .privacy
			)
			if self.privacy == nil {
				if let privacyDict = try? container.decodeIfPresent(
					PrivacyDictionary.self,
					forKey: .privacy
				) {
					self.privacy = privacyDict.privacyArray
				}
			}
		}

		public enum CodingKeys: String, CodingKey {
			case entitlements
			case privacy
		}
	}
}

extension ASRepository {
	public struct UserInfo: Decodable, Hashable, Sendable {
		public var patreonAccessToken: String?
	}
}
