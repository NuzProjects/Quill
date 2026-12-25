import SwiftUI
import NimbleViews

struct ConfigurationDictView: View {
	@State private var _isAddingPresenting = false

	var title: String
	@Binding var dataDict: [String: String]
	var howTo: String = ""
	var emptyMessage: String = ""

	var body: some View {
		NBList(title) {
			NBSection(.localized("Rules")) {
				ForEach(dataDict.sorted(by: { $0.key < $1.key }), id: \.key) { key, value in
					VStack(alignment: .leading, spacing: 2) {
						Text(key)
						Text(value).font(.subheadline).foregroundStyle(.secondary)
					}
					.swipeActions(edge: .trailing) {
						_actions(key: key)
					}
				}
				Button(.localized("Add a Rule"), systemImage: "plus") { _isAddingPresenting = true }
			} footer: {
				VStack(alignment: .leading, spacing: 6) {
					Text(howTo)
					if dataDict.isEmpty {
						Text(emptyMessage)
					}
				}
			}
		}
		.animation(.smooth, value: dataDict)
		.toolbar {
			NBToolbarButton(
				systemImage: "plus",
				style: .icon,
				placement: .topBarTrailing
			) {
				_isAddingPresenting = true
			}
		}
		.navigationDestination(isPresented: $_isAddingPresenting) {
			ConfigurationDictAddView(dataDict: $dataDict)
		}
	}
}

extension ConfigurationDictView {
	@ViewBuilder
	private func _actions(key: String) -> some View {
		Button(role: .destructive) {
			dataDict.removeValue(forKey: key)
		} label: {
			Label(.localized("Delete"), systemImage: "trash")
		}
	}
}
