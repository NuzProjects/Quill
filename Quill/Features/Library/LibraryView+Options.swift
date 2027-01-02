import Foundation

extension LibraryView {
	enum Scope: CaseIterable {
		case all
		case signed
		case imported

		var displayName: String {
			switch self {
			case .all: return .localized("All")
			case .signed: return .localized("Signed")
			case .imported: return .localized("Imported")
			}
		}
	}

	enum Layout: String, CaseIterable {
		case list
		case grid

		var displayName: String {
			switch self {
			case .list: return .localized("List")
			case .grid: return .localized("Grid")
			}
		}

		var icon: String {
			switch self {
			case .list: return "list.bullet"
			case .grid: return "square.grid.2x2"
			}
		}
	}

	enum Sort: String, CaseIterable {
		case dateSigned
		case name
		case size
		case expiresSoonest

		var displayName: String {
			switch self {
			case .dateSigned: return .localized("Date Signed")
			case .name: return .localized("Name")
			case .size: return .localized("Size")
			case .expiresSoonest: return .localized("Expires Soonest")
			}
		}

		var icon: String {
			switch self {
			case .dateSigned: return "calendar"
			case .name: return "textformat"
			case .size: return "internaldrive"
			case .expiresSoonest: return "clock.badge.exclamationmark"
			}
		}
	}
}
