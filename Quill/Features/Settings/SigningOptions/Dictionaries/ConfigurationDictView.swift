import SwiftUI
import NimbleViews

struct ConfigurationDictView: View {
	@State private var _isAddingPresenting = false

	var title: String
	@Binding var dataDict: [String: String]
	var howTo: String = ""
	var emptyTitle: String = ""
	var emptyMessage: String = ""

	var body: some View {
		NBList(title, type: .list) {
			if !howTo.isEmpty {
				Section {
					Label {
						Text(howTo).font(.subheadline).foregroundStyle(.secondary)
					} icon: {
						Image(systemName: "lightbulb").foregroundStyle(.tint)
					}
				} header: {
					Text(.localized("How It Works"))
				}
			}
			if dataDict.isEmpty {
				Section {
					VStack(spacing: 8) {
						Image(systemName: "text.badge.plus").font(.largeTitle).foregroundStyle(.secondary)
						Text(emptyTitle.isEmpty ? .localized("No Rules Yet") : emptyTitle).font(.headline)
						Text(emptyMessage).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
						Button(.localized("Add a Rule")) { _isAddingPresenting = true }
							.buttonStyle(.borderedProminent)
							.padding(.top, 4)
					}
					.frame(maxWidth: .infinity)
					.padding(.vertical, 12)
				}
			}
			ForEach(dataDict.sorted(by: { $0.key < $1.key }), id: \.key) { key, value in
				Section(key) {
					Text(value).swipeActions(edge: .trailing) {
						_actions(key: key)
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
