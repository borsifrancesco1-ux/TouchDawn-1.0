import AppKit
import EventKit
import CoreLocation

/// Coordina gli item "vivi" (etichette che si aggiornano da sole) del profilo
/// Scrivania. Un solo timer a 1 Hz fa da battito: ogni item decide da sé, in
/// base al proprio `interval`, quando ricalcolare il contenuto. Il lavoro di
/// rete è asincrono; il tick si limita a riflettere l'ultimo valore noto.
final class LiveCoordinator {

    private var items: [String: LiveItem] = [:]
    private var timer: Timer?
    private var active = false

    /// Registra (o sostituisce) l'item per un controllo. Se il coordinator è
    /// già attivo, lo avvia subito così appare aggiornato senza attese.
    func register(_ item: LiveItem) {
        items[item.spec.id]?.stop()
        items[item.spec.id] = item
        if active {
            item.start()
            item.tick(now: Date())
        }
    }

    /// Svuota il registro (es. quando la barra viene ricostruita in config).
    func clear() {
        stopTimer()
        items.values.forEach { $0.stop() }
        items.removeAll()
        active = false
    }

    /// Avvia/ferma l'intero set in base a se il profilo Scrivania è in primo piano.
    func setActive(_ shouldRun: Bool) {
        guard shouldRun != active else { return }
        active = shouldRun
        if shouldRun {
            items.values.forEach { $0.start() }
            let now = Date()
            items.values.forEach { $0.tick(now: now) }
            startTimer()
        } else {
            stopTimer()
            items.values.forEach { $0.stop() }
        }
    }

    /// Inoltra un tap all'item corrispondente.
    func tap(id: String) { items[id]?.tap() }

    /// Inoltra un reset (es. azzera pomodoro) all'item corrispondente.
    func reset(id: String) { items[id]?.reset() }

    private func startTimer() {
        stopTimer()
        // Battito a 4 Hz: i secondi del pomodoro scalano fluidi senza saltare.
        // Gli altri item si aggiornano comunque solo al loro `interval`.
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            let now = Date()
            self?.items.values.forEach { $0.tick(now: now) }
        }
        // .common: continua a battere anche mentre la Touch Bar è in tracking.
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }
}

// MARK: - Base

/// Base di un item vivo: tiene il bottone, il proprio intervallo di refresh e lo
/// stato. Le sottoclassi implementano `refresh()` (ricalcolo) e `tap()`.
class LiveItem {

    let spec: ControlSpec
    weak var button: NSButton?

    private var lastRefresh: Date = .distantPast

    init(spec: ControlSpec) { self.spec = spec }

    /// Ogni quanti secondi ricalcolare. Le sottoclassi lo sovrascrivono.
    var interval: TimeInterval { 60 }

    /// Chiamato a ogni battito: ricalcola solo se è passato `interval`.
    func tick(now: Date) {
        if now.timeIntervalSince(lastRefresh) >= interval {
            lastRefresh = now
            refresh()
        }
    }

    /// All'avvio forziamo un refresh immediato.
    func start() { lastRefresh = .distantPast }
    func stop() {}

    /// Ricalcola il contenuto e aggiorna la UI (via `setTitle`). Da sovrascrivere.
    func refresh() {}

    /// Comportamento al tap. Default: niente.
    func tap() {}

    /// Reset (es. azzera il timer del pomodoro). Default: niente.
    func reset() {}

    // MARK: Helper

    func setTitle(_ title: String) {
        DispatchQueue.main.async { [weak self] in self?.button?.title = title }
    }

    /// Titolo con stili (usato dalle Azioni per colorare verde/rosso ogni ticker).
    func setAttributedTitle(_ title: NSAttributedString) {
        DispatchQueue.main.async { [weak self] in self?.button?.attributedTitle = title }
    }

    /// Immagine + testo (usato dal calendario: icona col giorno di oggi + evento).
    func setDisplay(image: NSImage?, title: String) {
        DispatchQueue.main.async { [weak self] in
            guard let button = self?.button else { return }
            button.image = image
            button.imagePosition = (image == nil) ? .noImage : .imageLeading
            button.title = title
        }
    }

