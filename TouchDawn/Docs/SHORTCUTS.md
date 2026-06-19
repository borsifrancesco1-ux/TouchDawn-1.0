# Scorciatoie usate

Riferimento delle scorciatoie native su cui si basano i controlli. Tutte
verificate su macOS. Se un'app cambia le sue scorciatoie, aggiornare qui e in
`DefaultProfiles.swift`.

## Notion (macOS)

| Azione | Scorciatoia |
|---|---|
| Indietro (pagina precedente) | `⌘[` |
| Avanti (pagina successiva) | `⌘]` |
| Grassetto (toggle) | `⌘B` |
| Corsivo (toggle) | `⌘I` |
| Sottolineato (toggle) | `⌘U` |
| Applica ultimo colore testo/evidenziatore | `⌘⇧H` |
| Imposta colore via slash | `/` + nome colore (es. `/blue`) |
| Imposta evidenziatore via slash | `/` + colore + `background` (es. `/blue background`) |

**Meccanica colori.** Notion non ha una scorciatoia per *scegliere* un colore
specifico al volo. La strategia:
1. La prima volta che scegli un colore dal popover, TouchDawn invia la
   sequenza slash (`/blue` o `/blue background`) per impostarlo.
2. Da lì in poi, lo stesso tasto usa `⌘⇧H` che **ripete l'ultimo colore usato**
   sulla selezione — il comportamento "finché non lo cambio" richiesto.

## Claude Desktop (macOS)

| Azione | Scorciatoia |
|---|---|
| Find on page (cerca nella chat) | `⌘F` |
| Palette ricerca/navigazione | `⌘K` |
| Apri progetti | `⌘K` → digita "projects" → ⏎ |
| Menu connettori | `/connectors` |
| Model picker | `/model` |
| Reasoning effort / extended thinking | `/think` |
| Switch progetto | `⌘K` → "switch project" |
| Switch modello (alt.) | `⌘K` → "model" |
| Nuova chat | `⌘⇧O` |
| Toggle sidebar | `⌘⇧S` |

**Switch sessione Chat/Cowork/Code.** Non esiste una scorciatoia diretta a
rotazione. Si realizza inviando `⌘K` e selezionando la voce della modalità
successiva. La sequenza esatta va tarata sul setup dell'utente; punto da
verificare in fase di implementazione (vedi `DEVELOPMENT.md`).

**Connettori "live".** `/connectors` apre il menu, ma non è possibile leggere
in modo affidabile lo stato on/off di ciascun connettore per rispecchiarlo
negli switch della Touch Bar. Implementare solo l'apertura del menu.

## Attivazione di un'altra app (tasti Claude↔Notion)

Non è una scorciatoia ma un'attivazione via `NSWorkspace`:

```swift
if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
    NSWorkspace.shared.openApplication(at: url, configuration: .init())
}
```

Bundle id noti (da verificare sul sistema con `osascript -e 'id of app "Notion"'`):
- Notion: `notion.id`
- Claude: `com.anthropic.claudefordesktop` (verificare)
