import Foundation

/// Cosa fa un controllo quando viene attivato. L'`ActionRunner` traduce ogni
/// caso in eventi reali (CGEvent, AppleScript, AX, attivazione app, comandi di
/// sistema).
enum Action: Codable, Equatable {

    /// Invia una singola combinazione di tasti all'app in primo piano.
    case keystroke(Keystroke)

    /// Invia una sequenza ordinata di passi (tasti + testo + ritardi).
    /// Usato per cose come ⌘K → "projects" → ⏎.
    case sequence([Step])

    /// Porta in primo piano l'app con questo bundle identifier.
    case activateApp(bundleID: String)

    /// Applica un colore Notion: la prima volta invia la sequenza slash, poi
    /// usa ⌘⇧H per ripeterlo. Lo stato "ultimo colore" è gestito dal runner.
    case applyNotionColor(slashCommand: String)

    /// Avanza il pulsante ciclico (switch sessione Claude). Il runner tiene
    /// l'indice corrente e invia la sequenza associata allo stato successivo.
    case cycle(states: [String])

    /// Clicca una voce di menu dell'app target (via System Events/Accessibilità).
    /// Robusto e indipendente dal layout: usato per Indietro/Avanti di Notion
    /// (menu "History" → "Back"/"Forward"), dove ⌘[/⌘] da tastiera collidono con
    /// lo zoom su layout italiano. `appName` è il nome del PROCESSO (es. "Notion").
    case menuItem(appName: String, menu: String, item: String)

    /// Sposta/ridimensiona la finestra dell'app in primo piano via Accessibilità
    /// (window management: metà sinistra/destra, centro, massimizza, terzi).
    case windowSnap(WindowSnap)

    /// Comando di sistema rapido (mute, sospensione, screenshot, blocco schermo).
    case systemControl(SystemControl)

    /// Apre un URL o un percorso file con l'app predefinita.
    case openURL(String)

    /// Posizione di snapping della finestra attiva.
    enum WindowSnap: String, Codable {
        case leftHalf, rightHalf, center, maximize, leftThird, centerThird, rightThird
    }

    /// Comandi di sistema gestiti direttamente dal runner.
    enum SystemControl: String, Codable {
        case mute, sleep, screenshot, lock
    }

    /// Un passo di una `sequence`.
    enum Step: Codable, Equatable {
        case keys(Keystroke)        // una combinazione di tasti
        case text(String)           // testo da digitare carattere per carattere
        case delay(milliseconds: Int) // pausa per dare tempo all'app target
    }
}