    func openApp(bundleID: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    func param(_ key: String, default defaultValue: String) -> String {
        let value = spec.params[key]?.trimmingCharacters(in: .whitespaces)
        return (value?.isEmpty == false) ? value! : defaultValue
    }

    /// Factory: dall'id del controllo crea il provider giusto.
    static func make(for spec: ControlSpec) -> LiveItem? {
        switch spec.id {
        case "desktop.clock":    return ClockItem(spec: spec)
        case "desktop.event":    return EventItem(spec: spec)
        case "desktop.weather":  return WeatherItem(spec: spec)
        case "desktop.crypto":   return CryptoItem(spec: spec)
        case "desktop.stocks":   return StocksItem(spec: spec)
        case "desktop.stats":    return SystemStatsItem(spec: spec)
        case "desktop.pomodoro": return PomodoroItem(spec: spec)
        default:                 return nil
        }
    }
}

// MARK: - Orologio

final class ClockItem: LiveItem {
    override var interval: TimeInterval { 5 }

    private lazy var formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale.current
        return f
    }()

    override func refresh() {
        formatter.dateFormat = param("format", default: "EEE d  HH:mm")
        setTitle(formatter.string(from: Date()))
    }

    override func tap() { openApp(bundleID: "com.apple.iCal") }
}

// MARK: - Prossimo evento (EventKit)

final class EventItem: LiveItem {
    override var interval: TimeInterval { 300 }

    private let store = EKEventStore()
    private var authorized = false
    private let timeFormatter: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale.current; f.dateFormat = "HH:mm"; return f
    }()

    override func start() {
        super.start()
        requestAccessIfPossible()
    }

    /// Richiede l'accesso al Calendario SOLO se nel bundle è presente la stringa
    /// d'uso: senza Info.plist (es. `swift run`) la richiesta farebbe crashare il
    /// processo, quindi degradiamo con un messaggio.
    private func requestAccessIfPossible() {
        let hasUsage = Bundle.main.object(forInfoDictionaryKey: "NSCalendarsFullAccessUsageDescription") != nil
            || Bundle.main.object(forInfoDictionaryKey: "NSCalendarsUsageDescription") != nil
        guard hasUsage else {
            setTitle("📅 calendario n/d")
            return
        }
        let handler: (Bool, Error?) -> Void = { [weak self] granted, _ in
            self?.authorized = granted
            if granted { self?.refresh() } else { self?.setTitle("📅 accesso negato") }
        }
        if #available(macOS 14.0, *) {
            store.requestFullAccessToEvents(completion: handler)
        } else {
            store.requestAccess(to: .event, completion: handler)
        }
    }

    override func refresh() {
        guard authorized else { return }
        // Icona calendario col GIORNO DI OGGI dentro (non l'emoji col 17 fisso).
        let today = Calendar.current.component(.day, from: Date())
        let icon = CalendarIcon.image(day: today)

        let now = Date()
        guard let end = Calendar.current.date(byAdding: .hour, value: 24, to: now) else { return }
        let predicate = store.predicateForEvents(withStart: now, end: end, calendars: nil)
        let next = store.events(matching: predicate)
            .filter { !$0.isAllDay && $0.endDate > now }
            .sorted { $0.startDate < $1.startDate }
            .first
        if let event = next {
            let title = (event.title ?? "Evento")
            let trimmed = title.count > 22 ? String(title.prefix(21)) + "…" : title
            setDisplay(image: icon, title: " \(timeFormatter.string(from: event.startDate)) \(trimmed)")
        } else {
            setDisplay(image: icon, title: " niente in agenda")
        }
    }

    override func tap() { openApp(bundleID: "com.apple.iCal") }
}

// MARK: - Meteo (Open-Meteo, senza chiave)

final class WeatherItem: LiveItem {
    override var interval: TimeInterval { 1800 }

    private var task: URLSessionTask?
    private var cachedCoords: (city: String, lat: Double, lon: Double)?

    // Ultimo dato meteo, per ridisegnare il titolo (es. quando arriva la città)
    // senza rifare la richiesta di rete.
    private var lastTemp: Int?
    private var lastCode: Int?

