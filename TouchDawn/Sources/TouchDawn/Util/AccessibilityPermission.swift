import AppKit
import ApplicationServices

/// Gestisce il permesso di Accessibilità, indispensabile perché i CGEvent
/// inviati alle app target abbiano effetto.
enum AccessibilityPermission {

    /// Vero se il permesso è già concesso.
    static var isGranted: Bool {
        AXIsProcessTrusted()
    }

    /// Chiede il permesso mostrando il prompt di sistema (se non concesso).
    @discardableResult
    static func request() -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    /// Apre direttamente il pannello Accessibilità nelle Impostazioni di Sistema.
    static func openSettings() {
        guard let url = URL(string:
            "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
        else { return }
        NSWorkspace.shared.open(url)
    }
}
