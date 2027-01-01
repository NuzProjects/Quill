#if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)

import SwiftUI
import NimbleViews
import NimbleExtensions

struct LocationSimulationView: View {
	private static let _places: [(name: String, latitude: String, longitude: String)] = [
		("Cupertino", "37.3346", "-122.0090"),
		("New York", "40.7128", "-74.0060"),
		("London", "51.5072", "-0.1276"),
		("Tokyo", "35.6762", "139.6503")
	]

	@ObservedObject private var _simulator = DevSimulator.shared
	@StateObject private var _action = DevToolAction()
	@AppStorage("Quill.DevTools.lastLatitude") private var _latitude = "37.3346"
	@AppStorage("Quill.DevTools.lastLongitude") private var _longitude = "-122.0090"

	private var _isOn: Bool { _simulator.coordinate != nil }

	var body: some View {
		NBList(.localized("Location")) {
			Section {
				LabeledContent(.localized("Latitude")) { _field($_latitude) }
				LabeledContent(.localized("Longitude")) { _field($_longitude) }
				Menu {
					ForEach(Self._places, id: \.name) { place in
						Button(place.name) {
							_latitude = place.latitude
							_longitude = place.longitude
						}
					}
				} label: {
					Label(.localized("Choose a Place"), systemImage: "mappin.and.ellipse")
				}
			}

			Section {
				DevToolButton(
					_isOn ? .localized("Move Here") : .localized("Start"), systemImage: "location.fill",
					id: "start", action: _action, perform: _start
				)
				if _isOn {
					DevToolButton(.localized("Stop"), systemImage: "location.slash", role: .destructive, id: "stop", action: _action) {
						_action.run("stop") {
							await _simulator.clearLocation()
							return nil
						}
					}
				}
			} footer: {
				if let place = _simulator.coordinate {
					Text(String.localized("Every app sees %@, %@ until you stop it or close Quill.", arguments: String(place.latitude), String(place.longitude)))
				} else {
					Text(_simulator.locationNotice ?? .localized("Lasts until you stop it or close Quill. You can use other apps meanwhile."))
				}
			}
		}
		.devToolFailure(_action)
	}

	private func _field(_ text: Binding<String>) -> some View {
		TextField("0.0", text: text)
			.keyboardType(.numbersAndPunctuation)
			.multilineTextAlignment(.trailing)
			.devToolInput()
	}

	private func _start() {
		guard let coordinate = DeveloperToolsRules.coordinate(latitude: _latitude, longitude: _longitude) else {
			_action.failure = .localized("Latitude goes from -90 to 90 and longitude from -180 to 180.")
			return
		}
		_action.run("start") {
			try await _simulator.setLocation(coordinate)
			return nil
		}
	}
}

#endif
