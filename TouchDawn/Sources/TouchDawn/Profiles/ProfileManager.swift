import AppKit

/// Osserva l'app in primo piano e seleziona il profilo da mostrare.
/// Notifica il delegate ad ogni cambio.
final class ProfileManager {

    weak var delegate: ProfileManagerDelegate?

    private(set) var profiles: [Profile]
    private(set) var activeProfile: Profile?

    init(profiles: [Profile]) {
        self.profiles = profiles
    }

    /// Avvia l'osservazione dei cambi di app in foreground.
    func start() {
        let nc = NSWorkspace.shared.notificationCenter
        nc.addObserver(
            self,
            selector: #selector(appActivated(_:)),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )
        evaluateFrontmost()  // valuta subito lo stato corrente
    }

    @objc private func appActivated(_ note: Notification) {
        evaluateFrontmost()
    }

    private func evaluateFrontmost() {
        let front = NSWorkspace.shared.frontmostApplication
        let frontBundleID = front?.bundleIdentifier
        // Trova un profilo auto-attivante il cui target è in primo piano.
        var match = profiles.first {
            $0.autoActivate && $0.targetBundleID == frontBundleID
        }
        // RIMPIAZZO: nessun profilo specifico + app priva di Touch Bar propria →
        // mostra la barra Scrivania al posto di una barra vuota.
        if match == nil,
           let desktop = profiles.first(where: { $0.id == "desktop" }), desktop.autoActivate,
           !AppTouchBarDetector.hasOwnTouchBar(bundleID: frontBundleID, url: front?.bundleURL) {
            match = desktop
        }
        if match?.id != activeProfile?.id {
            activeProfile = match
            delegate?.profileManager(self, didActivate: match)
        }
    }

    /// Aggiorna i profili (es. dopo riordino in configurazione).
    func update(profiles: [Profile]) {
        self.profiles = profiles
        evaluateFrontmost()
    }
}

protocol ProfileManagerDelegate: AnyObject {
    /// `profile` nil = nessun profilo attivo (mostrare solo gli alwaysVisible).
    func profileManager(_ manager: ProfileManager, didActivate profile: Profile?)
}
