import Foundation

/// Un profilo raggruppa i controlli per una specifica app target.
/// Diventa attivo quando l'app con `targetBundleID` passa in primo piano.
struct Profile: Codable, Identifiable, Equatable {

    /// Identificatore del profilo (es. "notion", "claude", "desktop").
    let id: String

    /// Nome leggibile per la finestra di configurazione.
    let name: String

    /// Bundle id dell'app target. Quando questa app è in foreground, il profilo
    /// si attiva. Verificare i valori reali con:
    ///   osascript -e 'id of app "Notion"'
    let targetBundleID: String

    /// Lista ORDINATA di controlli. L'ordine di questo array è esattamente
    /// l'ordine mostrato sulla Touch Bar ed è ciò che l'utente riordina dalla
    /// finestra di configurazione.
    var controls: [ControlSpec]

    /// Se true il profilo si attiva da solo quando l'app va in foreground.
    /// Se false l'utente deve attivarlo a mano (tasto interruttore).
    var autoActivate: Bool

    /// Se true la barra di sistema mostra la "X" di chiusura quando è in primo
    /// piano. La Scrivania la imposta a `false`: la barra resta presente finché
    /// si è sul desktop e sparisce da sé quando si passa a un'altra app, senza
    /// che l'utente possa (o debba) chiuderla a mano.
    var showsCloseBox: Bool

    init(id: String,
         name: String,
         targetBundleID: String,
         controls: [ControlSpec],
         autoActivate: Bool,
         showsCloseBox: Bool = true) {
        self.id = id
        self.name = name
        self.targetBundleID = targetBundleID
        self.controls = controls
        self.autoActivate = autoActivate
        self.showsCloseBox = showsCloseBox
    }

    enum CodingKeys: String, CodingKey {
        case id, name, targetBundleID, controls, autoActivate, showsCloseBox
    }
}

// Decodifica tollerante: `showsCloseBox` ha un default così le preferenze
// salvate prima dell'aggiunta del campo restano leggibili.
extension Profile {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        targetBundleID = try c.decode(String.self, forKey: .targetBundleID)
        controls = try c.decode([ControlSpec].self, forKey: .controls)
        autoActivate = try c.decode(Bool.self, forKey: .autoActivate)
        showsCloseBox = try c.decodeIfPresent(Bool.self, forKey: .showsCloseBox) ?? true
    }
}
