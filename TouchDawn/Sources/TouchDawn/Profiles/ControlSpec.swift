import Foundation

/// Descrive un singolo controllo della Touch Bar in modo dichiarativo.
/// I profili sono liste ordinate di `ControlSpec`. L'ordine è ciò che l'utente
/// può modificare dalla finestra di configurazione.
struct ControlSpec: Codable, Identifiable, Equatable {

    /// Identificatore stabile, usato anche come chiave nel Control Strip e per
    /// salvare ordine/preferenze. Per gli item "vivi" del profilo Scrivania il
    /// prefisso (`desktop.clock`, `desktop.weather`, …) seleziona il provider.
    let id: String

    /// Etichetta mostrata nella finestra di configurazione.
    let label: String

    /// Nome icona SF Symbol (nil = solo testo).
    let symbolName: String?

    /// Tipo di item da costruire sulla Touch Bar.
    let kind: Kind

    /// Azione eseguita all'attivazione (per i tipi che ne hanno una diretta).
    let action: Action?

    /// Se false, il controllo esiste nel profilo ma non viene mostrato.
    var enabled: Bool

    /// Se true, l'item resta nel Control Strip anche quando il profilo non è
    /// attivo (caso: Avanti/Indietro di Notion sempre visibili).
    var alwaysVisible: Bool

    /// Parametri configurabili della funzione, tutti come stringa: i provider li
    /// interpretano (es. `city` del meteo, `work`/`break` del pomodoro, `coins`
    /// della crypto, `format` dell'orologio). Editabili dal menu di config.
    var params: [String: String]

    /// Per i controlli di tipo `.group`: i controlli figli mostrati nella
    /// sotto-barra quando il gruppo viene aperto.
    var children: [ControlSpec]?

    enum Kind: String, Codable {
        case button            // tap → azione singola
        case colorPopover      // popover colori (Notion)
        case listPopover       // popover lista a scelta (modello, ragionamento)
        case expandingSearch   // lente che si espande in campo di testo
        case cyclingButton     // ogni tap avanza a uno stato successivo (switch sessione)
        case liveLabel         // etichetta che si aggiorna dal vivo (ora, meteo, stats…)
        case group             // apre una sotto-barra con i controlli figli
        case mascot            // mascotte animata (nessuna azione)
        case scroll            // "Scorri ›": pagina i controlli che non entrano
    }

    init(id: String,
         label: String,
         symbolName: String?,
         kind: Kind,
         action: Action?,
         enabled: Bool,
         alwaysVisible: Bool,
         params: [String: String] = [:],
         children: [ControlSpec]? = nil) {
        self.id = id
        self.label = label
        self.symbolName = symbolName
        self.kind = kind
        self.action = action
        self.enabled = enabled
        self.alwaysVisible = alwaysVisible
        self.params = params
        self.children = children
    }

    enum CodingKeys: String, CodingKey {
        case id, label, symbolName, kind, action, enabled, alwaysVisible, params, children
    }
}

// Decodifica tollerante: i campi nuovi (`params`, `children`) hanno un default,
// così aggiungere parametri in futuro non invalida le preferenze salvate.
// L'init è in extension per non sopprimere l'init membro definito sopra.
extension ControlSpec {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        label = try c.decode(String.self, forKey: .label)
        symbolName = try c.decodeIfPresent(String.self, forKey: .symbolName)
        kind = try c.decode(Kind.self, forKey: .kind)
        action = try c.decodeIfPresent(Action.self, forKey: .action)
        enabled = try c.decode(Bool.self, forKey: .enabled)
        alwaysVisible = try c.decodeIfPresent(Bool.self, forKey: .alwaysVisible) ?? false
        params = try c.decodeIfPresent([String: String].self, forKey: .params) ?? [:]
        children = try c.decodeIfPresent([ControlSpec].self, forKey: .children)
    }
}
