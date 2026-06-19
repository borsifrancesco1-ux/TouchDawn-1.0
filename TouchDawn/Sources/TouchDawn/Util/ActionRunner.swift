import AppKit
import CoreGraphics

/// Esegue le azioni dei controlli traducendole in eventi reali.
/// Cuore "telecomando" dell'app: tutto ciò che tocca le app target passa di qui.
final class ActionRunner {

    /// Stato per i controlli ciclici (indice corrente).
    private var cycleIndexByControl: [String: Int] = [:]

    /// Coda dedicata su cui girano le sequenze: i ritardi (`usleep`) non devono
    /// MAI bloccare il main thread, altrimenti la UI/Touch Bar si freezerebbe.
    /// Seriale, così i passi di una sequenza restano in ordine.
    private let sequenceQueue = DispatchQueue(label: "com.touchdawn.sequence")

    /// Sorgente eventi riutilizzata per tutte le emissioni.
    private let source = CGEventSource(stateID: .combinedSessionState)

    /// Punto d'ingresso unico. `controlID` serve a mantenere lo stato per i
    /// controlli ciclici e per i colori.
    func run(_ action: Action, controlID: String) {
        switch action {
        case .keystroke(let k):
            send(k)

        case .sequence(let steps):
            runSequence(steps)

        case .activateApp(let bundleID):
            activate(bundleID: bundleID)

        case .applyNotionColor(let slash):
            applyNotionColor(slash, controlID: controlID)

        case .cycle(let states):
            cycle(states, controlID: controlID)

        case .menuItem(let appName, let menu, let item):
            clickMenuItem(appName: appName, menu: menu, item: item)

        case .windowSnap(let snap):
            WindowManager.snap(snap)

        case .systemControl(let control):
            SystemControls.run(control)

        case .openURL(let string):
            openURL(string)
        }
    }

    /// Apre un URL (http/https) o un percorso file con l'app predefinita.
    private func openURL(_ string: String) {
        if let url = URL(string: string), url.scheme != nil {
            NSWorkspace.shared.open(url)
        } else {
            NSWorkspace.shared.open(URL(fileURLWithPath: (string as NSString).expandingTildeInPath))
        }
    }

    /// Esegue una sequenza arbitraria di passi. Usato dai popover/ricerca che
    /// compongono i passi dinamicamente (es. /model + voce scelta).
    func run(steps: [Action.Step]) {
        runSequence(steps)
    }

    /// Helper per la lente di ricerca Claude: apre la find bar (⌘F), poi digita
    /// la stringa raccolta nel campo della Touch Bar.
    func runSearch(text: String) {
        guard !text.isEmpty else {
            send(Keystroke(key: .f, modifiers: [.command]))
            return
        }
        runSequence([
            .keys(Keystroke(key: .f, modifiers: [.command])),
            .delay(milliseconds: 150),
            .text(text)
        ])
    }

    // MARK: - Invio tasti

    /// Invia una combinazione di tasti come CGEvent keyDown+keyUp.
    /// NOTA: senza permesso Accessibilità gli eventi vengono ignorati dal sistema.
    /// Keycode dei tasti modificatori (sinistri), per premerli/rilasciarli come
    /// eventi reali e non solo via flag.
    private static let modifierKeyCodes: [(flag: CGEventFlags, keyCode: CGKeyCode)] = [
        (.maskCommand, 0x37),   // ⌘ sinistro
        (.maskShift, 0x38),     // ⇧ sinistro
        (.maskAlternate, 0x3A), // ⌥ sinistro
        (.maskControl, 0x3B),   // ⌃ sinistro
    ]

    private func send(_ k: Keystroke) {
        // I tasti basati su CARATTERE (parentesi ⌘[ / ⌘]) NON si riescono a
        // inviare in modo affidabile con CGEvent su layout non-US: Electron deriva
        // il carattere dal keycode e non vede "[". Li mandiamo via System Events,
        // che gestisce il layout e produce un ⌘[ riconosciuto dall'app.
        if let character = k.key.character {
            sendViaSystemEvents(character: character, modifiers: k.modifiers)
            return
        }

        // Tutti gli altri: CGEvent con simulazione della pressione fisica completa
        // (modificatori come veri keyDown/keyUp, non solo flag).
        let flags = k.modifiers.reduce(into: CGEventFlags()) { $0.insert($1.cgFlag) }
        let keyCode = k.key.rawValue
        let activeModifiers = ActionRunner.modifierKeyCodes.filter { flags.contains($0.flag) }

        var building: CGEventFlags = []
        for mod in activeModifiers {
            building.insert(mod.flag)
            post(keyCode: mod.keyCode, keyDown: true, flags: building)
        }
        post(keyCode: keyCode, keyDown: true, flags: flags)
        post(keyCode: keyCode, keyDown: false, flags: flags)
        for mod in activeModifiers.reversed() {
            building.remove(mod.flag)
            post(keyCode: mod.keyCode, keyDown: false, flags: building)
        }
    }

