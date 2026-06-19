import Foundation

/// Definizioni di default dei profili. All'avvio, se non ci sono preferenze
/// salvate, si parte da qui. L'utente può poi riordinare/disabilitare i
/// controlli; le sue modifiche vengono salvate da `ProfileStore`.
enum DefaultProfiles {

    // Bundle id: VERIFICARE sul sistema reale prima del primo uso.
    static let notionBundleID = "notion.id"
    static let claudeBundleID = "com.anthropic.claudefordesktop"
    static let finderBundleID = "com.apple.finder"

    // MARK: - Notion

    static var notion: Profile {
        Profile(
            id: "notion",
            name: "Notion",
            targetBundleID: notionBundleID,
            controls: [
                ControlSpec(
                    id: "notion.back",
                    label: "Indietro",
                    symbolName: "chevron.left",
                    kind: .button,
                    // Clicca History > Back: affidabile, niente conflitti col layout/zoom.
                    action: .menuItem(appName: "Notion", menu: "History", item: "Back"),
                    enabled: true,
                    alwaysVisible: true
                ),
                ControlSpec(
                    id: "notion.forward",
                    label: "Avanti",
                    symbolName: "chevron.right",
                    kind: .button,
                    action: .menuItem(appName: "Notion", menu: "History", item: "Forward"),
                    enabled: true,
                    alwaysVisible: true
                ),
                ControlSpec(
                    id: "notion.bold",
                    label: "Grassetto",
                    symbolName: "bold",
                    kind: .button,
                    action: .keystroke(Keystroke(key: .b, modifiers: [.command])),
                    enabled: true,
                    alwaysVisible: false
                ),
                ControlSpec(
                    id: "notion.italic",
                    label: "Corsivo",
                    symbolName: "italic",
                    kind: .button,
                    action: .keystroke(Keystroke(key: .i, modifiers: [.command])),
                    enabled: true,
                    alwaysVisible: false
                ),
                ControlSpec(
                    id: "notion.undo",
                    label: "Annulla",
                    symbolName: "arrow.uturn.backward",
                    kind: .button,
                    action: .keystroke(Keystroke(key: .z, modifiers: [.command])),       // ⌘Z
                    enabled: true,
                    alwaysVisible: false
                ),
                ControlSpec(
                    id: "notion.redo",
                    label: "Ripristina",
                    symbolName: "arrow.uturn.forward",
                    kind: .button,
                    action: .keystroke(Keystroke(key: .z, modifiers: [.command, .shift])), // ⌘⇧Z
                    enabled: true,
                    alwaysVisible: false
                ),
                ControlSpec(
                    id: "notion.repeatColor",
                    label: "Ripeti colore",
                    symbolName: nil,  // icona composita (tavolozza + orologio) nel controller
                    // ⌘⇧H: applica alla SELEZIONE l'ultimo colore/evidenziatore
                    // impostato a mano in Notion. È l'unico comando che colora
                    // davvero la parte selezionata (non l'intero blocco). Vale sia
                    // per il colore testo sia per l'evidenziatore: in Notion
                    // "l'ultimo colore" è uno solo, quindi un tasto basta.
                    kind: .button,
                    action: .keystroke(Keystroke(key: .h, modifiers: [.command, .shift])),
                    enabled: true,
                    alwaysVisible: false
                ),
                ControlSpec(
                    id: "notion.openClaude",
                    label: "Claude",
                    symbolName: "sparkles",
                    kind: .button,
                    action: .activateApp(bundleID: claudeBundleID),
                    enabled: true,
                    alwaysVisible: false
                )
            ],
            autoActivate: true
        )
    }

    // MARK: - Claude

    static var claude: Profile {
        Profile(
            id: "claude",
            name: "Claude",
            targetBundleID: claudeBundleID,
            // Solo i controlli con un comando diretto FUNZIONANTE oggi.
            // Rimossi (Claude desktop non ha scorciatoie affidabili per questi):
            //  - Cerca, Progetti, Modello, Ragionamento.
            // Restano Connettori (/connectors) e l'apertura di Notion.
            controls: [
                ControlSpec(
                    id: "claude.connectors",
                    label: "Connettori",
                    symbolName: "puzzlepiece",
                    kind: .button,
                    // /connectors: digitare lo slash command nel campo input.
                    action: .sequence([
                        .text("/connectors"),
                        .delay(milliseconds: 100)
                    ]),
                    enabled: true,
                    alwaysVisible: false
                ),
                ControlSpec(
                    id: "claude.openNotion",
                    label: "Notion",
                    symbolName: "doc.text",
                    kind: .button,
                    action: .activateApp(bundleID: notionBundleID),
                    enabled: true,
                    alwaysVisible: false
                )
            ],
            autoActivate: true
        )
    }

    // MARK: - Scrivania (Finder in primo piano = desktop)

