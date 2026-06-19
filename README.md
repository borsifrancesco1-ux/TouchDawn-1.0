# TouchDawn-1.0
Breathe new life into your Mac's Touch Bar. A utility to resurrect, customize, and maximize the potential of the MacBook Touch Bar.
# Istruzioni per Claude Code

Questo file orienta lo sviluppo di TouchDawn. Leggilo prima di toccare il
codice.

## Cos'è

App macOS che mostra controlli sulla Touch Bar in base all'app in primo piano
(Notion, Claude) e ne pilota le funzioni inviando scorciatoie da tastiera native
via `CGEvent`. Le app target non hanno API locali: si agisce da "telecomando".

## Stato attuale

Gli scheletri di tutti i file esistono e sono commentati con `// TODO:`. La
logica va implementata. Nessun file è completo a livello funzionale.

## Regole di lavoro

1. **Segui l'ordine in `Docs/DEVELOPMENT.md`** (sezione "Ordine di
   implementazione consigliato"). Non saltare al modulo DFR prima di aver fatto
   funzionare la NSTouchBar locale.
2. **Non inventare API delle app target.** Usa solo le scorciatoie elencate in
   `Docs/SHORTCUTS.md`. Se serve una scorciatoia non elencata, segnalalo invece
   di assumerla.
3. **L'ordine dell'array `controls` in un `Profile` È l'ordine sulla Touch
   Bar.** Il riordino nella finestra di configurazione si limita a permutare
   quell'array e salvare. Non introdurre un secondo concetto di "ordine".
4. **I ritardi nelle sequenze sono necessari**: Electron ignora input troppo
   ravvicinati. Rispetta gli step `.delay`.
5. **Permesso Accessibilità**: senza, i `CGEvent` non hanno effetto. Verifica
   sempre `AccessibilityPermission.isGranted` prima di dare per scontato che un
   tasto "non funzioni".
6. **Bundle id da verificare** prima dell'uso reale:
   ```bash
   osascript -e 'id of app "Notion"'
   osascript -e 'id of app "Claude"'
   ```
   Aggiorna `DefaultProfiles.swift` con i valori reali.

## Build

```bash
swift build
swift run TouchDawn
```

## Punti fragili noti (non sorprenderti)

- **DFRBridge**: API private. Su alcune versioni di macOS conviene usare
  `NSTouchBar.presentSystemModal(_:systemTrayItemIdentifier:)` invece delle
  funzioni DFR dirette. Prova prima quella.
- **Switch sessione Claude (Chat/Cowork/Code)**: la sequenza esatta va tarata
  manualmente sul setup; lascia il codice parametrico.
- **Switch connettori "live"**: NON implementare gli switch animati che leggono
  lo stato. Solo apertura del menu `/connectors`. Lo stato on/off non è leggibile
  in modo affidabile.

## Mappa dei file

- `App/` — avvio (`main.swift`), finestra di config.
- `Profiles/` — modello dati (`Profile`, `ControlSpec`, `Action`), default,
  manager del foreground, persistenza.
- `TouchBar/` — costruzione item, item speciali (colori, lista, lente).
- `DFR/` — Control Strip globale (API private + bridging header).
- `Util/` — invio eventi (`ActionRunner`, `Keystroke`), permesso accessibilità.
- `Docs/` — architettura, sviluppo, scorciatoie.
