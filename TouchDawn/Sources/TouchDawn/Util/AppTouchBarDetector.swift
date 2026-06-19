import AppKit

/// Decide se un'app (dal suo bundle) ha una propria Touch Bar. Serve a TouchDawn
/// per fare da "rimpiazzo": se l'app davanti NON ha comandi propri sulla Touch
/// Bar, mostriamo la barra Scrivania; se invece ce li ha, ci togliamo di mezzo e
/// lasciamo comparire i suoi.
///
/// Non possiamo ispezionare la Touch Bar di un'altra app a runtime (macOS non lo
/// permette), quindi deduciamo dal bundle. Regola PRUDENTE: mostriamo la nostra
/// barra solo quando siamo sicuri che l'app non ne abbia una (app Electron/
/// Chromium). Nel dubbio assumiamo che ce l'abbia e non gliela rubiamo.
enum AppTouchBarDetector {

    /// Cache per bundle id: l'analisi del bundle si fa una sola volta per app.
    private static var cache: [String: Bool] = [:]

    /// Bundle id per cui forzare il rimpiazzo (app native/Catalyst che sappiamo
    /// prive di Touch Bar e per cui vogliamo comunque la barra Scrivania).
    private static let forceReplace: Set<String> = [
        "net.whatsapp.WhatsApp",   // WhatsApp (Catalyst, nessuna Touch Bar)
    ]

    /// True se l'app ha (verosimilmente) una propria Touch Bar.
    static func hasOwnTouchBar(bundleID: String?, url: URL?) -> Bool {
        guard let bundleID = bundleID else { return true }   // nel dubbio, non rubare la barra
        if let cached = cache[bundleID] { return cached }
        let result = compute(bundleID: bundleID, url: url)
        cache[bundleID] = result
        return result
    }

    private static func compute(bundleID: String, url: URL?) -> Bool {
        if forceReplace.contains(bundleID) { return false }
        guard let url = url else { return true }

        // Electron / Chromium → niente Touch Bar nativa (segnale affidabile).
        let frameworks = url.appendingPathComponent("Contents/Frameworks")
        let fm = FileManager.default
        let electron = frameworks.appendingPathComponent("Electron Framework.framework")
        let cef = frameworks.appendingPathComponent("Chromium Embedded Framework.framework")
        if fm.fileExists(atPath: electron.path) || fm.fileExists(atPath: cef.path) {
            return false
        }

        // Tutto il resto: prudenti, assumiamo che la Touch Bar ce l'abbia.
        return true
    }
}