    /// Profilo generico di sistema. Attivo quando il Finder è in primo piano
    /// (scrivania senza altre app davanti). Barra SENZA "X" di chiusura
    /// (`showsCloseBox: false`): resta finché si è sul desktop e sparisce da sé
    /// quando si apre un'app. Tutti i controlli sono sempre visibili sul desktop
    /// (`alwaysVisible: false` perché NON devono restare sopra le altre app).
    static var desktop: Profile {
        Profile(
            id: "desktop",
            name: "Scrivania",
            targetBundleID: finderBundleID,
            controls: [
                // 1) Mascotte animata, a sinistra di tutto.
                ControlSpec(id: "desktop.mascot", label: "Mascotte", symbolName: nil,
                            kind: .mascot, action: nil, enabled: true, alwaysVisible: false),

                // 2) Orologio / data (tap → Calendario).
                ControlSpec(id: "desktop.clock", label: "Data e ora", symbolName: nil,
                            kind: .liveLabel, action: nil, enabled: true, alwaysVisible: false,
                            params: ["format": "EEE d  HH:mm"]),

                // 3) Prossimo evento (EventKit, tap → Calendario).
                ControlSpec(id: "desktop.event", label: "Prossimo evento", symbolName: nil,
                            kind: .liveLabel, action: nil, enabled: true, alwaysVisible: false),

                // 4) Meteo (Open-Meteo). Sorgente: posizione attuale (default) o
                //    città fissa. La città resta come fallback.
                ControlSpec(id: "desktop.weather", label: "Meteo", symbolName: nil,
                            kind: .liveLabel, action: nil, enabled: true, alwaysVisible: false,
                            params: ["source": "auto", "city": "Roma"]),

                // 5) Pomodoro (tap → start/pausa).
                ControlSpec(id: "desktop.pomodoro", label: "Pomodoro", symbolName: nil,
                            kind: .liveLabel, action: nil, enabled: true, alwaysVisible: false,
                            params: ["work": "25", "break": "5"]),

                // 6) System stats (tap → Monitoraggio Attività).
                ControlSpec(id: "desktop.stats", label: "System stats", symbolName: nil,
                            kind: .liveLabel, action: nil, enabled: true, alwaysVisible: false,
                            params: ["ip": "0"]),

                // 7) Crypto (CoinGecko).
                ControlSpec(id: "desktop.crypto", label: "Crypto", symbolName: nil,
                            kind: .liveLabel, action: nil, enabled: true, alwaysVisible: false,
                            params: ["coins": "bitcoin,ethereum", "currency": "eur"]),

                // 7b) Azioni / borsa (Yahoo Finance).
                ControlSpec(id: "desktop.stocks", label: "Azioni (borsa)", symbolName: nil,
                            kind: .liveLabel, action: nil, enabled: true, alwaysVisible: false,
                            params: ["symbols": "AAPL,TSLA"]),

                // 8) Gruppo Finestre (window management).
                ControlSpec(id: "desktop.windows", label: "Finestre", symbolName: "macwindow",
                            kind: .group, action: nil, enabled: true, alwaysVisible: false,
                            children: [
                                ControlSpec(id: "win.left", label: "Sinistra", symbolName: "rectangle.lefthalf.filled",
                                            kind: .button, action: .windowSnap(.leftHalf), enabled: true, alwaysVisible: false),
                                ControlSpec(id: "win.center", label: "Centro", symbolName: "rectangle.center.inset.filled",
                                            kind: .button, action: .windowSnap(.center), enabled: true, alwaysVisible: false),
                                ControlSpec(id: "win.right", label: "Destra", symbolName: "rectangle.righthalf.filled",
                                            kind: .button, action: .windowSnap(.rightHalf), enabled: true, alwaysVisible: false),
                                ControlSpec(id: "win.max", label: "Massimizza", symbolName: "rectangle.inset.filled",
                                            kind: .button, action: .windowSnap(.maximize), enabled: true, alwaysVisible: false),
                            ]),

                // 9) Gruppo Sistema (mute / sospendi / screenshot / blocca).
                ControlSpec(id: "desktop.system", label: "Sistema", symbolName: "switch.2",
                            kind: .group, action: nil, enabled: true, alwaysVisible: false,
                            children: [
                                ControlSpec(id: "sys.mute", label: "Muto", symbolName: "speaker.slash.fill",
                                            kind: .button, action: .systemControl(.mute), enabled: true, alwaysVisible: false),
                                ControlSpec(id: "sys.screenshot", label: "Screenshot", symbolName: "camera.viewfinder",
                                            kind: .button, action: .systemControl(.screenshot), enabled: true, alwaysVisible: false),
                                ControlSpec(id: "sys.lock", label: "Blocca", symbolName: "lock.fill",
                                            kind: .button, action: .systemControl(.lock), enabled: true, alwaysVisible: false),
                                ControlSpec(id: "sys.sleep", label: "Sospendi", symbolName: "moon.fill",
                                            kind: .button, action: .systemControl(.sleep), enabled: true, alwaysVisible: false),
                            ]),

                // 10) Gruppo App (launcher). Off di default.
                ControlSpec(id: "desktop.apps", label: "App", symbolName: "square.grid.2x2",
                            kind: .group, action: nil, enabled: false, alwaysVisible: false,
                            children: [
                                ControlSpec(id: "app.finder", label: "Finder", symbolName: "folder.fill",
                                            kind: .button, action: .activateApp(bundleID: finderBundleID), enabled: true, alwaysVisible: false),
                                ControlSpec(id: "app.safari", label: "Safari", symbolName: "safari.fill",
                                            kind: .button, action: .activateApp(bundleID: "com.apple.Safari"), enabled: true, alwaysVisible: false),
                                ControlSpec(id: "app.mail", label: "Mail", symbolName: "envelope.fill",
                                            kind: .button, action: .activateApp(bundleID: "com.apple.mail"), enabled: true, alwaysVisible: false),
                                ControlSpec(id: "app.notes", label: "Note", symbolName: "note.text",
                                            kind: .button, action: .activateApp(bundleID: "com.apple.Notes"), enabled: true, alwaysVisible: false),
                                ControlSpec(id: "app.terminal", label: "Terminale", symbolName: "terminal.fill",
                                            kind: .button, action: .activateApp(bundleID: "com.apple.Terminal"), enabled: true, alwaysVisible: false),
                            ]),
            ],
            autoActivate: true,
            showsCloseBox: false
        )
    }

    static var all: [Profile] { [desktop, notion, claude] }
}