    // Reverse-geocoding della posizione → nome città mostrato accanto al meteo.
    private let geocoder = CLGeocoder()
    private var locationCity: String?
    private var geocodedFor: CLLocationCoordinate2D?

    override func start() {
        super.start()
        if usesLocation { LocationService.shared.start() }
    }

    override func stop() { task?.cancel(); task = nil }

    /// True se deve usare la posizione attuale invece della città fissa.
    private var usesLocation: Bool {
        param("source", default: "auto") == "auto" && LocationService.shared.isAvailable
    }

    /// Nome città da mostrare: dalla posizione (geocodata) o dal parametro fisso.
    private var cityLabel: String {
        usesLocation ? (locationCity ?? "") : param("city", default: "Roma")
    }

    override func refresh() {
        if usesLocation {
            if let c = LocationService.shared.coordinate {
                reverseGeocodeIfNeeded(c)
                fetchWeather(lat: c.latitude, lon: c.longitude)
            } else {
                LocationService.shared.start()
                setTitle("📍 …")   // in attesa della prima posizione
            }
            return
        }
        let city = param("city", default: "Roma")
        if let c = cachedCoords, c.city == city {
            fetchWeather(lat: c.lat, lon: c.lon)
        } else {
            geocode(city: city)
        }
    }

    /// Risale al nome della città dalla posizione (solo se è cambiata di molto).
    private func reverseGeocodeIfNeeded(_ coord: CLLocationCoordinate2D) {
        if let done = geocodedFor,
           abs(done.latitude - coord.latitude) < 0.05,
           abs(done.longitude - coord.longitude) < 0.05 { return }
        geocodedFor = coord
        geocoder.reverseGeocodeLocation(CLLocation(latitude: coord.latitude, longitude: coord.longitude)) { [weak self] placemarks, _ in
            let place = placemarks?.first
            let name = place?.locality ?? place?.subAdministrativeArea ?? place?.administrativeArea ?? place?.name
            DispatchQueue.main.async {
                self?.locationCity = name
                self?.renderTitle()
            }
        }
    }

    private func geocode(city: String) {
        var comps = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        comps.queryItems = [
            .init(name: "name", value: city),
            .init(name: "count", value: "1"),
            .init(name: "language", value: "it")
        ]
        guard let url = comps.url else { return }
        task?.cancel()
        task = URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let self = self, let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let results = json["results"] as? [[String: Any]], let first = results.first,
                  let lat = first["latitude"] as? Double, let lon = first["longitude"] as? Double else {
                self?.setTitle("🌍 città n/d")
                return
            }
            self.cachedCoords = (city, lat, lon)
            self.fetchWeather(lat: lat, lon: lon)
        }
        task?.resume()
    }

    private func fetchWeather(lat: Double, lon: Double) {
        var comps = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        comps.queryItems = [
            .init(name: "latitude", value: String(lat)),
            .init(name: "longitude", value: String(lon)),
            .init(name: "current", value: "temperature_2m,weather_code")
        ]
        guard let url = comps.url else { return }
        task?.cancel()
        task = URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let self = self, let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let current = json["current"] as? [String: Any],
                  let temp = current["temperature_2m"] as? Double else {
                self?.setTitle("🌡️ —")
                return
            }
            self.lastTemp = Int(temp.rounded())
            self.lastCode = (current["weather_code"] as? Int) ?? 0
            self.renderTitle()
        }
        task?.resume()
    }

    /// Compone "emoji temp° Città" dall'ultimo dato noto.
    private func renderTitle() {
        guard let temp = lastTemp, let code = lastCode else { return }
        let city = cityLabel
        let suffix = city.isEmpty ? "" : "  \(city)"
        setTitle("\(Self.emoji(forCode: code)) \(temp)°\(suffix)")
    }

    /// Mappa i codici meteo WMO a una emoji indicativa.
    static func emoji(forCode code: Int) -> String {
        switch code {
        case 0:        return "☀️"
        case 1, 2, 3:  return "⛅️"
        case 45, 48:   return "🌫️"
        case 51...67:  return "🌧️"
        case 71...77:  return "❄️"
        case 80...82:  return "🌦️"
        case 85, 86:   return "🌨️"
        case 95...99:  return "⛈️"
        default:       return "🌡️"
        }
    }

    override func tap() { refresh() }
}

