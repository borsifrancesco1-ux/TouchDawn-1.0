import AppKit

/// Tavolozza colori di Notion. Non è più un popover (`NSPopoverTouchBarItem` non
/// si apre dentro la barra di sistema DFR): i colori vengono mostrati dal
/// `TouchBarController` come una SOTTO-BARRA che sostituisce temporaneamente
/// quella del profilo.
enum NotionColors {

    /// Colori base (testo). Per l'evidenziatore si aggiunge " background".
    static let base: [(name: String, slash: String)] = [
        ("Default", "/default"),
        ("Grigio", "/gray"),
        ("Marrone", "/brown"),
        ("Arancione", "/orange"),
        ("Giallo", "/yellow"),
        ("Verde", "/green"),
        ("Blu", "/blue"),
        ("Viola", "/purple"),
        ("Rosa", "/pink"),
        ("Rosso", "/red"),
    ]

    private static func rgb(_ r: Int, _ g: Int, _ b: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(r)/255, green: CGFloat(g)/255, blue: CGFloat(b)/255, alpha: 1)
    }

    /// Colore di anteprima per il bezel del bottone sulla Touch Bar.
    /// Toni della palette testo di Notion (attenuati), non i system color.
    static let swatch: [String: NSColor] = [
        "/default": rgb(120, 119, 116),
        "/gray":    rgb(155, 154, 151),
        "/brown":   rgb(162, 119, 99),
        "/orange":  rgb(217, 115, 13),
        "/yellow":  rgb(203, 145, 47),
        "/green":   rgb(68, 131, 97),
        "/blue":    rgb(51, 126, 169),
        "/purple":  rgb(144, 101, 176),
        "/pink":    rgb(193, 76, 138),
        "/red":     rgb(212, 76, 71),
    ]

    static func name(forSlash slash: String) -> String {
        base.first { $0.slash == slash }?.name ?? slash
    }
}

/// Icona per il tasto "Ripeti colore": una tavolozza con un piccolo orologio
/// della cronologia in basso a destra, a suggerire "riapplica l'ultimo colore".
enum ColorHistoryIcon {
    static func image() -> NSImage {
        let size = NSSize(width: 28, height: 22)
        let image = NSImage(size: size)
        image.lockFocus()

        let paletteCfg = NSImage.SymbolConfiguration(pointSize: 16, weight: .regular)
        if let palette = NSImage(systemSymbolName: "paintpalette", accessibilityDescription: "Ripeti colore")?
            .withSymbolConfiguration(paletteCfg) {
            palette.draw(in: NSRect(x: 0, y: 2, width: 19, height: 19))
        }

        let clockCfg = NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
        if let clock = NSImage(systemSymbolName: "clock.arrow.circlepath", accessibilityDescription: nil)?
            .withSymbolConfiguration(clockCfg) {
            clock.draw(in: NSRect(x: 16, y: 0, width: 12, height: 12))
        }

        image.unlockFocus()
        image.isTemplate = true
        return image
    }
}
