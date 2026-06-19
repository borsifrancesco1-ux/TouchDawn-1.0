import Foundation
import CoreGraphics

/// Descrizione type-safe di una combinazione di tasti, indipendente dal layout.
/// `ActionRunner` la converte in CGEvent usando il keycode virtuale.
struct Keystroke: Codable, Equatable {
    let key: Key
    let modifiers: [Modifier]

    enum Modifier: String, Codable {
        case command, shift, option, control

        var cgFlag: CGEventFlags {
            switch self {
            case .command: return .maskCommand
            case .shift:   return .maskShift
            case .option:  return .maskAlternate
            case .control: return .maskControl
            }
        }
    }

    /// Sottoinsieme di tasti usati dai profili. Ampliare se servono altri.
    /// I rawValue sono i virtual keycode macOS (Carbon kVK_*).
    enum Key: UInt16, Codable {
        case a = 0
        case b = 11
        case c = 8
        case f = 3
        case h = 4
        case i = 34
        case k = 40
        case o = 31
        case p = 35
        case s = 1
        case t = 17
        case u = 32
        case z = 6
        case return_ = 36
        case rightArrow = 124
        case leftBracket = 33
        case rightBracket = 30
        // TODO: aggiungere altri tasti se i profili futuri li richiedono.

        /// Carattere da FORZARE nell'evento (keyboardSetUnicodeString) per essere
        /// indipendenti dal layout. Serve solo dove il keycode US non produce il
        /// carattere voluto su altre tastiere: i tasti parentesi `[` `]` (su IT
        /// richiederebbero Option, e ⌘[ diventerebbe ⌘+ = zoom). Le lettere col
        /// keycode grezzo + modificatori funzionano già su ogni layout, quindi
        /// qui restituiscono nil e non vengono forzate.
        var character: Character? {
            switch self {
            case .leftBracket:  return "["
            case .rightBracket: return "]"
            default:            return nil
            }
        }
    }
}
