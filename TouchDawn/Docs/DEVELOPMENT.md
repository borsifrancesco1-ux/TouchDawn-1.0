# Sviluppo

Guida per implementare TouchDawn con Claude Code.

## Prerequisiti

```bash
# Command Line Tools: portano il compilatore Swift e i framework di sistema.
xcode-select --install
```

Xcode completo non è strettamente necessario per la build da terminale, ma
serve se vuoi il debugger visuale o gestire entitlements via UI.

Verifica:

```bash
swift --version   # deve rispondere senza errori
```

## Build ed esecuzione

```bash
swift build               # compila
swift run TouchDawn      # avvia l'app
```

Per una build di release:

```bash
swift build -c release
```

## Primo avvio

1. L'app chiede il permesso **Accessibilità**. Concedilo in Impostazioni di
   Sistema → Privacy e sicurezza → Accessibilità.
2. Senza Touch Bar fisica non vedrai nulla: usa un Mac compatibile.
3. Apri Notion o Claude e verifica che il profilo corretto si attivi.

## Ordine di implementazione consigliato

Implementa nei file gli scheletri seguendo i `// TODO:` presenti. Sequenza
consigliata, dal più semplice al più rischioso:

- [ ] **1. Util/Keystroke + Util/ActionRunner** — invio di una singola
      scorciatoia via `CGEvent`. Testa con un caso banale (es. `⌘B` mentre
      scrivi in Notion).
- [ ] **2. Util/AccessibilityPermission** — controllo e richiesta permesso.
- [ ] **3. Profiles/ControlSpec + Profile + DefaultProfiles** — definisci il
      profilo Notion con i soli tasti grassetto/corsivo per cominciare.
- [ ] **4. TouchBar/TouchBarController** — mostra quei due tasti come
      `NSTouchBar` locale (app TouchDawn in foreground). A questo punto i tasti
      funzionano solo quando TouchDawn è l'app attiva.
- [ ] **5. DFR/DFRBridge + DFRFoundation.h** — porta gli item nel Control Strip
      globale, così appaiono mentre Notion è in foreground. **Modulo critico.**
- [ ] **6. Profiles/ProfileManager** — switch automatico del profilo in base
      all'app in foreground.
- [ ] **7. Estendi i profili** — aggiungi navigazione avanti/indietro, tasto
      Claude/Notion, poi i popover.
- [ ] **8. TouchBar/ColorPopover + sequenza colori Notion** — popover colori +
      logica `/colore` → `⌘⇧H`.
- [ ] **9. TouchBar/ExpandingSearchItem** — lente che si espande in barra.
- [ ] **10. TouchBar/ListPopover** — modello e ragionamento per Claude.
- [ ] **11. Profili Claude completi** — progetti, connettori, switch sessione.
- [ ] **12. Config/Preferences + ProfileStore** — persistenza.
- [ ] **13. App/ConfigWindowController** — finestra con riordino drag & drop e
      toggle.

## Note di rischio

- **DFRBridge** usa API private. Se non funziona su una certa versione di
  macOS, isola il problema qui. Per il primo prototipo si può saltare e usare
  solo `NSTouchBar` locale (passi 1–4).
- **Switch connettori "live"**: non c'è modo affidabile di leggere lo stato
  on/off dei connettori di Claude. Implementare solo l'apertura del menu
  (`/connectors`); rimandare gli switch animati a una fase sperimentale.
- **Sequenze con testo digitato** (es. `⌘K` → "projects" → ⏎): inserire piccoli
  ritardi tra gli eventi, altrimenti l'app target non fa in tempo a registrare
  i caratteri. Vedi `ActionRunner`.

## Test manuale

Non ci sono unit test significativi per l'invio eventi (richiede UI reale).
Testa manualmente ogni controllo con l'app target aperta, seguendo la tabella
in `README.md`.
