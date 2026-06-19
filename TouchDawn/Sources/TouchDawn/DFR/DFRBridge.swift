import AppKit

/// Wrapper sulle API private/SPI della Touch Bar per mostrare una barra di
/// sistema (visibile anche quando in primo piano c'è un'app di terzi).
///
/// ⚠️ Modulo "fuori standard". Le funzioni sono risolte a runtime via ObjC
/// runtime / dlsym: se non esistono su questa versione di macOS l'app degrada
/// (nessuna barra) senza crashare.
///
/// REGOLA D'ORO anti-accumulo: esiste AL MASSIMO una barra presentata alla volta.
/// `present` rimuove sempre la precedente; `dismiss` la chiude del tutto passando
/// l'ISTANZA della NSTouchBar (non l'identifier) a `dismissSystemModalTouchBar:`.
final class DFRBridge {

    /// Identifier dell'item di sistema sotto cui presentiamo la barra TouchDawn.
    static let systemItemIdentifier = NSTouchBarItem.Identifier("com.touchdawn.systemStrip")

    /// Tipo C di `DFRElementSetControlStripPresenceForIdentifier(NSString*, BOOL)`.
    private typealias SetPresenceFn = @convention(c) (NSString, ObjCBool) -> Void
    /// Tipo C di `DFRSystemModalShowsCloseBoxWhenFrontMost(BOOL)`.
    private typealias ShowCloseBoxFn = @convention(c) (ObjCBool) -> Void

    private let setPresence: SetPresenceFn?
    private let showCloseBox: ShowCloseBoxFn?

    /// La barra attualmente presentata, o nil. Serve per chiuderla con l'istanza
    /// corretta e per garantire l'unicità.
    private var presentedBar: NSTouchBar?

    init() {
        let handle = dlopen(
            "/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation",
            RTLD_NOW
        )
        func sym<T>(_ name: String, as type: T.Type) -> T? {
            guard let handle = handle, let p = dlsym(handle, name) else { return nil }
            return unsafeBitCast(p, to: T.self)
        }
        self.setPresence = sym("DFRElementSetControlStripPresenceForIdentifier", as: SetPresenceFn.self)
        self.showCloseBox = sym("DFRSystemModalShowsCloseBoxWhenFrontMost", as: ShowCloseBoxFn.self)
    }

    /// Presenta la NSTouchBar fornita come barra di sistema, SOSTITUENDO
    /// l'eventuale precedente. Mai impilare.
    ///
    /// `showsCloseBox` decide se mostrare la "X" di chiusura quando la barra è in
    /// primo piano. Il flag DFR è globale, quindi va (ri)impostato a ogni
    /// presentazione: la Scrivania la presenta a `false` (barra non chiudibile a
    /// mano), gli altri profili a `true`.
    func present(_ touchBar: NSTouchBar, showsCloseBox: Bool = false) {
        dismiss()  // rimuove sempre la barra precedente (se c'è)
        showCloseBox?(ObjCBool(showsCloseBox))

        let sel = NSSelectorFromString("presentSystemModalTouchBar:systemTrayItemIdentifier:")
        guard NSTouchBar.responds(to: sel),
              let method = class_getClassMethod(NSTouchBar.self, sel) else {
            NSLog("[TouchDawn] presentSystemModalTouchBar non disponibile su questa versione di macOS.")
            return
        }
        typealias PresentFn = @convention(c)
            (AnyObject, Selector, NSTouchBar, NSTouchBarItem.Identifier) -> Void
        let fn = unsafeBitCast(method_getImplementation(method), to: PresentFn.self)
        fn(NSTouchBar.self, sel, touchBar, DFRBridge.systemItemIdentifier)
        presentedBar = touchBar
    }

    /// Rimuove completamente la barra di sistema, se presentata.
    /// `dismissSystemModalTouchBar:` vuole l'ISTANZA della barra, non l'identifier.
    func dismiss() {
        guard let bar = presentedBar else { return }
        presentedBar = nil

        let sel = NSSelectorFromString("dismissSystemModalTouchBar:")
        guard NSTouchBar.responds(to: sel),
              let method = class_getClassMethod(NSTouchBar.self, sel) else { return }
        typealias DismissFn = @convention(c) (AnyObject, Selector, NSTouchBar) -> Void
        let fn = unsafeBitCast(method_getImplementation(method), to: DismissFn.self)
        fn(NSTouchBar.self, sel, bar)
    }
}
