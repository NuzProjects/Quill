import SwiftUI

struct AppearanceTintColorView: View {
	@AppStorage("Feather.userTintColor") private var _selectedColorHex: String = "#5B85F0"
	private let _tintOptions: [(name: String, hex: String)] = [
		("Default", 		"#5B85F0"),
		("Deep Blue", 		"#1D4ED8"),
		("Classic", 		"#848ef9"),
		("V2", 				"#B496DC"),
		("Berry",   		"#ff7a83"),
		("Cool Blue", 		"#4161F1"),
		("Fuchsia", 		"#FF00FF"),
		("Protokolle", 		"#4CD964"),
		("Aidoku", 			"#FF2D55"),
		("Clock", 			"#FF9500"),
		("Peculiar", 		"#4860e8"),
		("Very Peculiar", 	"#5394F7"),
		("Emily",			"#e18aab")
	]
	var body: some View {
		ScrollView(.horizontal, showsIndicators: false) {
			LazyHGrid(rows: [GridItem(.fixed(100))], spacing: 12) {
				ForEach(_tintOptions, id: \.hex) { option in
					let color = Color(hex: option.hex)
					let cornerRadius = {
						if #available(iOS 26.0, *) {
							28.0
						} else {
							10.5
						}
					}()
					VStack(spacing: 8) {
						Circle()
							.fill(color)
							.frame(width: 30, height: 30)
							.overlay(
								Circle()
									.strokeBorder(Color.black.opacity(0.3), lineWidth: 2)
							)

						Text(option.name)
							.font(.subheadline)
							.foregroundColor(Color(uiColor: .secondaryLabel))
					}
					.frame(width: 120, height: 100)
					.background(Color(uiColor: .tertiarySystemGroupedBackground))
					.clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
					.overlay(
						RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
							.strokeBorder(_selectedColorHex == option.hex ? color : .clear, lineWidth: 2)
					)
					.onTapGesture {
						_selectedColorHex = option.hex
					}
					.accessibilityElement(children: .ignore)
					.accessibilityLabel(Text(option.name))
					.accessibilityAddTraits(_selectedColorHex == option.hex ? [.isButton, .isSelected] : .isButton)
					.accessibilityAction { _selectedColorHex = option.hex }
				}
			}
			.padding(.horizontal, 16)
			.padding(.vertical, 10)
		}
		.onChange(of: _selectedColorHex) { value in
			UIApplication.topViewController()?.view.window?.tintColor = UIColor(Color(hex: value))
		}
	}
}
