import AppKit

/// Costruisce e aggiorna gli NSTouchBarItem a partire dal profilo attivo,
/// rispettando l'ordine salvato. Inoltra le azioni all'ActionRunner, gestisce
/// gli item "vivi" (LiveCoordinator), la mascotte e le sotto-barre (colori, gruppi).
final class TouchBarController: NSObject, NSTouchBarDelegate {

    private let runner: ActionRunner
    private let dfr: DFRBridge

    /// Gestore degli item che si aggiornano da soli (ora, meteo, stats…).
    private let live = LiveCoordinator()
    /// Mascotte corrente (creata pigramente quando la barra Scrivania appare).
    private weak var mascot: MascotView?
    /// True quando il profilo attivo è "vivo" (ha item live/mascotte): in tal
    /// caso timer e animazioni girano.
    private var desktopRunning = false

    private var activeProfile: Profile?
    private var allProfiles: [Profile] = []

    /// Pagina corrente della barra Scrivania quando è attivo il tasto "Scorri ›".
    private var desktopPage = 0

    /// Una NSTouchBar precostruita per profilo: ripresentarla è istantaneo.
    private var barsByProfile: [String: NSTouchBar] = [:]

    /// Contesto del controllo colore che ha aperto la sotto-barra colori.
    private var colorContext: (controlID: String, isHighlight: Bool)?

    // Prefissi/identifier delle sotto-barre.
    private static let colorBackID = NSTouchBarItem.Identifier("colorbar.back")
    private static let colorPrefix = "colorbar.color."
    private static let groupBackID = NSTouchBarItem.Identifier("group.back")
    /// Unico item-contenitore scorrevole che ospita tutta la barra Scrivania.
    private static let desktopScrollID = NSTouchBarItem.Identifier("desktop.scrollcontainer")

    init(runner: ActionRunner, dfr: DFRBridge) {
        self.runner = runner
        self.dfr = dfr
    }

    /// Imposta i profili e (ri)costruisce la cache delle barre. Da chiamare anche
    /// dopo una modifica in configurazione: in tal caso ripresenta il profilo
    /// attivo così le modifiche (ordine, on/off, parametri) si vedono subito.
    func setProfiles(_ profiles: [Profile]) {
        self.allProfiles = profiles
        desktopPage = 0
        rebuildCache()
        if let active = activeProfile,
           let fresh = profiles.first(where: { $0.id == active.id }) {
            activate(fresh)
        }
    }

    private func rebuildCache() {
        // Le barre vengono ricreate da zero: scarta gli item vivi e la mascotte
        // precedenti (i loro bottoni non esistono più).
        live.clear()
        mascot?.stopAnimating()
        mascot = nil
        desktopRunning = false

        barsByProfile.removeAll()
        for profile in allProfiles {
            let bar = NSTouchBar()
            bar.delegate = self
            bar.defaultItemIdentifiers = profile.controls
                .filter { $0.enabled }
                .map { NSTouchBarItem.Identifier($0.id) }
            barsByProfile[profile.id] = bar
        }
    }

    /// Cambia il profilo attivo. Nil = app non target → rimuove la barra.
    func activate(_ profile: Profile?) {
        self.activeProfile = profile
        colorContext = nil
        guard let profile = profile else {
            setDesktopRunning(false)
            dfr.dismiss()
            return
        }
        // "Vivo" se contiene item che si aggiornano o la mascotte.
        let isLive = profile.controls.contains { $0.kind == .liveLabel || $0.kind == .mascot }
        setDesktopRunning(isLive)
        presentProfileBar(profile)
    }

    /// Avvia/ferma timer degli item vivi e animazione mascotte.
    private func setDesktopRunning(_ run: Bool) {
        desktopRunning = run
        live.setActive(run)
        if run { mascot?.startAnimating() } else { mascot?.stopAnimating() }
    }

    private func presentProfileBar(_ profile: Profile) {
        // La Scrivania può paginare (tasto "Scorri ›"), quindi la sua barra va
        // ricostruita in base alla pagina corrente invece di usare la cache.
        if profile.id == "desktop" {
            dfr.present(buildDesktopBar(profile), showsCloseBox: profile.showsCloseBox)
        } else if let bar = barsByProfile[profile.id] {
            dfr.present(bar, showsCloseBox: profile.showsCloseBox)
        }
    }

