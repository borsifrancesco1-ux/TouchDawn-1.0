import CoreLocation

/// Fornisce la posizione corrente per il meteo. Singleton: una sola istanza del
/// CLLocationManager per tutta l'app. Richiede il permesso "Posizione" SOLO se
/// nel bundle è presente la stringa d'uso (senza Info.plist, es. `swift run`, non
/// chiediamo nulla e il meteo ripiega sulla città fissa).
final class LocationService: NSObject, CLLocationManagerDelegate {

    static let shared = LocationService()

    private let manager = CLLocationManager()
    private(set) var coordinate: CLLocationCoordinate2D?
    private var started = false

    private override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    /// True se l'app può chiedere la posizione (stringa d'uso presente).
    var isAvailable: Bool {
        Bundle.main.object(forInfoDictionaryKey: "NSLocationWhenInUseUsageDescription") != nil
            || Bundle.main.object(forInfoDictionaryKey: "NSLocationUsageDescription") != nil
    }

    /// Avvia la richiesta del permesso e l'aggiornamento posizione (una volta).
    func start() {
        guard isAvailable, !started else { return }
        started = true
        manager.requestWhenInUseAuthorization()
        startIfAuthorized(manager)
    }

    private func startIfAuthorized(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedAlways:
            manager.startUpdatingLocation()
        case .denied, .restricted, .notDetermined:
            break
        default:
            // Copre .authorized / .authorizedWhenInUse a seconda della versione.
            manager.startUpdatingLocation()
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        startIfAuthorized(manager)
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        if let last = locations.last { coordinate = last.coordinate }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        NSLog("[TouchDawn] Posizione non disponibile: \(error.localizedDescription)")
    }
}
