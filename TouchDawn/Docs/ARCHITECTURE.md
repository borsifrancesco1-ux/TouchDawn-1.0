# Architettura

Questo documento descrive come è strutturato TouchDawn, perché, e dove
intervenire per aggiungere funzioni.

## Principio guida

Le app target (Claude, Notion) sono Electron e **non espongono API di
automazione locale**. TouchDawn non tenta di "integrarsi": agisce dall'esterno
inviando scorciatoie da tastiera native via `CGEvent`. Ogni controllo della
Touch Bar = una scorciatoia (o una breve sequenza di scorciatoie) inviata
all'app in primo piano.

Questa scelta rende tutto fragile rispetto a cambi di scorciatoie nelle app, ma
è l'unico approccio possibile senza API ufficiali. Le scorciatoie usate sono
quelle documentate (vedi `Docs/SHORTCUTS.md`).

## Componenti

### 1. `App/` — ciclo di vita e UI di configurazione
- `AppDelegate.swift` — avvio, richiesta permessi Accessibilità, item nella
  barra dei menu.
- `ConfigWindowController.swift` — finestra di configurazione con la lista
  riordinabile dei controlli (drag & drop) e i toggle di attivazione.

### 2. `Profiles/` — cosa mostrare e per quale app
- `Profile.swift` — modello dati di un profilo: id dell'app target, lista
  ordinata di `ControlSpec`.
- `ControlSpec.swift` — descrizione di un singolo controllo: tipo (bottone,
  popover colori, popover lista, lente espandibile), etichetta, icona, azione
  associata, flag abilitato.
- `ProfileManager.swift` — osserva `NSWorkspace.didActivateApplicationNotification`,
  determina quale profilo è attivo e notifica il `TouchBarController`.
- `ProfileStore.swift` — persistenza ordine/preferenze in `UserDefaults`.
- `DefaultProfiles.swift` — definizione dei profili Notion e Claude di default.

### 3. `TouchBar/` — costruzione degli item
- `TouchBarController.swift` — riceve il profilo attivo e costruisce gli
  `NSTouchBarItem` rispettando l'ordine salvato. Gestisce lo stato della lente
  (collassata ↔ barra di ricerca) e i popover.
- `ColorPopover.swift` — popover con i colori base per Notion.
- `ListPopover.swift` — popover per modello / ragionamento (Claude).
- `ExpandingSearchItem.swift` — l'item lente che si espande in campo di testo.

### 4. `DFR/` — Control Strip globale (API private)
- `DFRBridge.swift` — wrapper sulle funzioni private di `DFRFoundation`
  (`DFRElementSetControlStripPresenceForIdentifier`,
  `DFRSystemModalShowsCloseBoxWhenFrontMost`, ecc.) per piazzare gli item nel
  Control Strip indipendentemente dall'app in primo piano.
- `DFRFoundation.h` — dichiarazioni delle funzioni private (bridging header).

> Questo è il modulo "fuori standard". Se Apple cambia `DFRFoundation` tra
> versioni di macOS, è qui che va aggiornato.

### 5. `Config/` — modello delle preferenze utente
- `Preferences.swift` — struct Codable con ordine dei controlli per profilo,
  controlli abilitati, colori scelti, modalità di attivazione.

### 6. `Util/` — utilità trasversali
- `ActionRunner.swift` — esegue le azioni: invio scorciatoie via `CGEvent`,
  attivazione di un'altra app via `NSWorkspace`. È il punto in cui ogni
  `ControlSpec.action` viene tradotto in eventi reali.
- `Keystroke.swift` — descrizione type-safe di una combinazione di tasti e
  delle sequenze (es. `⌘K` → testo → ⏎).
- `AccessibilityPermission.swift` — controllo e richiesta del permesso
  Accessibilità.

## Flusso di una pressione tasto

1. L'utente tocca un item sulla Touch Bar.
2. `TouchBarController` riceve l'azione e individua il `ControlSpec`.
3. Passa l'`Action` del controllo all'`ActionRunner`.
4. `ActionRunner` traduce l'azione in uno o più `Keystroke` e li emette con
   `CGEvent` verso l'app in primo piano (o attiva un'altra app).

## Flusso di riordino (finestra di configurazione)

1. L'utente trascina un controllo nella lista della `ConfigWindowController`.
2. La nuova posizione aggiorna l'array ordinato nel `Profile`.
3. `ProfileStore` salva in `UserDefaults`.
4. `TouchBarController` ricostruisce la Touch Bar con il nuovo ordine.

## Punti di estensione

- **Aggiungere un controllo**: crea un nuovo `ControlSpec` in
  `DefaultProfiles.swift` e, se serve un tipo nuovo di item, aggiungilo in
  `TouchBar/`.
- **Aggiungere un profilo per un'altra app**: nuovo `Profile` con il bundle id
  dell'app + lista di `ControlSpec`. `ProfileManager` lo selezionerà
  automaticamente.
- **Aggiungere un'azione**: estendi l'enum `Action` e gestiscila in
  `ActionRunner`.