// MARK: - Icona calendario col giorno corrente

enum CalendarIcon {
    /// Mini-icona di calendario (testata rossa, corpo bianco) col NUMERO del
    /// giorno indicato dentro: così mostra sempre la data giusta, al contrario
    /// dell'emoji 📅 che ha il "17" fisso.
    static func image(day: Int) -> NSImage {
        let size = NSSize(width: 22, height: 20)
        let image = NSImage(size: size)
        image.lockFocus()

        let body = NSRect(x: 1, y: 1, width: 20, height: 18)
        NSColor.white.setFill()
        NSBezierPath(roundedRect: body, xRadius: 3.5, yRadius: 3.5).fill()

        // Testata rossa in cima.
        let headerHeight: CGFloat = 5.5
        let headerRect = NSRect(x: body.minX, y: body.maxY - headerHeight,
                                width: body.width, height: headerHeight)
        NSColor.systemRed.setFill()
        NSBezierPath(roundedRect: headerRect, xRadius: 3.5, yRadius: 3.5).fill()
        // Raddrizza il bordo inferiore della testata.
        NSRect(x: headerRect.minX, y: headerRect.minY, width: headerRect.width, height: 2).fill()

        // Numero del giorno, centrato nel corpo bianco.
        let dayString = "\(day)" as NSString
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10, weight: .bold),
            .foregroundColor: NSColor.black
        ]
        let textSize = dayString.size(withAttributes: attrs)
        let bodyBelowHeader = headerRect.minY - body.minY
        let point = NSPoint(x: body.midX - textSize.width / 2,
                            y: body.minY + (bodyBelowHeader - textSize.height) / 2)
        dayString.draw(at: point, withAttributes: attrs)

        image.unlockFocus()
        image.isTemplate = false   // mantiene i colori (rosso/bianco)
        return image
    }
}

// MARK: - Crypto (CoinGecko, senza chiave)

final class CryptoItem: LiveItem {
    override var interval: TimeInterval { 120 }

    private var task: URLSessionTask?
    private var hasValue = false   // abbiamo già mostrato un valore buono?
    private static let symbols = ["bitcoin": "₿", "ethereum": "Ξ", "solana": "◎", "cardano": "₳"]

    override func stop() { task?.cancel(); task = nil }

    override func refresh() {
        let coins = param("coins", default: "bitcoin,ethereum")
        let currency = param("currency", default: "eur").lowercased()
        var comps = URLComponents(string: "https://api.coingecko.com/api/v3/simple/price")!
        comps.queryItems = [
            .init(name: "ids", value: coins),
            .init(name: "vs_currencies", value: currency),
            .init(name: "include_24hr_change", value: "true")   // per colore verde/rosso
        ]
        guard let url = comps.url else { return }
        task?.cancel()
        task = URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let self = self else { return }
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: [String: Double]] else {
                // Errore/cancellazione: NON cancellare l'ultimo valore mostrato.
                if !self.hasValue { self.setAttributedTitle(NSAttributedString(string: "🪙 …")) }
                return
            }
            let sign = Self.currencySymbol(currency)
            let changeKey = "\(currency)_24h_change"
            let line = NSMutableAttributedString()
            for raw in coins.split(separator: ",") {
                let id = raw.trimmingCharacters(in: .whitespaces)
                guard let entry = json[id], let price = entry[currency] else { continue }
                if line.length > 0 { line.append(NSAttributedString(string: "   ")) }
                let up = (entry[changeKey] ?? 0) >= 0          // variazione 24h
                let arrow = up ? "▲" : "▼"
                let color: NSColor = up ? .systemGreen : .systemRed
                let symbol = Self.symbols[id] ?? id.prefix(3).uppercased()
                let text = "\(symbol) \(Self.format(price))\(sign) \(arrow)"
                line.append(NSAttributedString(string: text, attributes: [.foregroundColor: color]))
            }
            if line.length > 0 {
                self.hasValue = true
                self.setAttributedTitle(line)
            } else if !self.hasValue {
                self.setAttributedTitle(NSAttributedString(string: "🪙 …"))
            }
        }
        task?.resume()
    }

    private static func format(_ price: Double) -> String {
        if price >= 1000 { return String(format: "%.1fk", price / 1000) }
        if price >= 1    { return String(format: "%.0f", price) }
        return String(format: "%.3f", price)
    }

    private static func currencySymbol(_ code: String) -> String {
        switch code { case "eur": return "€"; case "usd": return "$"; case "gbp": return "£"; default: return " \(code.uppercased())" }
    }

    override func tap() { refresh() }
}

