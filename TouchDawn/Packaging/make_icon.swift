import AppKit

// Genera le PNG dell'iconset di TouchDawn: cerchio nero con una "T" maiuscola
// bianco perla al centro. Uso: swift make_icon.swift <cartella_iconset_output>

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "TouchDawn.iconset"
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

let pearl = NSColor(calibratedRed: 0.96, green: 0.95, blue: 0.91, alpha: 1.0) // bianco perla

func render(size: Int) -> Data? {
    let dim = CGFloat(size)
    let image = NSImage(size: NSSize(width: dim, height: dim))
    image.lockFocus()
    guard let ctx = NSGraphicsContext.current?.cgContext else { image.unlockFocus(); return nil }

    // Sfondo trasparente; cerchio nero con un piccolo margine.
    ctx.clear(CGRect(x: 0, y: 0, width: dim, height: dim))
    let margin = dim * 0.04
    let circle = CGRect(x: margin, y: margin, width: dim - 2*margin, height: dim - 2*margin)
    ctx.setFillColor(NSColor.black.cgColor)
    ctx.fillEllipse(in: circle)

    // "T" maiuscola, bold, centrata.
    let fontSize = dim * 0.6
    let font = NSFont.systemFont(ofSize: fontSize, weight: .bold)
    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: pearl]
    let str = NSAttributedString(string: "T", attributes: attrs)
    let textSize = str.size()
    // Leggero alzamento ottico per centrare meglio la lettera nel cerchio.
    let rect = CGRect(
        x: (dim - textSize.width) / 2,
        y: (dim - textSize.height) / 2 - dim * 0.01,
        width: textSize.width,
        height: textSize.height
    )
    str.draw(in: rect)

    image.unlockFocus()

    guard let tiff = image.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let png = rep.representation(using: .png, properties: [:]) else { return nil }
    return png
}

// Dimensioni richieste da un .iconset macOS.
let specs: [(name: String, size: Int)] = [
    ("icon_16x16",      16),
    ("icon_16x16@2x",   32),
    ("icon_32x32",      32),
    ("icon_32x32@2x",   64),
    ("icon_128x128",    128),
    ("icon_128x128@2x", 256),
    ("icon_256x256",    256),
    ("icon_256x256@2x", 512),
    ("icon_512x512",    512),
    ("icon_512x512@2x", 1024),
]

for spec in specs {
    guard let data = render(size: spec.size) else { continue }
    let path = "\(outDir)/\(spec.name).png"
    try? data.write(to: URL(fileURLWithPath: path))
}
print("Iconset generato in \(outDir)")