    /// La barra Scrivania è un UNICO item che contiene un NSScrollView
    /// orizzontale con tutti i controlli: si scorre col dito (drag), così non
    /// importa quante funzioni attivi — quelle in più stanno "oltre il bordo".
    private func buildDesktopBar(_ profile: Profile) -> NSTouchBar {
        let bar = NSTouchBar()
        bar.delegate = self
        bar.defaultItemIdentifiers = [TouchBarController.desktopScrollID]
        return bar
    }

    /// Costruisce il contenitore scorrevole con le view di tutti i controlli
    /// abilitati del profilo Scrivania, nell'ordine salvato.
    private func makeDesktopScrollItem() -> NSCustomTouchBarItem {
        let item = NSCustomTouchBarItem(identifier: TouchBarController.desktopScrollID)

        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 0, left: 6, bottom: 0, right: 12)
        stack.translatesAutoresizingMaskIntoConstraints = false

        if let profile = activeProfile {
            for spec in profile.controls where spec.enabled {
                if let view = desktopControlView(for: spec) {
                    stack.addArrangedSubview(view)
                }
            }
        }

        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasHorizontalScroller = false
        scrollView.hasVerticalScroller = false
        scrollView.horizontalScrollElasticity = .allowed
        scrollView.documentView = stack

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: scrollView.contentView.leadingAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentView.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentView.bottomAnchor),
            stack.heightAnchor.constraint(equalToConstant: 30),
        ])
        item.view = scrollView
        return item
    }

    /// Crea la view (bottone/mascotte) di un singolo controllo per il
    /// contenitore scorrevole, registrando gli item vivi e la mascotte.
    private func desktopControlView(for spec: ControlSpec) -> NSView? {
        switch spec.kind {
        case .mascot:
            let view = MascotView(frame: NSRect(x: 0, y: 0, width: 72, height: 30))
            mascot = view
            if desktopRunning { view.startAnimating() }
            return view

        case .liveLabel:
            let button = NSButton(title: spec.label, target: self, action: #selector(handleLiveTap(_:)))
            button.identifier = NSUserInterfaceItemIdentifier(spec.id)
            let liveItem = LiveItem.make(for: spec)
            liveItem?.button = button
            if let item = liveItem { live.register(item) }

            // Pomodoro: tasto quadrato "stop/azzera" accanto, nascosto quando è
            // a riposo, visibile quando il timer è in marcia o in pausa.
            if let pomodoro = liveItem as? PomodoroItem {
                let reset = NSButton(image: NSImage(systemSymbolName: "stop.fill",
                                                    accessibilityDescription: "Azzera timer") ?? NSImage(),
                                     target: self, action: #selector(handlePomodoroReset(_:)))
                reset.identifier = NSUserInterfaceItemIdentifier(spec.id)
                reset.isHidden = true
                pomodoro.resetButton = reset
                let container = NSStackView(views: [button, reset])
                container.orientation = .horizontal
                container.spacing = 4
                return container
            }
            return button

        case .group:
            return imageOrTitleButton(spec, action: #selector(openGroup(_:)))

        case .button, .cyclingButton:
            return imageOrTitleButton(spec, action: #selector(handleTap(_:)))

        default:
            return nil   // .scroll / popover non usati nella barra Scrivania
        }
    }

    private func imageOrTitleButton(_ spec: ControlSpec, action: Selector) -> NSButton {
        let button: NSButton
        if let symbol = spec.symbolName,
           let img = NSImage(systemSymbolName: symbol, accessibilityDescription: spec.label) {
            button = NSButton(image: img, target: self, action: action)
        } else {
            button = NSButton(title: spec.label, target: self, action: action)
        }
        button.identifier = NSUserInterfaceItemIdentifier(spec.id)
        return button
    }

    private func returnToActiveProfileBar() {
        if let active = activeProfile { presentProfileBar(active) }
    }

    // MARK: - NSTouchBarDelegate

    func touchBar(_ touchBar: NSTouchBar,
                  makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        let raw = identifier.rawValue

        // Contenitore scorrevole della barra Scrivania.
        if identifier == TouchBarController.desktopScrollID {
            return makeDesktopScrollItem()
        }

        // Pulsanti "indietro" delle sotto-barre.
        if identifier == TouchBarController.colorBackID {
            return iconButton(identifier, symbol: "chevron.left",
                              label: "Indietro", action: #selector(colorBackTapped))
        }
        if identifier == TouchBarController.groupBackID {
            return iconButton(identifier, symbol: "chevron.left",
                              label: "Indietro", action: #selector(groupBackTapped))
        }
        if raw.hasPrefix(TouchBarController.colorPrefix) {
            let slash = String(raw.dropFirst(TouchBarController.colorPrefix.count))
            return colorSwatchItem(identifier, slash: slash)
        }

        // Item normali del profilo (anche figli dei gruppi).
        guard let spec = lookupSpec(byID: raw) else { return nil }
        switch spec.kind {
        case .colorPopover:
            return colorTriggerItem(spec, identifier: identifier)
        case .liveLabel:
            return makeLiveItem(spec, identifier: identifier)
        case .group:
            return makeGroupButton(spec, identifier: identifier)
        case .mascot:
            return makeMascotItem(identifier)
        case .scroll:
            return makeScrollButton(spec, identifier: identifier)
        case .button, .cyclingButton, .listPopover, .expandingSearch:
            return makeButton(spec, identifier: identifier)
        }
    }

    // MARK: - Bottoni standard

    private func makeButton(_ spec: ControlSpec,
                            identifier: NSTouchBarItem.Identifier) -> NSCustomTouchBarItem {
        let item = NSCustomTouchBarItem(identifier: identifier)
        let button: NSButton
        if spec.id == "notion.repeatColor" {
            button = NSButton(image: ColorHistoryIcon.image(), target: self, action: #selector(handleTap(_:)))
        } else if let symbol = spec.symbolName,
                  let img = NSImage(systemSymbolName: symbol, accessibilityDescription: spec.label) {
            button = NSButton(image: img, target: self, action: #selector(handleTap(_:)))
        } else {
            button = NSButton(title: spec.label, target: self, action: #selector(handleTap(_:)))
        }
        button.identifier = NSUserInterfaceItemIdentifier(spec.id)
        item.view = button
        return item
    }

    @objc private func handleTap(_ sender: NSButton) {
        guard let controlID = sender.identifier?.rawValue,
              let spec = lookupSpec(byID: controlID),
              let action = spec.action else { return }
        runner.run(action, controlID: controlID)
    }

    // MARK: - Item vivi

    private func makeLiveItem(_ spec: ControlSpec,
                              identifier: NSTouchBarItem.Identifier) -> NSCustomTouchBarItem {
        let item = NSCustomTouchBarItem(identifier: identifier)
        let button = NSButton(title: spec.label, target: self, action: #selector(handleLiveTap(_:)))
        button.identifier = NSUserInterfaceItemIdentifier(spec.id)
        item.view = button

        if let liveItem = LiveItem.make(for: spec) {
            liveItem.button = button
            live.register(liveItem)   // se la barra è già attiva, parte subito
        }
        return item
    }

    @objc private func handleLiveTap(_ sender: NSButton) {
        guard let id = sender.identifier?.rawValue else { return }
        live.tap(id: id)
    }

    @objc private func handlePomodoroReset(_ sender: NSButton) {
        guard let id = sender.identifier?.rawValue else { return }
        live.reset(id: id)
    }

    // MARK: - Mascotte

    private func makeMascotItem(_ identifier: NSTouchBarItem.Identifier) -> NSCustomTouchBarItem {
        let item = NSCustomTouchBarItem(identifier: identifier)
        let view = MascotView(frame: NSRect(x: 0, y: 0, width: 72, height: 30))
        item.view = view
        mascot = view
        if desktopRunning { view.startAnimating() }
        return item
    }

    // MARK: - Scorrimento (paginazione barra Scrivania)

    private func makeScrollButton(_ spec: ControlSpec,
                                  identifier: NSTouchBarItem.Identifier) -> NSCustomTouchBarItem {
        let item = NSCustomTouchBarItem(identifier: identifier)
        let button: NSButton
        if let symbol = spec.symbolName,
           let img = NSImage(systemSymbolName: symbol, accessibilityDescription: spec.label) {
            button = NSButton(image: img, target: self, action: #selector(scrollTapped))
        } else {
            button = NSButton(title: spec.label, target: self, action: #selector(scrollTapped))
        }
        button.identifier = NSUserInterfaceItemIdentifier(spec.id)
        item.view = button
        return item
    }

    @objc private func scrollTapped() {
        desktopPage += 1
        if let active = activeProfile { presentProfileBar(active) }
    }

    // MARK: - Gruppi (sotto-barra generica)

    private func makeGroupButton(_ spec: ControlSpec,
                                 identifier: NSTouchBarItem.Identifier) -> NSCustomTouchBarItem {
        let item = NSCustomTouchBarItem(identifier: identifier)
        let button: NSButton
        if let symbol = spec.symbolName,
           let img = NSImage(systemSymbolName: symbol, accessibilityDescription: spec.label) {
            button = NSButton(image: img, target: self, action: #selector(openGroup(_:)))
        } else {
            button = NSButton(title: spec.label, target: self, action: #selector(openGroup(_:)))
        }
        button.identifier = NSUserInterfaceItemIdentifier(spec.id)
        item.view = button
        return item
    }

    @objc private func openGroup(_ sender: NSButton) {
        guard let id = sender.identifier?.rawValue,
              let spec = lookupSpec(byID: id),
              let children = spec.children else { return }
        let bar = NSTouchBar()
        bar.delegate = self
        bar.defaultItemIdentifiers =
            [TouchBarController.groupBackID]
            + children.filter { $0.enabled }.map { NSTouchBarItem.Identifier($0.id) }
        dfr.present(bar)  // sotto-barra transitoria: senza X
    }

    @objc private func groupBackTapped() {
        returnToActiveProfileBar()
    }

    // MARK: - Colori (sotto-barra)

    /// Il bottone tavolozza/evidenziatore: al tap apre la sotto-barra colori.
    private func colorTriggerItem(_ spec: ControlSpec,
                                  identifier: NSTouchBarItem.Identifier) -> NSCustomTouchBarItem {
        let item = NSCustomTouchBarItem(identifier: identifier)
        let button: NSButton
        if let symbol = spec.symbolName,
           let img = NSImage(systemSymbolName: symbol, accessibilityDescription: spec.label) {
            button = NSButton(image: img, target: self, action: #selector(openColors(_:)))
        } else {
            button = NSButton(title: spec.label, target: self, action: #selector(openColors(_:)))
        }
        button.identifier = NSUserInterfaceItemIdentifier(spec.id)
        item.view = button
        return item
    }

    @objc private func openColors(_ sender: NSButton) {
        guard let controlID = sender.identifier?.rawValue else { return }
        colorContext = (controlID: controlID, isHighlight: controlID.contains("highlight"))

        let bar = NSTouchBar()
        bar.delegate = self
        bar.defaultItemIdentifiers =
            [TouchBarController.colorBackID]
            + NotionColors.base.map { NSTouchBarItem.Identifier(TouchBarController.colorPrefix + $0.slash) }
        dfr.present(bar)
    }

    private func colorSwatchItem(_ identifier: NSTouchBarItem.Identifier,
                                 slash: String) -> NSCustomTouchBarItem {
        let item = NSCustomTouchBarItem(identifier: identifier)
        let button = NSButton(title: NotionColors.name(forSlash: slash),
                              target: self, action: #selector(pickColor(_:)))
        button.identifier = NSUserInterfaceItemIdentifier(slash)
        if let color = NotionColors.swatch[slash] { button.bezelColor = color }
        item.view = button
        return item
    }

    @objc private func pickColor(_ sender: NSButton) {
        guard let slash = sender.identifier?.rawValue,
              let ctx = colorContext else { return }
        let command = ctx.isHighlight ? "\(slash) background" : slash
        runner.run(.applyNotionColor(slashCommand: command), controlID: ctx.controlID)
        returnToActiveProfileBar()
    }

    @objc private func colorBackTapped() {
        returnToActiveProfileBar()
    }

    private func iconButton(_ identifier: NSTouchBarItem.Identifier,
                            symbol: String, label: String,
                            action: Selector) -> NSCustomTouchBarItem {
        let item = NSCustomTouchBarItem(identifier: identifier)
        let button: NSButton
        if let img = NSImage(systemSymbolName: symbol, accessibilityDescription: label) {
            button = NSButton(image: img, target: self, action: action)
        } else {
            button = NSButton(title: label, target: self, action: action)
        }
        item.view = button
        return item
    }

    // MARK: - Lookup

    /// Cerca uno spec per id tra TUTTI i profili, anche dentro i figli dei gruppi.
    private func lookupSpec(byID id: String) -> ControlSpec? {
        for p in allProfiles {
            if let s = findSpec(id, in: p.controls) { return s }
        }
        return nil
    }

    private func findSpec(_ id: String, in list: [ControlSpec]) -> ControlSpec? {
        for s in list {
            if s.id == id { return s }
            if let kids = s.children, let found = findSpec(id, in: kids) { return found }
        }
        return nil
    }
}