// MARK: - Azioni / borsa (Yahoo Finance)

final class StocksItem: LiveItem {
    override var interval: TimeInterval { 60 }   // aggiornamento ogni minuto

    private var tasks: [URLSessionTask] = []
    private var hasValue = false   // abbiamo già mostrato un valore buono?
    private struct Quote { let price: Double; let currency: String; let up: Bool }

    override func stop() { tasks.forEach { $0.cancel() }; tasks.removeAll() }

    override func refresh() {
        let symbols = param("symbols", default: "AAPL")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard !symbols.isEmpty else { setAttributedTitle(NSAttributedString(string: "📈 —")); return }

        stop()
        let group = DispatchGroup()
        let lock = NSLock()
        var quotes: [String: Quote] = [:]

        for symbol in symbols {
            guard var comps = URLComponents(string: "https://query1.finance.yahoo.com/v8/finance/chart/\(symbol)") else { continue }
            comps.queryItems = [.init(name: "range", value: "1d"), .init(name: "interval", value: "1d")]
            guard let url = comps.url else { continue }
            // Yahoo blocca le richieste senza User-Agent "da browser".
            var request = URLRequest(url: url)
            request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")

            group.enter()
            let task = URLSession.shared.dataTask(with: request) { data, _, _ in
                defer { group.leave() }
                guard let data = data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let chart = json["chart"] as? [String: Any],
                      let result = (chart["result"] as? [[String: Any]])?.first,
                      let meta = result["meta"] as? [String: Any],
                      let price = meta["regularMarketPrice"] as? Double else { return }
                // Chiusura precedente come riferimento per rialzo/ribasso.
                let previous = (meta["previousClose"] as? Double)
                    ?? (meta["chartPreviousClose"] as? Double) ?? price
                let currency = (meta["currency"] as? String) ?? ""
                lock.lock()
                quotes[symbol] = Quote(price: price, currency: currency, up: price >= previous)
                lock.unlock()
            }
            tasks.append(task)
            task.resume()
        }

        group.notify(queue: .main) { [weak self] in
            guard let self = self else { return }
            // Tutte fallite (es. tap durante un errore di rete)? Tieni l'ultimo valore.
            if quotes.isEmpty {
                if !self.hasValue { self.setAttributedTitle(NSAttributedString(string: "📈 …")) }
                return
            }
            let line = NSMutableAttributedString()
            for (index, symbol) in symbols.enumerated() {
                if index > 0 { line.append(NSAttributedString(string: "   ")) }
                if let quote = quotes[symbol] {
                    let arrow = quote.up ? "▲" : "▼"
                    let color: NSColor = quote.up ? .systemGreen : .systemRed
                    let text = "\(symbol) \(Self.format(quote.price))\(Self.sign(quote.currency)) \(arrow)"
                    line.append(NSAttributedString(string: text, attributes: [.foregroundColor: color]))
                } else {
                    line.append(NSAttributedString(string: "\(symbol) n/d",
                                                   attributes: [.foregroundColor: NSColor.secondaryLabelColor]))
                }
            }
            self.hasValue = true
            self.setAttributedTitle(line)
        }
    }

    private static func format(_ price: Double) -> String {
        price >= 1000 ? String(format: "%.0f", price) : String(format: "%.2f", price)
    }

    private static func sign(_ currency: String) -> String {
        switch currency.uppercased() {
        case "USD": return "$"
        case "EUR": return "€"
        case "GBP": return "£"
        case "":    return ""
        default:    return " \(currency.uppercased())"
        }
    }

    override func tap() { refresh() }
}

// MARK: - System stats

final class SystemStatsItem: LiveItem {
    override var interval: TimeInterval { 3 }

