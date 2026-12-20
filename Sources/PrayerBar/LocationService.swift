import Foundation
import CoreLocation

/// Keeps `settings.autoPlace` up to date from macOS Location Services,
/// and looks up cities typed in by hand.
final class LocationService: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private let settings: AppSettings

    @Published var denied = false
    /// Called with the new city name when automatic location moves to a different city.
    var onCityChange: ((String) -> Void)?

    init(settings: AppSettings) {
        self.settings = settings
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    /// Ask for (or refresh) the current location. Safe to call repeatedly.
    func refresh() {
        guard settings.useAutoLocation else { return }
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            denied = true
        default:
            denied = false
            manager.requestLocation()
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        refresh()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        let lat = loc.coordinate.latitude, lon = loc.coordinate.longitude

        // Ignore jitter: only react to moves of roughly 5 km or more.
        if let old = settings.autoPlace,
           CLLocation(latitude: old.latitude, longitude: old.longitude).distance(from: loc) < 5000 {
            return
        }

        let oldName = settings.autoPlace?.name
        settings.autoPlace = Place(name: oldName ?? "Current location",
                                   latitude: lat, longitude: lon, timeZoneID: nil)
        geocoder.reverseGeocodeLocation(loc) { [weak self] marks, _ in
            guard let self, let name = marks?.first?.locality ?? marks?.first?.name else { return }
            DispatchQueue.main.async {
                self.settings.autoPlace = Place(name: name, latitude: lat, longitude: lon, timeZoneID: nil)
                if let oldName, oldName != "Current location", oldName != name { self.onCityChange?(name) }
            }
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if (error as? CLError)?.code == .denied { denied = true }
    }

    /// Resolve a typed city name. Needs a network connection.
    func lookup(city: String, completion: @escaping (Place?) -> Void) {
        CLGeocoder().geocodeAddressString(city) { marks, _ in
            var place: Place?
            if let mark = marks?.first, let loc = mark.location {
                let parts = [mark.locality ?? mark.name, mark.country].compactMap { $0 }
                place = Place(name: parts.isEmpty ? city : parts.joined(separator: ", "),
                              latitude: loc.coordinate.latitude,
                              longitude: loc.coordinate.longitude,
                              timeZoneID: mark.timeZone?.identifier)
            }
            DispatchQueue.main.async { completion(place) }
        }
    }
}