    /// Clicca una voce di menu dell'app target via System Events. È il metodo
    /// affidabile per Indietro/Avanti di Notion (menu "History"): bypassa la
    /// tastiera, quindi niente conflitti di layout o con lo zoom.
    private func clickMenuItem(appName: String, menu: String, item: String) {
        let source = "tell application \"System Events\" to tell process \"\(appName)\" "
            + "to click menu item \"\(item)\" of menu \"\(menu)\" of menu bar 1"
        if let script = NSAppleScript(source: source) {
            var error: NSDictionary?
            script.executeAndReturnError(&error)
            if let error = error {
                NSLog("[TouchDawn] click menu '\(menu)>\(item)' fallito (permesso Automazione?): \(error)")
            }
        }
    }

    /// Invia una scorciatoia a CARATTERE tramite System Events. È il modo robusto
    /// e indipendente dal layout per ⌘[ / ⌘]. Richiede il permesso "Automazione"
    /// (controllo di System Events): la prima volta macOS lo chiede.
    private func sendViaSystemEvents(character: Character, modifiers: [Keystroke.Modifier]) {
        let mods = modifiers.map { m -> String in
            switch m {
            case .command: return "command down"
            case .shift:   return "shift down"
            case .option:  return "option down"
            case .control: return "control down"
            }
        }.joined(separator: ", ")

        let key = String(character)
        let source = mods.isEmpty
            ? "tell application \"System Events\" to keystroke \"\(key)\""
            : "tell application \"System Events\" to keystroke \"\(key)\" using {\(mods)}"

        if let script = NSAppleScript(source: source) {
            var error: NSDictionary?
            script.executeAndReturnError(&error)
            if let error = error {
                NSLog("[TouchDawn] System Events keystroke fallito (manca il permesso Automazione?): \(error)")
            }
        }
    }

    private func post(keyCode: CGKeyCode, keyDown: Bool, flags: CGEventFlags) {
        guard let event = CGEvent(keyboardEventSource: source,
                                  virtualKey: keyCode, keyDown: keyDown) else { return }
        event.flags = flags
        event.post(tap: .cgAnnotatedSessionEventTap)
    }

    /// Digita testo carattere per carattere usando `keyboardSetUnicodeString`,
    /// che evita di mappare ogni carattere a un keycode (indipendente dal layout).
    private func type(_ text: String) {
        for character in text {
            var utf16 = Array(String(character).utf16)
            if let down = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true) {
                down.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: &utf16)
                down.post(tap: .cgAnnotatedSessionEventTap)
            }
            if let up = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false) {
                up.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: &utf16)
                up.post(tap: .cgAnnotatedSessionEventTap)
            }
        }
    }

    /// Esegue i passi in ordine su `sequenceQueue`, rispettando i ritardi.
    /// I ritardi sono necessari perché Electron non registra input troppo
    /// ravvicinati (vedi CLAUDE.md, regola 4).
    private func runSequence(_ steps: [Action.Step]) {
        sequenceQueue.async { [weak self] in
            guard let self = self else { return }
            for step in steps {
                switch step {
                case .keys(let k):   self.send(k)
                case .text(let t):   self.type(t)
                case .delay(let ms): usleep(useconds_t(max(0, ms) * 1000))
                }
            }
        }
    }

    // MARK: - Attivazione app

    private func activate(bundleID: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            NSLog("[TouchDawn] App non trovata per bundle id '\(bundleID)'. Verifica DefaultProfiles.")
            return
        }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    // MARK: - Colori Notion

    /// Colora il BLOCCO dove si trova il cursore (limite di Notion: da tastiera
    /// non si colora una sotto-selezione). Sequenza:
    ///  1. Freccia destra → collassa l'eventuale selezione SENZA cancellarla
    ///     (così non si "tagliano" più pezzi di testo);
    ///  2. apre la slash menu digitando es. "/blue" o "/blue background";
    ///  3. attende che il menu filtri, poi conferma con ⏎.
    /// Ritardi ampi: la slash menu di Notion deve aprirsi prima dell'Invio.
    private func applyNotionColor(_ slash: String, controlID: String) {
        runSequence([
            .keys(Keystroke(key: .rightArrow, modifiers: [])),
            .delay(milliseconds: 120),
            .text(slash),
            .delay(milliseconds: 350),
            .keys(Keystroke(key: .return_, modifiers: []))
        ])
    }

    // MARK: - Pulsante ciclico (switch sessione Claude)

    /// Avanza allo stato successivo e ne invia la sequenza. Resta PARAMETRICO:
    /// la sequenza concreta (⌘K → nome modalità → ⏎) va tarata sul setup reale
    /// dell'utente (CLAUDE.md: "lascia il codice parametrico").
    private func cycle(_ states: [String], controlID: String) {
        guard !states.isEmpty else { return }
        let next = (cycleIndexByControl[controlID].map { $0 + 1 } ?? 0) % states.count
        cycleIndexByControl[controlID] = next
        let state = states[next]
        runSequence([
            .keys(Keystroke(key: .k, modifiers: [.command])),
            .delay(milliseconds: 150),
            .text(state),
            .delay(milliseconds: 150),
            .keys(Keystroke(key: .return_, modifiers: []))
        ])
    }
}
