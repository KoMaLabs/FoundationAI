import CoreLocation
import Foundation
import MapKit

struct ResolvedUserLocation: Sendable {
    let latitude: Double
    let longitude: Double
    let cityName: String?
}

enum LocationLookupResult: Sendable {
    case resolved(ResolvedUserLocation)
    case denied
    case unavailable
}

/// Holt bei Bedarf einmalig den aktuellen GPS-Standort („Beim Verwenden der App“)
/// und ermittelt den Ortsnamen lokal/per Apple MapKit – ohne dauerhaftes Tracking.
@MainActor
final class LocationService: NSObject {
    static let shared = LocationService()

    private let manager = CLLocationManager()
    private var authContinuation: CheckedContinuation<CLAuthorizationStatus, Never>?
    private var locationContinuation: CheckedContinuation<CLLocation?, Never>?

    private override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func fetchCurrentLocation() async -> LocationLookupResult {
        var status = manager.authorizationStatus
        if status == .notDetermined {
            status = await requestWhenInUseAuthorization()
        }

        switch status {
        case .authorizedWhenInUse, .authorizedAlways:
            break
        case .denied, .restricted:
            return .denied
        default:
            return .unavailable
        }

        // Falls schon ein frischer Standort (< 5 Minuten) im Cache liegt, sofort nutzen!
        if let cached = manager.location,
           abs(cached.timestamp.timeIntervalSinceNow) < 300 {
            let city = await reverseGeocodeCity(for: cached)
            return .resolved(
                ResolvedUserLocation(
                    latitude: cached.coordinate.latitude,
                    longitude: cached.coordinate.longitude,
                    cityName: city
                )
            )
        }

        guard let freshLocation = await requestSingleLocationWithTimeout(seconds: 6) else {
            return .unavailable
        }

        let city = await reverseGeocodeCity(for: freshLocation)
        return .resolved(
            ResolvedUserLocation(
                latitude: freshLocation.coordinate.latitude,
                longitude: freshLocation.coordinate.longitude,
                cityName: city
            )
        )
    }

    private func requestWhenInUseAuthorization() async -> CLAuthorizationStatus {
        await withCheckedContinuation { continuation in
            authContinuation = continuation
            manager.requestWhenInUseAuthorization()
        }
    }

    private func requestSingleLocationWithTimeout(seconds: Double) async -> CLLocation? {
        await withCheckedContinuation { continuation in
            locationContinuation = continuation
            manager.requestLocation()

            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(seconds))
                if let pending = self?.locationContinuation {
                    self?.locationContinuation = nil
                    pending.resume(returning: nil)
                }
            }
        }
    }

    private func reverseGeocodeCity(for location: CLLocation) async -> String? {
        guard let request = MKReverseGeocodingRequest(location: location) else { return nil }
        request.preferredLocale = Locale(identifier: "de_DE")
        do {
            let items = try await request.mapItems
            guard let item = items.first else { return nil }
            if let city = item.addressRepresentations?.cityName, !city.isEmpty {
                return city
            }
            if let name = item.name, !name.isEmpty {
                return name
            }
            return nil
        } catch {
            return nil
        }
    }
}

extension LocationService: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor [weak self] in
            guard let self, status != .notDetermined, let pending = self.authContinuation else { return }
            self.authContinuation = nil
            pending.resume(returning: status)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let latest = locations.last
        Task { @MainActor [weak self] in
            guard let self, let pending = self.locationContinuation else { return }
            self.locationContinuation = nil
            pending.resume(returning: latest)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor [weak self] in
            guard let self, let pending = self.locationContinuation else { return }
            self.locationContinuation = nil
            pending.resume(returning: nil)
        }
    }
}
