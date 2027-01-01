import SwiftUI
import NimbleViews

/// Explains what LiveContainer does before Quill hands an app to it, and offers to install
/// LiveContainer when it's missing. Shown the first time a person chooses "Run in LiveContainer"
/// and whenever LiveContainer isn't installed yet.
struct LiveContainerInfoView: View {
	@Environment(\.dismiss) private var dismiss
	@AppStorage("Quill.liveContainerExplainerSeen") private var _seen = false

	let app: AppInfoPresentable

	private var _isInstalled: Bool { LiveContainerHandoff.isInstalled }

	var body: some View {
		NBNavigationView(.localized("LiveContainer"), displayMode: .inline) {
			Form {
				Section {
					VStack(spacing: 10) {
						Image(systemName: "square.stack.3d.up.fill")
							.font(.system(size: 52))
							.foregroundStyle(.tint)
							.padding(.top, 4)
						Text("LiveContainer runs apps inside one signed app, so only it counts against Apple's 3-app limit. Run as many apps as you like without using up your free slots.")
							.font(.subheadline)
							.foregroundStyle(Color(uiColor: .secondaryLabel))
							.multilineTextAlignment(.center)
					}
					.frame(maxWidth: .infinity)
					.padding(.vertical, 4)
				}
				.listRowBackground(Color.clear)

				NBSection(.localized("Before You Start")) {
					_point("signature", .localized("Needs a development certificate (a free Apple ID or the 🐞 kind). Distribution certificates can't run apps inside LiveContainer."))
					_point("bell.slash", .localized("Apps inside LiveContainer have no push notifications, iCloud or app extensions, and they share one sandbox."))
				}

				Section {
					if _isInstalled {
						Button {
							_seen = true
							LiveContainerHandoff.shared.open(app)
							dismiss()
						} label: {
							Label(.localized("Run in LiveContainer"), systemImage: "play.fill")
						}
					} else {
						Button {
							LiveContainerHandoff.getLiveContainer()
						} label: {
							Label(.localized("Get LiveContainer"), systemImage: "arrow.down.circle")
						}
					}
				} footer: {
					if !_isInstalled {
						Text("You can also add LiveContainer from Sources → Add. Come back here once it's installed.")
					}
				}
			}
			.toolbar {
				NBToolbarButton(role: .close)
			}
		}
	}

	private func _point(_ icon: String, _ text: String) -> some View {
		Label {
			Text(text)
				.font(.subheadline)
				.foregroundStyle(Color(uiColor: .secondaryLabel))
		} icon: {
			Image(systemName: icon)
				.foregroundStyle(.tint)
		}
	}
}