    override func start() {
        super.start()
        _ = SystemMetrics.cpuUsage()  // prima lettura: stabilisce il riferimento per il delta
    }

    override func refresh() {
        let cpu = Int(SystemMetrics.cpuUsage().rounded())
        let ram = Int(SystemMetrics.ramUsage().rounded())
        var parts = ["CPU \(Self.pad(cpu))%", "RAM \(Self.pad(ram))%"]
        if let battery = SystemMetrics.batteryPercent() { parts.append("🔋\(Self.pad(battery))%") }
        if param("ip", default: "0") == "1", let ip = SystemMetrics.localIP() { parts.append(ip) }
        // Font a cifre monospaziate: i numeri NON cambiano la larghezza del riquadro.
        let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        setAttributedTitle(NSAttributedString(string: parts.joined(separator: " · "),
                                              attributes: [.font: font]))
    }

    /// Numero a 3 caratteri con "spazio-cifra" (U+2007): larghezza costante
    /// che passi da "5" a "100", così il riquadro resta della stessa dimensione.
    private static func pad(_ n: Int) -> String {
        let s = String(n)
        return String(repeating: "\u{2007}", count: max(0, 3 - s.count)) + s
    }

    override func tap() { openApp(bundleID: "com.apple.ActivityMonitor") }
}

// MARK: - Pomodoro

final class PomodoroItem: LiveItem {
    override var interval: TimeInterval { 0.2 }   // refresh fluido (no scatti)

    private enum Phase { case idle, work, rest }
    // Stato STATICO: il timer sopravvive alla ricostruzione della barra (cambio
    // app, apertura di un gruppo), così non si azzera quando torni sulla scrivania.
    private static var phase: Phase = .idle
    private static var endDate: Date?            // non-nil ⇒ in marcia
    private static var pausedRemaining: TimeInterval = 0

    /// Tasto quadrato "stop/azzera", mostrato solo quando il timer è attivo.
    weak var resetButton: NSButton?

    private var workSeconds: TimeInterval { (Double(param("work", default: "25")) ?? 25) * 60 }
    private var restSeconds: TimeInterval { (Double(param("break", default: "5")) ?? 5) * 60 }

    override func refresh() {
        if let end = PomodoroItem.endDate, end.timeIntervalSinceNow <= 0 {
            // Fase completata → passa alla successiva e riparte.
            switch PomodoroItem.phase {
            case .work: PomodoroItem.phase = .rest; PomodoroItem.endDate = Date().addingTimeInterval(restSeconds)
            case .rest: PomodoroItem.phase = .work; PomodoroItem.endDate = Date().addingTimeInterval(workSeconds)
            case .idle: break
            }
        }
        render()
    }

    private func render() {
        let active = PomodoroItem.phase != .idle
        DispatchQueue.main.async { [weak self] in self?.resetButton?.isHidden = !active }

        let remaining = PomodoroItem.endDate?.timeIntervalSinceNow ?? PomodoroItem.pausedRemaining
        let icon: String
        switch PomodoroItem.phase {
        case .idle: setTitle("🍅 avvia"); return
        case .work: icon = "🍅"
        case .rest: icon = "☕️"
        }
        let paused = PomodoroItem.endDate == nil ? " ⏸" : ""
        setTitle("\(icon) \(Self.mmss(max(0, remaining)))\(paused)")
    }

    override func tap() {
        switch PomodoroItem.phase {
        case .idle:
            PomodoroItem.phase = .work
            PomodoroItem.endDate = Date().addingTimeInterval(workSeconds)
        default:
            if PomodoroItem.endDate == nil {
                PomodoroItem.endDate = Date().addingTimeInterval(PomodoroItem.pausedRemaining)   // riprendi
            } else {
                PomodoroItem.pausedRemaining = max(0, PomodoroItem.endDate!.timeIntervalSinceNow) // pausa
                PomodoroItem.endDate = nil
            }
        }
        render()
    }

    /// Ferma e azzera il timer: torna a "avvia" (tasto quadrato).
    override func reset() {
        PomodoroItem.phase = .idle
        PomodoroItem.endDate = nil
        PomodoroItem.pausedRemaining = 0
        render()
    }

    private static func mmss(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded())
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
