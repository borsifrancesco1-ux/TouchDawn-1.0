# TouchDawn

*Dawn* = alba: la Touch Bar che rinasce.

Riporta in vita la Touch Bar. TouchDawn è un'app macOS che mostra controlli
contestuali sulla Touch Bar in base all'applicazione in primo piano, riempiendo
il vuoto lasciato dalle utility ormai abbandonate (Touché, BetterTouchTool Touch
Bar, ecc.).

I controlli agiscono "da telecomando": inviano scorciatoie da tastiera native
alle app target (Claude, Notion) tramite `CGEvent`. Non usano API di
integrazione private delle app, che non esistono — usano solo scorciatoie
documentate.

> ⚠️ **Requisiti hardware.** Serve un Mac con Touch Bar fisica (MacBook Pro
> 2016–2021). Su macchine senza Touch Bar l'app si avvia ma non mostra nulla.

> ⚠️ **API private.** Per mostrare item nel Control Strip globale (cioè anche
> quando in foreground c'è un'app di terzi) TouchDawn usa il framework privato
> `DFRFoundation`. Funziona benissimo per uso personale, ma **non è
> distribuibile su Mac App Store**. Distribuzione prevista: GitHub.

---

## Installazione

Scarica l'ultimo **`TouchDawn.dmg`**, aprilo e trascina **TouchDawn** nella
cartella **Applicazioni**.

> ⚠️ **Primo avvio.** L'app è firmata ad-hoc (non con un Developer ID Apple),
> quindi al primo avvio macOS la blocca con l'avviso *"impossibile verificare lo
> sviluppatore"*. Fai **clic destro sull'icona → Apri**, poi conferma **Apri**
> nella finestra che compare: serve **solo la prima volta**. In alternativa, da
> terminale:
>
> ```bash
> xattr -dr com.apple.quarantine /Applications/TouchDawn.app
> ```

Al primo utilizzo TouchDawn chiede l'accesso ad **Accessibilità** (vedi
[Permessi richiesti](#permessi-richiesti)).

---

## Funzionalità

I controlli sono organizzati in **profili**, uno per app target. Un profilo si
attiva automaticamente quando l'app corrispondente passa in primo piano.

### Profilo Notion

| Controllo | Comportamento | Scorciatoia inviata |
|---|---|---|
| ◀ Indietro | Naviga alla pagina precedente | `⌘[` |
| ▶ Avanti | Naviga alla pagina successiva | `⌘]` |
| **B** Grassetto | Toggle grassetto sulla selezione | `⌘B` |
| *I* Corsivo | Toggle corsivo sulla selezione | `⌘I` |
| 🎨 Colore testo | Popover colori → applica e poi ripete | `/colore` poi `⌘⇧H` |
| 🖍 Evidenziatore | Popover colori → applica e poi ripete | `/colore background` poi `⌘⇧H` |
| Claude | Porta l'app Claude in primo piano | — |

I tasti **Indietro/Avanti** restano sempre visibili nel Control Strip; gli altri
appaiono quando Notion è in foreground.

### Profilo Claude

| Controllo | Comportamento | Scorciatoia inviata |
|---|---|---|
| 🔍 Cerca | Lente che si espande in barra di ricerca | `⌘F` |
| Progetti | Apre l'area progetti | `⌘K` → "projects" → ⏎ |
| Connettori | Apre il menu connettori | `/connectors` |
| Sessione | Cicla tra Chat / Cowork / Code | `⌘K` → modalità → ⏎ |
| Modello | Popover: scegli modello | `/model` → selezione |
| Ragionamento | Popover: scegli livello di effort | `/think` → selezione |
| Notion | Porta l'app Notion in primo piano | — |

---

## Personalizzazione

TouchDawn ha una **finestra di configurazione** (icona nella barra dei menu →
"Configura…") dove puoi:

- **Riordinare i tasti** di ciascun profilo trascinandoli.
- Attivare/disattivare singoli controlli.
- Scegliere i colori mostrati nei popover di Notion.
- Definire se un profilo si attiva in automatico o solo a richiesta.

L'ordine e le preferenze sono salvati in `UserDefaults` e ricaricati all'avvio.

---

## Architettura in breve

```
NSWorkspace (app in foreground)
        │
        ▼
ProfileManager  ──►  sceglie il profilo attivo (Notion / Claude / nessuno)
        │
        ▼
TouchBarController  ──►  costruisce gli NSTouchBarItem dal profilo
        │
        ▼
DFRBridge  ──►  registra gli item nel Control Strip globale (API private)
        │
        ▼
ActionRunner  ──►  esegue l'azione del tasto (CGEvent: invio scorciatoie)
```

Vedi [`Docs/ARCHITECTURE.md`](Docs/ARCHITECTURE.md) per il dettaglio.

---

## Sviluppo

Vedi [`Docs/DEVELOPMENT.md`](Docs/DEVELOPMENT.md) per setup, build ed esecuzione.

Requisiti minimi:

```bash
xcode-select --install   # Command Line Tools (compilatore Swift)
```

Build ed esecuzione:

```bash
swift build
swift run TouchDawn
```

### Creare il pacchetto distribuibile

```bash
./Packaging/make_app.sh   # builda l'app universale e la installa in /Applications
./Packaging/make_dmg.sh   # builda l'app universale e crea Packaging/dist/TouchDawn.dmg
```

---

## Permessi richiesti

Al primo avvio TouchDawn chiede l'accesso ad **Accessibilità** (Impostazioni di
Sistema → Privacy e sicurezza → Accessibilità). Serve per inviare gli eventi da
tastiera alle app target via `CGEvent`. Senza questo permesso i tasti non hanno
effetto.

---

## Stato del progetto

✅ Funzionante e impacchettabile. Il codice compila in release e si esporta in un
`.dmg` universale (arm64 + x86_64) con
[`Packaging/make_dmg.sh`](Packaging/make_dmg.sh). Profili disponibili: **Notion**,
**Claude** e **Scrivania** (widget di sistema con elementi live e mascotte
animata).

## Licenza

MIT. Vedi [`LICENSE`](LICENSE).
