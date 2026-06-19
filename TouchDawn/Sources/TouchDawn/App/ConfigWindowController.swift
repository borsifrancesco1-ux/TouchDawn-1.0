import AppKit

/// Finestra di configurazione: lista riordinabile dei controlli per profilo,
/// con toggle di abilitazione. Il riordino avviene via drag & drop nella
/// NSTableView; ogni modifica viene salvata e propagata.
final class ConfigWindowController: NSWindowController,
                                    NSTableViewDataSource, NSTableViewDelegate {

    private let store: ProfileStore
    private var profiles: [Profile]
    private var selectedProfileIndex = 0

    /// Chiamata ad ogni modifica per propagare i nuovi profili al resto dell'app.
    var onChange: (([Profile]) -> Void)?

    private let tableView = NSTableView()
    private let profilePopUp = NSPopUpButton()

    /// Tipo di pasteboard per il drag di riordino righe.
    private static let rowType = NSPasteboard.PasteboardType("com.touchdawn.config.row")

    init(store: ProfileStore, profiles: [Profile]) {
        self.store = store
        self.profiles = profiles
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 460),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "TouchDawn — Configurazione"
        super.init(window: window)
        setupUI()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non supportato") }

    private var controls: [ControlSpec] {
        get { profiles[selectedProfileIndex].controls }
        set { profiles[selectedProfileIndex].controls = newValue }
    }

    private func setupUI() {
        guard let content = window?.contentView else { return }

        // --- Selettore profilo (Notion / Claude) ---
        profilePopUp.translatesAutoresizingMaskIntoConstraints = false
        profilePopUp.target = self
        profilePopUp.action = #selector(profileChanged)
        profilePopUp.addItems(withTitles: profiles.map { $0.name })
        content.addSubview(profilePopUp)

        // --- Tabella controlli ---
        let scroll = NSScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.hasVerticalScroller = true
        scroll.documentView = tableView

        let enabledColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("enabled"))
        enabledColumn.title = "On"
        enabledColumn.width = 40
        let labelColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("label"))
        labelColumn.title = "Controllo"
        labelColumn.width = 300
        let paramsColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("params"))
        paramsColumn.title = "Parametri"
        paramsColumn.width = 110
        tableView.addTableColumn(enabledColumn)
        tableView.addTableColumn(labelColumn)
        tableView.addTableColumn(paramsColumn)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.usesAlternatingRowBackgroundColors = true
        // Abilita il drag & drop per il riordino delle righe.
        tableView.registerForDraggedTypes([ConfigWindowController.rowType])
        tableView.draggingDestinationFeedbackStyle = .gap
        content.addSubview(scroll)

        // --- Pulsante reset ---
        let resetButton = NSButton(title: "Ripristina default",
                                   target: self, action: #selector(resetDefaults))
        resetButton.translatesAutoresizingMaskIntoConstraints = false
        resetButton.bezelStyle = .rounded
        content.addSubview(resetButton)

        NSLayoutConstraint.activate([
            profilePopUp.topAnchor.constraint(equalTo: content.topAnchor, constant: 12),
            profilePopUp.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            profilePopUp.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),

            scroll.topAnchor.constraint(equalTo: profilePopUp.bottomAnchor, constant: 12),
            scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            scroll.bottomAnchor.constraint(equalTo: resetButton.topAnchor, constant: -12),

            resetButton.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            resetButton.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -12),
        ])

        tableView.reloadData()
    }

    // MARK: - Azioni UI

    @objc private func profileChanged() {
        selectedProfileIndex = profilePopUp.indexOfSelectedItem
        tableView.reloadData()
    }

    @objc private func resetDefaults() {
        profiles = store.reset()
        selectedProfileIndex = min(selectedProfileIndex, profiles.count - 1)
        onChange?(profiles)
        tableView.reloadData()
    }

    @objc private func toggleEnabled(_ sender: NSButton) {
        let row = sender.tag
        guard controls.indices.contains(row) else { return }
        setEnabled(sender.state == .on, controlIndex: row)
    }

    // MARK: - NSTableViewDataSource

    func numberOfRows(in tableView: NSTableView) -> Int {
        controls.count
    }

    func tableView(_ tableView: NSTableView,
                   pasteboardWriterForRow row: Int) -> NSPasteboardWriting? {
        let item = NSPasteboardItem()
        item.setString(String(row), forType: ConfigWindowController.rowType)
        return item
    }

    func tableView(_ tableView: NSTableView,
                   validateDrop info: NSDraggingInfo,
                   proposedRow row: Int,
                   proposedDropOperation dropOperation: NSTableView.DropOperation) -> NSDragOperation {
        // Solo riordino: drop "tra" le righe.
        return dropOperation == .above ? .move : []
    }

    func tableView(_ tableView: NSTableView,
                   acceptDrop info: NSDraggingInfo,
                   row: Int,
                   dropOperation: NSTableView.DropOperation) -> Bool {
        guard let data = info.draggingPasteboard
                .pasteboardItems?.first?.string(forType: ConfigWindowController.rowType),
              let from = Int(data) else { return false }
        // L'ordine dell'array `controls` È l'ordine sulla Touch Bar: spostare la
        // riga = riordinare i tasti. Nient'altro da fare.
        moveControl(from: from, to: row)
        tableView.reloadData()
        return true
    }

    // MARK: - NSTableViewDelegate (view-based)

    func tableView(_ tableView: NSTableView,
                   viewFor tableColumn: NSTableColumn?,
                   row: Int) -> NSView? {
        let spec = controls[row]

        if tableColumn?.identifier.rawValue == "enabled" {
            let checkbox = NSButton(checkboxWithTitle: "", target: self,
                                    action: #selector(toggleEnabled(_:)))
            checkbox.state = spec.enabled ? .on : .off
            checkbox.tag = row
            return checkbox
        }

        if tableColumn?.identifier.rawValue == "params" {
            // Solo i controlli con parametri configurabili mostrano "Modifica…".
            guard !ConfigWindowController.paramFields(for: spec.id).isEmpty else {
                return NSView()
            }
            let button = NSButton(title: "Modifica…", target: self, action: #selector(editParams(_:)))
            button.bezelStyle = .rounded
            button.controlSize = .small
            button.font = NSFont.systemFont(ofSize: 11)
            button.tag = row
            return button
        }

        // Colonna etichetta: icona (se presente) + testo.
        let cell = NSTableCellView()
        let text = NSTextField(labelWithString: spec.label)
        text.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(text)

        var leading = cell.leadingAnchor
        var leadingConstant: CGFloat = 4
        if let symbol = spec.symbolName,
           let img = NSImage(systemSymbolName: symbol, accessibilityDescription: spec.label) {
            let iconView = NSImageView(image: img)
            iconView.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(iconView)
            NSLayoutConstraint.activate([
                iconView.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
                iconView.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                iconView.widthAnchor.constraint(equalToConstant: 18),
            ])
            leading = iconView.trailingAnchor
            leadingConstant = 8
        }
        NSLayoutConstraint.activate([
            text.leadingAnchor.constraint(equalTo: leading, constant: leadingConstant),
            text.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            text.trailingAnchor.constraint(lessThanOrEqualTo: cell.trailingAnchor, constant: -4),
        ])
        return cell
    }

    // MARK: - Mutazioni modello

    /// Sposta un controllo da una posizione all'altra nel profilo selezionato.
    func moveControl(from: Int, to: Int) {
        var list = controls
        guard list.indices.contains(from) else { return }
        let item = list.remove(at: from)
        list.insert(item, at: to > from ? to - 1 : to)
        controls = list
        persist()
    }

    /// Abilita/disabilita un controllo.
    func setEnabled(_ enabled: Bool, controlIndex: Int) {
        profiles[selectedProfileIndex].controls[controlIndex].enabled = enabled
        persist()
    }

    private func persist() {
        store.save(profiles)
        onChange?(profiles)
    }

    // MARK: - Parametri delle funzioni

    /// Campi configurabili per ciascun controllo. Vuoto = niente "Modifica…".
    /// I campi a scelta (`.choice`) evitano all'utente di scrivere codici: per
    /// la data, ad esempio, propone esempi già pronti invece del pattern grezzo.
    static func paramFields(for id: String) -> [ParamField] {
        switch id {
        case "desktop.clock":
            return [ParamField(key: "format", label: "Formato data e ora",
                               control: .choice(options: clockPresets()))]
        case "desktop.weather":
            return [
                ParamField(key: "source", label: "Sorgente",
                           control: .choice(options: [("Posizione attuale", "auto"),
                                                      ("Città fissa (sotto)", "city")])),
                ParamField(key: "city", label: "Città (se fissa)",
                           control: .text(placeholder: "Roma"))
            ]
        case "desktop.pomodoro":
            return [ParamField(key: "work", label: "Minuti di lavoro", control: .text(placeholder: "25")),
                    ParamField(key: "break", label: "Minuti di pausa", control: .text(placeholder: "5"))]
        case "desktop.crypto":
            return [ParamField(key: "coins", label: "Monete (id CoinGecko, separate da virgola)",
                               control: .text(placeholder: "bitcoin,ethereum")),
                    ParamField(key: "currency", label: "Valuta",
                               control: .choice(options: [("Euro €", "eur"), ("Dollaro $", "usd"), ("Sterlina £", "gbp")]))]
        case "desktop.stocks":
            return [ParamField(key: "symbols", label: "Ticker Yahoo Finance (separati da virgola)",
                               control: .text(placeholder: "AAPL,TSLA,ENI.MI"))]
        case "desktop.stats":
            return [ParamField(key: "ip", label: "Mostra IP locale",
                               control: .choice(options: [("No", "0"), ("Sì", "1")]))]
        case "desktop.scroll":
            return [ParamField(key: "pageSize", label: "Elementi per pagina", control: .text(placeholder: "5"))]
        default:
            return []
        }
    }

    /// Esempi di formato data/ora pronti all'uso: l'etichetta mostra come appare
    /// DAVVERO (resa sulla data odierna), il valore è il pattern sottostante.
    static func clockPresets() -> [(label: String, value: String)] {
        let patterns = ["EEE d  HH:mm", "d MMM  HH:mm", "dd/MM  HH:mm",
                        "HH:mm", "HH:mm:ss", "EEEE d MMMM", "h:mm a"]
        let formatter = DateFormatter()
        formatter.locale = .current
        return patterns.map { pattern in
            formatter.dateFormat = pattern
            return (formatter.string(from: Date()), pattern)
        }
    }

    /// Apre un foglio modale con un campo (testo o menu a tendina) per ogni parametro.
    @objc private func editParams(_ sender: NSButton) {
        let row = sender.tag
        guard controls.indices.contains(row) else { return }
        let spec = controls[row]
        let fields = ConfigWindowController.paramFields(for: spec.id)
        guard !fields.isEmpty else { return }

        let alert = NSAlert()
        alert.messageText = "Parametri — \(spec.label)"
        alert.addButton(withTitle: "Salva")
        alert.addButton(withTitle: "Annulla")

        let rowHeight: CGFloat = 50
        let width: CGFloat = 330
        let container = NSView(frame: NSRect(x: 0, y: 0, width: width,
                                             height: rowHeight * CGFloat(fields.count)))
        // Per ogni campo teniamo una closure che ne restituisce il valore scelto.
        var getters: [(key: String, value: () -> String)] = []

        for (index, field) in fields.enumerated() {
            let y = container.bounds.height - CGFloat(index + 1) * rowHeight
            let caption = NSTextField(labelWithString: field.label)
            caption.font = NSFont.systemFont(ofSize: 11)
            caption.textColor = .secondaryLabelColor
            caption.frame = NSRect(x: 0, y: y + 26, width: width, height: 16)
            container.addSubview(caption)

            let current = spec.params[field.key] ?? ""
            switch field.control {
            case .text(let placeholder):
                let editor = NSTextField(frame: NSRect(x: 0, y: y, width: width, height: 24))
                editor.stringValue = current
                editor.placeholderString = placeholder
                container.addSubview(editor)
                getters.append((field.key, { editor.stringValue.trimmingCharacters(in: .whitespacesAndNewlines) }))

            case .choice(let options):
                let popup = NSPopUpButton(frame: NSRect(x: 0, y: y, width: width, height: 26))
                var values: [String] = []
                for option in options { popup.addItem(withTitle: option.label); values.append(option.value) }
                // Valore corrente non tra le opzioni? Lo conserviamo in cima.
                if !current.isEmpty, !values.contains(current) {
                    popup.insertItem(withTitle: "Attuale: \(current)", at: 0)
                    values.insert(current, at: 0)
                }
                if let idx = values.firstIndex(of: current), !current.isEmpty {
                    popup.selectItem(at: idx)
                }
                container.addSubview(popup)
                getters.append((field.key, {
                    let i = popup.indexOfSelectedItem
                    return (i >= 0 && i < values.count) ? values[i] : ""
                }))
            }
        }
        alert.accessoryView = container

        guard alert.runModal() == .alertFirstButtonReturn else { return }
        for getter in getters {
            let value = getter.value()
            if value.isEmpty {
                profiles[selectedProfileIndex].controls[row].params.removeValue(forKey: getter.key)
            } else {
                profiles[selectedProfileIndex].controls[row].params[getter.key] = value
            }
        }
        persist()
        tableView.reloadData()
    }
}

// MARK: - Descrizione dei parametri editabili

/// Come va mostrato un parametro nell'editor: campo di testo o menu a tendina.
enum ParamControl {
    case text(placeholder: String)
    case choice(options: [(label: String, value: String)])
}

struct ParamField {
    let key: String
    let label: String
    let control: ParamControl
}
