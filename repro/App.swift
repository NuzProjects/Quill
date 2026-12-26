import SwiftUI

let variant = ProcessInfo.processInfo.environment["VARIANT"] ?? "current"

struct CurrentStyle: DisclosureGroupStyle {
	func makeBody(configuration: Configuration) -> some View {
		VStack(spacing: 0) {
			Header(configuration: configuration)
			if configuration.isExpanded {
				VStack(alignment: .leading, spacing: 0) {
					configuration.content.padding(.top, 10).padding(.leading, 12)
				}
				.frame(maxWidth: .infinity, alignment: .leading)
				.transition(.opacity)
			}
		}
		.background(Color(uiColor: .secondarySystemGroupedBackground))
	}
}
struct Header: View {
	let configuration: DisclosureGroupStyleConfiguration
	var body: some View {
		Button { withAnimation(.snappy) { configuration.isExpanded.toggle() } } label: {
			HStack {
				configuration.label.foregroundStyle(.primary)
				Spacer(minLength: 8)
				Image(systemName: "chevron.right").rotationEffect(.degrees(configuration.isExpanded ? 90 : 0))
			}.contentShape(Rectangle())
		}.buttonStyle(.plain)
	}
}
struct Root: View {
	@State private var open = false
	var rows: some View { ForEach(1..<4, id: \.self) { Text("00008101-00AB\($0)C0D1E2F").font(.system(.footnote, design: .monospaced)) } }
	@State private var inner = false
	@ViewBuilder var nested: some View {
		rows
		DisclosureGroup("Nested group", isExpanded: $inner) { Text("nested child one"); Text("nested child two") }
	}
	@ViewBuilder var group: some View {
		let label = Label("3 devices", systemImage: "iphone")
		switch variant {
		case "current": DisclosureGroup(isExpanded: $open) { rows } label: { label }.disclosureGroupStyle(CurrentStyle())
		case "fixed": DisclosureGroup(isExpanded: $open) { nested } label: { label }.disclosureGroupStyle(QuillDisclosureStyle())
		default: DisclosureGroup(isExpanded: $open) { rows } label: { label }
		}
	}
	var body: some View {
		Form {
			Section("Capabilities") { Text("Push Notifications"); Text(variant) }
			Section { group; Label("This device is listed", systemImage: "checkmark.circle.fill") } header: { Text("Devices") } footer: { Text("Apps only open on devices listed.") }
			Section("Signed Apps") { Text("Example App") }
		}
		.task {
			try? await Task.sleep(for: .seconds(6))
			withAnimation(.snappy) { open = true }
			try? await Task.sleep(for: .seconds(3))
			withAnimation(.snappy) { inner = true }
			try? await Task.sleep(for: .seconds(3))
			if ProcessInfo.processInfo.environment["HOLD"] != nil { return }
			withAnimation(.snappy) { open = false }
		}
	}
}
@main struct ReproApp: App { var body: some Scene { WindowGroup { Root() } } }
