import Foundation

/// Persistenza dei profili (ordine dei controlli, abilitazioni, colori scelti)
/// in UserDefaults. All'avvio carica le preferenze salvate o, se assenti, i
/// DefaultProfiles.
final class ProfileStore {

    private let defaults: UserDefaults
    // v2: aggiunti profilo Scrivania, item vivi, parametri, gruppi, close box.
    private let key = "TouchDawn.profiles.v2"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Carica i profili salvati, oppure i default al primo avvio. I controlli
    /// nuovi introdotti nei default (es. un tasto aggiunto in un aggiornamento)
    /// vengono UNITI a quelli salvati, così non restano nascosti dalle vecchie
    /// preferenze; l'ordine e le scelte dell'utente sui controlli esistenti
    /// restano intatti.
    func load() -> [Profile] {
        guard let data = defaults.data(forKey: key),
              let saved = try? JSONDecoder().decode([Profile].self, from: data) else {
            return DefaultProfiles.all
        }
        return merge(saved: saved, defaults: DefaultProfiles.all)
    }

    private func merge(saved: [Profile], defaults: [Profile]) -> [Profile] {
        var result: [Profile] = saved.map { savedProfile in
            guard let def = defaults.first(where: { $0.id == savedProfile.id }) else { return savedProfile }
            var merged = savedProfile
            let existing = Set(savedProfile.controls.map { $0.id })
            // Aggiunge in coda i controlli di default non ancora presenti.
            merged.controls.append(contentsOf: def.controls.filter { !existing.contains($0.id) })
            return merged
        }
        // Profili di default mai salvati (es. un nuovo profilo): aggiungili.
        for def in defaults where !saved.contains(where: { $0.id == def.id }) {
            result.append(def)
        }
        return result
    }

    /// Salva l'intero set di profili (chiamato dopo ogni modifica in config).
    func save(_ profiles: [Profile]) {
        do {
            let data = try JSONEncoder().encode(profiles)
            defaults.set(data, forKey: key)
        } catch {
            NSLog("[TouchDawn] Salvataggio profili fallito: \(error)")
        }
    }

    /// Ripristina i default (utile da un pulsante "Reset" in configurazione).
    func reset() -> [Profile] {
        defaults.removeObject(forKey: key)
        return DefaultProfiles.all
    }
}
