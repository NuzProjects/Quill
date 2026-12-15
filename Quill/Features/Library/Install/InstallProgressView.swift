import SwiftUI
import IDeviceSwift

/// The icon the install popup shows: a large icon dimmed behind a ring that fills in as a pie, with a slow pulse.
/// Signing, importing and downloading use this same view, so every popup draws the icon identically.
struct InstallStyleIcon<Icon: View>: View {
	@State private var _isPulsing = false
	var progress: Double
	var isCompleted: Bool
	@ViewBuilder var icon: () -> Icon

	var body: some View {
		VStack(spacing: 12) {
			ZStack {
				icon()
					.opacity(0.2)
					.frame(width: 54, height: 54)
					.foregroundStyle(Color.black)

				icon()
					.frame(width: 54, height: 54)
					.mask(
						ZStack {
							Circle().strokeBorder(Color.white, lineWidth: 4.5)
							InstallProgressView.PieShape(progress: progress)
								.scaleEffect(isCompleted ? 2.2 : 1)
								.animation(.smooth, value: isCompleted)
						}
					)
					.animation(.smooth, value: progress)
			}
			.scaleEffect(_isPulsing ? 0.85 : 0.81)
			.animation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true), value: _isPulsing)
			.onAppear {
				_isPulsing = true
			}
		}
	}
}

/// The rounded card the install popup sits in. Shared with the signing, importing and downloading popup.
struct InstallStyleCard<Content: View>: View {
	@ViewBuilder var content: () -> Content

	var body: some View {
		ZStack { content() }
			.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
			.background(Color(UIColor.secondarySystemBackground))
			.clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
			.padding()
	}
}

struct InstallProgressView: View {
	var app: AppInfoPresentable
	@ObservedObject var viewModel: InstallerStatusViewModel

	var body: some View {
		InstallStyleIcon(progress: viewModel.overallProgress, isCompleted: viewModel.isCompleted) {
			FRAppIconView(app: app)
		}
	}

	struct PieShape: Shape {
		var progress: Double

		func path(in rect: CGRect) -> Path {
			var path = Path()
			let center = CGPoint(x: rect.midX, y: rect.midY)
			let radius = min(rect.width, rect.height) / 2
			let startAngle = Angle(degrees: -90)
			let endAngle = Angle(degrees: -90 + progress * 360)

			path.move(to: center)
			path.addArc(center: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: false)
			path.closeSubpath()

			return path
		}

		var animatableData: Double {
			get { progress }
			set { progress = newValue }
		}
	}
}
