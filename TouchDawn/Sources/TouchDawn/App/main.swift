import AppKit

/// Punto di avvio. Collega tutti i componenti:
/// permessi → store → profili → manager (foreground) → touch bar.
final class AppDelegate: NSObject, NSApplicationDelegate, ProfileManagerDelegate {

    private let store = ProfileStore()
    private let runner = ActionRunner()
    private let dfr = DFRBridge()

    private var profiles: [Profile] = []
    private var profileManager: ProfileManager!
    private var touchBarController: TouchBarController!
    private var configWindow: ConfigWindowController?
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 1. Permesso Accessibilità (necessario per inviare eventi). NB: il
        //    permesso è legato all'IDENTITÀ del binario: l'app in /Applications è
        //    diversa dal binario di `swift run`, quindi va concesso di nuovo.
        if !AccessibilityPermission.isGranted {
            promptForAccessibility()
        }

        // 2. Carica profili (salvati o default).
        profiles = store.load()

        // 3. Touch bar controller + manager.
        touchBarController = TouchBarController(runner: runner, dfr: dfr)
        touchBarController.setProfiles(profiles)

        profileManager = ProfileManager(profiles: profiles)
        profileManager.delegate = self

        // 4. Avvio osservazione foreground. NESSUNA presenza persistente nel
        //    Control Strip: la barra appare solo quando un'app target è in primo
        //    piano (present), e sparisce del tutto altrove (dismiss).
        profileManager.start()

        // 5. Icona nella barra dei menu con voce "Configura…".
        setupStatusItem()
    }

    func applicationWillTerminate(_ notification: Notification) {
        dfr.dismiss()
    }

    // MARK: - Permesso Accessibilità

    /// Mostra il prompt di sistema, apre il pannello Accessibilità e spiega con
    /// un alert cosa fare. Poi ricontrolla a intervalli e, appena concesso, si
    /// rilancia da solo (il permesso si applica davvero solo dopo un riavvio).
    private func promptForAccessibility() {
        AccessibilityPermission.request()        // prompt di sistema
        AccessibilityPermission.openSettings()   // apre direttamente il pannello

        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Abilita TouchDawn in Accessibilità"
        alert.informativeText = """
        Per inviare i tasti alle app, TouchDawn ha bisogno del permesso Accessibilità.

        In Impostazioni di Sistema → Privacy e sicurezza → Accessibilità, attiva \
        l'interruttore accanto a TouchDawn (se c'è una vecchia voce TouchDawn \
        disattivata, rimuovila con "−" e riaggiungi questa).

        Poi l'app si riavvierà da sola per applicare il permesso.
        """
        alert.addButton(withTitle: "Ho capito")
        alert.runModal()

        // Polling: appena il permesso compare, riavvia l'app.
        Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { timer in
            if AccessibilityPermission.isGranted {
                timer.invalidate()
                self.relaunch()
            }
        }
    }

    /// Si rilancia e termina l'istanza corrente (necessario perché il permesso
    /// Accessibilità viene letto all'avvio del processo).
    private func relaunch() {
        let url = Bundle.main.bundleURL
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: url, configuration: config) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }

    // MARK: - ProfileManagerDelegate

    func profileManager(_ manager: ProfileManager, didActivate profile: Profile?) {
        touchBarController.activate(profile)
    }

    // MARK: - Status item

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName: "slider.horizontal.3",
                                     accessibilityDescription: "TouchDawn")
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Configura…",
                                action: #selector(openConfig), keyEquivalent: ","))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Esci",
                                action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu
        statusItem = item
    }

    @objc private func openConfig() {
        let win = ConfigWindowController(store: store, profiles: profiles)
        win.onChange = { [weak self] updated in
            guard let self = self else { return }
            self.profiles = updated
            self.touchBarController.setProfiles(updated)
            self.profileManager.update(profiles: updated)
        }
        win.showWindow(nil)
        win.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        configWindow = win
    }
}

// Entry point.
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)  // app da barra dei menu, senza icona nel Dock
app.run()
