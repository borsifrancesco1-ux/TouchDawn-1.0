import AppKit

/// Mascotte animata della barra Scrivania: una "T" maiuscola, corpo grigio
/// arrotondato e lucido, occhioni espressivi con sopracciglia e luce, gran
/// sorriso, braccia e gambe con scarpe da ginnastica.
///
/// Esegue azioni scelte a caso in sequenza (dorme con ZZZ, cammina avanti e
/// indietro, saluta, salta, si stira, fa la magia tirando fuori iconcine di app
/// da una bacchetta…), così sembra viva. Tutto è disegnato a Core Graphics in
/// `draw(_:)` a partire da parametri che la macchina a stati aggiorna a ~24 fps.
/// Tocca la mascotte per farla saltare di gioia.
final class MascotView: NSView {

    // MARK: Azioni

    private enum Act: CaseIterable {
        case sleep, walkForward, walkBack, lookAround, blink
        case wave, jump, stretch, idle, dizzy, magic
        case lookUp, lookDown, nod, shakeHead, dance, cheer, shrug
        case leanLeft, leanRight, yawn, think, surprised, wiggle, tiptoe

        var duration: TimeInterval {
            switch self {
            case .blink:       return 0.4
            case .surprised:   return 1.2
            case .jump:        return 1.4
            case .sleep:       return 4.0
            case .lookAround:  return 2.2
            case .wave:        return 1.8
            case .stretch:     return 1.8
            case .dizzy:       return 2.0
            case .magic:       return 2.4
            case .walkForward: return 2.4
            case .walkBack:    return 2.4
            case .idle:        return 2.6
            case .lookUp:      return 1.5
            case .lookDown:    return 1.5
            case .nod:         return 1.6
            case .shakeHead:   return 1.6
            case .dance:       return 2.6
            case .cheer:       return 1.8
            case .shrug:       return 1.6
            case .leanLeft:    return 1.6
            case .leanRight:   return 1.6
            case .yawn:        return 2.0
            case .think:       return 2.2
            case .wiggle:      return 1.6
            case .tiptoe:      return 2.2
            }
        }
    }

    // MARK: Stato animazione

    private var timer: Timer?
    private var current: Act = .idle
    private var elapsed: TimeInterval = 0
    private var phase: CGFloat = 0           // tempo continuo per gli effetti
    private let frameInterval: TimeInterval = 1.0 / 30.0

    // Parametri di disegno EFFETTIVI (usati da draw): seguono i target con un
    // piccolo smoothing, così i passaggi tra un'azione e l'altra sono morbidi e
    // la mascotte non "scatta" mai al centro.
    private var offsetX: CGFloat = 0
    private var offsetY: CGFloat = 0
    private var eyeOpen: CGFloat = 1
    private var pupilDX: CGFloat = 0
    private var pupilDY: CGFloat = 0
    private var browRaise: CGFloat = 0.4     // sopracciglia su/giù
    private var armL: CGFloat = 0.22
    private var armR: CGFloat = 0.22
    private var legSwing: CGFloat = 0
    private var bodyScaleY: CGFloat = 1
    private var tilt: CGFloat = 0
    private var zAlpha: CGFloat = 0
    private var mouthCurve: CGFloat = 0.45   // -1 imbronciato … +1 gran sorriso
    private var mouthOpen: CGFloat = 0       // 0 sorriso a linea … 1 bocca aperta
    private var wand: CGFloat = 0            // 0 niente … 1 bacchetta + scintille

    // Target verso cui i parametri "di posa" si avvicinano ogni frame (smoothing).
    private var tgtOffsetX: CGFloat = 0
    private var tgtOffsetY: CGFloat = 0
    private var tgtPupilDX: CGFloat = 0
    private var tgtPupilDY: CGFloat = 0
    private var tgtBrow: CGFloat = 0.4
    private var tgtArmL: CGFloat = 0.22
    private var tgtArmR: CGFloat = 0.22
    private var tgtBodyScaleY: CGFloat = 1
    private var tgtTilt: CGFloat = 0

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non supportato") }

    override var intrinsicContentSize: NSSize { NSSize(width: 72, height: 30) }
    // Niente vibrancy: vogliamo i colori esatti (corpo grigio, scarpe).
    override var allowsVibrancy: Bool { false }

    // MARK: Ciclo di vita

    func startAnimating() {
        guard timer == nil else { return }
        pick(.idle)
        let t = Timer(timeInterval: frameInterval, repeats: true) { [weak self] _ in
            self?.step()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stopAnimating() {
        timer?.invalidate()
        timer = nil
    }

    private func pick(_ act: Act) {
        current = act
        elapsed = 0
    }

    private func nextAction() {
        var next = Act.allCases.randomElement() ?? .idle
        if next == current { next = Act.allCases.randomElement() ?? .idle }
        pick(next)
    }

    private func step() {
        elapsed += frameInterval
        phase += frameInterval
        let t = min(1, elapsed / current.duration)
        updateParams(for: current, t: t)

        // Smoothing: i parametri di posa inseguono i target (no scatti).
        let k: CGFloat = 0.35
        offsetX     += (tgtOffsetX - offsetX) * k
        offsetY     += (tgtOffsetY - offsetY) * k
        pupilDX     += (tgtPupilDX - pupilDX) * k
        pupilDY     += (tgtPupilDY - pupilDY) * k
        browRaise   += (tgtBrow - browRaise) * k
        armL        += (tgtArmL - armL) * k
        armR        += (tgtArmR - armR) * k
        bodyScaleY  += (tgtBodyScaleY - bodyScaleY) * k
        tilt        += (tgtTilt - tilt) * k

        needsDisplay = true
        if elapsed >= current.duration { nextAction() }
    }

    /// Traduce (azione, progresso) nei parametri. I parametri di posa vanno nei
    /// `tgt*` (inseguiti con smoothing in `step`); gli altri sono diretti. Ogni
    /// azione torna a riposo a t=1 (inviluppo `e`), così le transizioni sono
    /// continue: niente più "scatto al centro".
    private func updateParams(for act: Act, t: CGFloat) {
        // Riposo.
        tgtOffsetX = 0; tgtOffsetY = 0; tgtPupilDX = 0; tgtPupilDY = 0; tgtBrow = 0.4
        tgtArmL = 0.22; tgtArmR = 0.22; tgtBodyScaleY = 1; tgtTilt = 0
        eyeOpen = 1; legSwing = 0; zAlpha = 0; mouthCurve = 0.45; mouthOpen = 0; wand = 0

        let twoPi = CGFloat.pi * 2
        let e = sin(t * .pi)            // 0→1→0: entra ed esce dolce, finisce a 0

        switch act {
        case .idle:
            tgtOffsetY = sin(t * twoPi) * 0.8
            tgtPupilDX = sin(t * twoPi) * 0.4

        case .sleep:
            let closed = t < 0.12 ? t / 0.12 : (t > 0.88 ? (1 - t) / 0.12 : 1)
            eyeOpen = 1 - closed
            tgtOffsetY = sin(t * twoPi) * 0.5
            mouthCurve = 0.45 - 0.35 * closed
            tgtBrow = 0.4 - 0.6 * closed
            zAlpha = closed

        case .blink:
            eyeOpen = 1 - e

        case .lookAround:
            tgtPupilDX = sin(t * twoPi) * 1.6
            tgtPupilDY = -abs(sin(t * twoPi * 2)) * 0.4
            tgtBrow = 0.4 + e * 0.3

        case .lookUp:
            tgtPupilDY = e * 0.9
            tgtBrow = 0.4 + e * 0.5

        case .lookDown:
            tgtPupilDY = -e * 0.9
            tgtBrow = 0.4 - e * 0.3

        case .nod:
            tgtOffsetY = -abs(sin(t * twoPi * 2)) * 1.6
            tgtPupilDY = -abs(sin(t * twoPi * 2)) * 0.3
            mouthCurve = 0.6

        case .shakeHead:
            tgtTilt = sin(t * twoPi * 3) * 0.07
            tgtPupilDX = sin(t * twoPi * 3) * 1.1
            mouthCurve = 0.3

        case .wave:
            tgtArmR = 0.22 + e * 1.1 + e * sin(t * twoPi * 8) * 0.3   // sventola la manina
            mouthCurve = 0.9; mouthOpen = e * 0.8
            tgtBrow = 0.4 + e * 0.4; eyeOpen = 0.95

        case .jump:
            let hop = abs(sin(t * .pi * 2))
            tgtOffsetY = hop * 3.2
            tgtArmL = 0.22 + hop * 0.9
            tgtArmR = 0.22 + hop * 0.9
            legSwing = hop * 0.6
            mouthCurve = 1.0; mouthOpen = hop
            tgtBrow = 0.4 + hop * 0.5; eyeOpen = 1 + hop * 0.1

        case .stretch:
            tgtBodyScaleY = 1 + e * 0.14
            tgtArmL = 0.22 + e * 1.3
            tgtArmR = 0.22 + e * 1.3
            tgtOffsetY = e * 0.6
            eyeOpen = 1 - e * 0.5; tgtBrow = 0.4 + e * 0.2

        case .dizzy:
            tgtTilt = sin(t * twoPi * 3) * 0.16
            tgtPupilDX = sin(t * twoPi * 4) * 1.4
            tgtPupilDY = e * cos(t * twoPi * 4) * 1.0
            mouthCurve = 0.45 - e * 0.75; tgtBrow = 0.4 - e * 0.9

        case .magic:
            tgtArmR = 0.22 + e * 1.25                 // alza la bacchetta
            wand = e                                  // scintille + iconcine
            mouthCurve = 1.0; mouthOpen = e * 0.7
            tgtBrow = 0.4 + e * 0.5
            tgtPupilDX = e * 0.4; tgtPupilDY = e * 0.4
            tgtOffsetY = sin(t * twoPi) * 0.5

        case .walkForward:
            tgtOffsetX = e * 7                        // va e torna (niente teleport)
            tgtOffsetY = abs(sin(t * twoPi * 4)) * 1.0
            legSwing = sin(t * twoPi * 4) * 0.5
            tgtArmL = 0.22 + sin(t * twoPi * 4) * 0.4
            tgtArmR = 0.22 - sin(t * twoPi * 4) * 0.4
            tgtPupilDX = e * 1.0

        case .walkBack:
            tgtOffsetX = -e * 7
            tgtOffsetY = abs(sin(t * twoPi * 4)) * 1.0
            legSwing = sin(t * twoPi * 4) * 0.5
            tgtArmL = 0.22 + sin(t * twoPi * 4) * 0.4
            tgtArmR = 0.22 - sin(t * twoPi * 4) * 0.4
            tgtPupilDX = -e * 1.0

        case .dance:
            tgtOffsetX = e * sin(t * twoPi * 4) * 4
            tgtTilt = e * sin(t * twoPi * 4) * 0.08
            tgtArmL = 0.22 + e * (0.6 + sin(t * twoPi * 4) * 0.4)
            tgtArmR = 0.22 + e * (0.6 - sin(t * twoPi * 4) * 0.4)
            mouthCurve = 0.9; mouthOpen = e * 0.5; tgtBrow = 0.4 + e * 0.3

        case .cheer:
            let hop = abs(sin(t * twoPi * 2))
            tgtArmL = 0.22 + e * 1.5
            tgtArmR = 0.22 + e * 1.5
            tgtOffsetY = hop * 2
            mouthCurve = 1.0; mouthOpen = e * 0.9
            tgtBrow = 0.4 + e * 0.5; eyeOpen = 1 + e * 0.1

        case .shrug:
            tgtArmL = 0.22 + e * 0.8
            tgtArmR = 0.22 + e * 0.8
            tgtBodyScaleY = 1 - e * 0.05
            tgtBrow = 0.4 + e * 0.3
            mouthCurve = 0.3

        case .leanLeft:
            tgtTilt = e * 0.13; tgtOffsetX = -e * 2; tgtPupilDX = -e * 1.0; mouthCurve = 0.5

        case .leanRight:
            tgtTilt = -e * 0.13; tgtOffsetX = e * 2; tgtPupilDX = e * 1.0; mouthCurve = 0.5

        case .yawn:
            mouthOpen = e * 1.0; eyeOpen = 1 - e * 0.7
            tgtBodyScaleY = 1 + e * 0.08; tgtBrow = 0.4 + e * 0.2

        case .think:
            tgtArmR = 0.22 + e * 0.7; tgtPupilDY = e * 0.7; tgtPupilDX = -e * 0.5
            tgtBrow = 0.4 + e * 0.3; mouthCurve = 0.25

        case .surprised:
            eyeOpen = 1 + e * 0.3; tgtBrow = 0.4 + e * 1.0
            tgtOffsetY = e * 2; mouthOpen = e * 0.8; mouthCurve = 0.5

        case .wiggle:
            tgtTilt = e * sin(t * twoPi * 5) * 0.06
            tgtOffsetX = e * sin(t * twoPi * 5) * 1.5
            mouthCurve = 0.6

        case .tiptoe:
            tgtOffsetY = e * 2; legSwing = e * 0.2
            tgtPupilDX = sin(t * twoPi) * 0.6
            mouthCurve = 0.3; tgtBrow = 0.4 + e * 0.4
        }
    }

    override func mouseDown(with event: NSEvent) {
        pick(.jump)
    }

    // MARK: Disegno

    override func draw(_ dirtyRect: NSRect) {
        guard NSGraphicsContext.current?.cgContext != nil else { return }

        let body = NSColor(white: 0.82, alpha: 1)
        let limb = NSColor(white: 0.74, alpha: 1)
        let dark = NSColor(white: 0.10, alpha: 1)
        let shoe = NSColor(white: 0.97, alpha: 1)
        let sole = NSColor(white: 0.55, alpha: 1)

        let cx = bounds.midX + offsetX
        let groundY: CGFloat = 2

        let ctx = NSGraphicsContext.current!.cgContext
        ctx.saveGState()
        ctx.translateBy(x: cx, y: groundY + offsetY)
        if tilt != 0 {
            ctx.translateBy(x: 0, y: 11)
            ctx.rotate(by: tilt)
            ctx.translateBy(x: 0, y: -11)
        }

        // Geometria.
        let hipY: CGFloat = 5
        let topBarY: CGFloat = (5 + 14) * bodyScaleY
        let barThick: CGFloat = 4.5
        let barHalf: CGFloat = 11.5
        let stemHalf: CGFloat = 4.8
        let shoulderY: CGFloat = topBarY - 2.5

        // --- Gambe + scarpe ---
        drawSneaker(hipX: -2.6, hipY: hipY, swing: legSwing, limb: limb, shoe: shoe, sole: sole, dark: dark)
        drawSneaker(hipX: 2.6, hipY: hipY, swing: -legSwing, limb: limb, shoe: shoe, sole: sole, dark: dark)

        // --- Corpo (stelo + trattino) grigio lucido, con volume 3D ---
        // Sagoma unica della T (stelo + trattino) per riempirla in un colpo solo.
        let bodyPath = NSBezierPath()
        bodyPath.append(NSBezierPath(roundedRect: NSRect(x: -stemHalf, y: hipY - 1,
                                                         width: stemHalf * 2, height: topBarY - hipY + 1),
                                     xRadius: 2.6, yRadius: 2.6))
        bodyPath.append(NSBezierPath(roundedRect: NSRect(x: -barHalf, y: topBarY,
                                                         width: barHalf * 2, height: barThick),
                                     xRadius: barThick / 2, yRadius: barThick / 2))

        // Bordo inferiore più scuro (silhouette spostata in giù) → senso di volume.
        ctx.saveGState()
        ctx.translateBy(x: 0, y: -0.8)
        NSColor(white: 0.5, alpha: 1).setFill()
        bodyPath.fill()
        ctx.restoreGState()

        // Riempimento a sfumatura verticale: più chiaro in alto, più scuro in basso.
        let bodyGradient = NSGradient(colors: [NSColor(white: 0.70, alpha: 1),
                                               NSColor(white: 0.93, alpha: 1)])!
        bodyGradient.draw(in: bodyPath, angle: 90)

        // Riflessi lucidi, ritagliati dentro la sagoma.
        ctx.saveGState()
        bodyPath.addClip()
        let sheen = NSGradient(colors: [NSColor(white: 1, alpha: 0.55),
                                        NSColor(white: 1, alpha: 0)])!
        sheen.draw(in: NSRect(x: -barHalf + 1.5, y: topBarY + barThick - 5,
                              width: 9, height: 7),
                   relativeCenterPosition: NSPoint(x: -0.2, y: 0.2))
        NSColor(white: 1, alpha: 0.22).setFill()
        NSBezierPath(roundedRect: NSRect(x: -stemHalf + 0.9, y: hipY + 1,
                                         width: 1.6, height: topBarY - hipY - 4),
                     xRadius: 0.8, yRadius: 0.8).fill()
        ctx.restoreGState()

        // --- Braccia ---
        drawArm(shoulderX: -stemHalf, shoulderY: shoulderY, angle: -armL, limb: limb)
        let handR = drawArm(shoulderX: stemHalf, shoulderY: shoulderY, angle: armR, limb: limb)

        // --- Bacchetta magica (azione magia) ---
        if wand > 0.01 {
            drawWand(from: handR, t: wand, dark: dark, body: body)
        }

        // --- Faccia ---
        let eyeY = topBarY - 6.5
        drawEyebrow(x: -2.3, y: eyeY + 4 + browRaise, raise: browRaise, dark: dark)
        drawEyebrow(x: 2.3, y: eyeY + 4 + browRaise, raise: browRaise, dark: dark)
        drawEye(x: -2.3, y: eyeY, open: eyeOpen, pupilDX: pupilDX, pupilDY: pupilDY, dark: dark, dizzy: current == .dizzy)
        drawEye(x: 2.3, y: eyeY, open: eyeOpen, pupilDX: pupilDX, pupilDY: pupilDY, dark: dark, dizzy: current == .dizzy)
        drawMouth(y: eyeY - 5, curve: mouthCurve, open: mouthOpen, dark: dark)

        // --- ZZZ del sonno ---
        if zAlpha > 0.01 {
            drawSleepZ(originX: barHalf - 1, originY: topBarY + 1, alpha: zAlpha, body: body)
        }

        ctx.restoreGState()
    }

    // MARK: Pezzi

    private func handPosition(shoulderX: CGFloat, shoulderY: CGFloat, angle: CGFloat) -> NSPoint {
        let length: CGFloat = 7.5
        let dir: CGFloat = shoulderX >= 0 ? 1 : -1
        return NSPoint(x: shoulderX + sin(angle) * length * dir,
                       y: shoulderY - cos(angle) * length)
    }

    @discardableResult
    private func drawArm(shoulderX: CGFloat, shoulderY: CGFloat, angle: CGFloat, limb: NSColor) -> NSPoint {
        let hand = handPosition(shoulderX: shoulderX, shoulderY: shoulderY, angle: angle)
        limb.setStroke()
        let arm = NSBezierPath()
        arm.lineWidth = 2.8
        arm.lineCapStyle = .round
        arm.move(to: NSPoint(x: shoulderX, y: shoulderY))
        arm.line(to: hand)
        arm.stroke()
        limb.setFill()
        NSBezierPath(ovalIn: NSRect(x: hand.x - 1.5, y: hand.y - 1.5, width: 3, height: 3)).fill()
        return hand
    }

    private func drawSneaker(hipX: CGFloat, hipY: CGFloat, swing: CGFloat,
                             limb: NSColor, shoe: NSColor, sole: NSColor, dark: NSColor) {
        let footX = hipX + swing * 4
        let footY: CGFloat = 2.4
        let dir: CGFloat = swing >= 0 ? 1 : -1
        // Gamba.
        limb.setStroke()
        let leg = NSBezierPath()
        leg.lineWidth = 3
        leg.lineCapStyle = .round
        leg.move(to: NSPoint(x: hipX, y: hipY))
        leg.line(to: NSPoint(x: footX, y: footY))
        leg.stroke()
        // Scarpa: corpo chiaro + suola + dettaglio laccio, rivolta nel verso del passo.
        let shoeRect = NSRect(x: footX - 2.6 + dir * 1.2, y: footY - 2.4, width: 6.4, height: 3.4)
        shoe.setFill()
        NSBezierPath(roundedRect: shoeRect, xRadius: 1.6, yRadius: 1.6).fill()
        sole.setFill()
        NSBezierPath(roundedRect: NSRect(x: shoeRect.minX, y: shoeRect.minY,
                                         width: shoeRect.width, height: 1.1),
                     xRadius: 0.6, yRadius: 0.6).fill()
        dark.setStroke()
        let lace = NSBezierPath()
        lace.lineWidth = 0.6
        lace.move(to: NSPoint(x: shoeRect.midX - dir * 0.6, y: shoeRect.maxY - 0.6))
        lace.line(to: NSPoint(x: shoeRect.midX + dir * 1.0, y: shoeRect.midY))
        lace.stroke()
    }

    private func drawEyebrow(x: CGFloat, y: CGFloat, raise: CGFloat, dark: NSColor) {
        guard eyeOpen > 0.2 else { return }
        dark.setStroke()
        let brow = NSBezierPath()
        brow.lineWidth = 1.1
        brow.lineCapStyle = .round
        // Arco con la gobba in su; più "raise" = più alto e arcuato (sorpresa).
        let lift = 0.6 + max(0, raise) * 0.8
        brow.move(to: NSPoint(x: x - 1.7, y: y))
        brow.curve(to: NSPoint(x: x + 1.7, y: y),
                   controlPoint1: NSPoint(x: x - 0.6, y: y + lift),
                   controlPoint2: NSPoint(x: x + 0.6, y: y + lift))
        brow.stroke()
    }

    private func drawEye(x: CGFloat, y: CGFloat, open: CGFloat,
                         pupilDX: CGFloat, pupilDY: CGFloat, dark: NSColor, dizzy: Bool) {
        let clampedOpen = max(0, min(1.2, open))
        if clampedOpen < 0.18 {
            dark.setStroke()
            let lid = NSBezierPath()
            lid.lineWidth = 1.4
            lid.lineCapStyle = .round
            lid.move(to: NSPoint(x: x - 2.1, y: y + 0.3))
            lid.curve(to: NSPoint(x: x + 2.1, y: y + 0.3),
                      controlPoint1: NSPoint(x: x - 0.7, y: y - 1.6),
                      controlPoint2: NSPoint(x: x + 0.7, y: y - 1.6))
            lid.stroke()
            return
        }
        if dizzy {
            dark.setStroke()
            let r1: CGFloat = 2.4
            NSBezierPath(ovalIn: NSRect(x: x - r1, y: y - r1, width: r1 * 2, height: r1 * 2)).stroke()
            NSColor.white.setFill()
            NSBezierPath(ovalIn: NSRect(x: x - 1.3, y: y - 1.3, width: 2.6, height: 2.6)).fill()
            dark.setFill()
            NSBezierPath(ovalIn: NSRect(x: x - 0.7 + pupilDX * 0.4, y: y - 0.7 + pupilDY * 0.4,
                                        width: 1.4, height: 1.4)).fill()
            return
        }
        // Occhio cartoon: sclera bianca + pupilla scura + luce.
        let scleraW: CGFloat = 3.4
        let scleraH: CGFloat = 3.6 * clampedOpen
        NSColor.white.setFill()
        let sclera = NSBezierPath(ovalIn: NSRect(x: x - scleraW / 2, y: y - scleraH / 2,
                                                 width: scleraW, height: scleraH))
        sclera.fill()
        dark.setStroke()
        sclera.lineWidth = 0.5
        sclera.stroke()

        let px = x + max(-1.0, min(1.0, pupilDX))
        let py = y + max(-0.9, min(0.9, pupilDY))
        let pupilW: CGFloat = 2.0
        let pupilH: CGFloat = 2.4 * clampedOpen
        dark.setFill()
        NSBezierPath(ovalIn: NSRect(x: px - pupilW / 2, y: py - pupilH / 2,
                                    width: pupilW, height: pupilH)).fill()
        // Luce negli occhi.
        NSColor.white.setFill()
        NSBezierPath(ovalIn: NSRect(x: px - 0.2, y: py + 0.2, width: 0.9, height: 0.9)).fill()
    }

    private func drawMouth(y: CGFloat, curve: CGFloat, open: CGFloat, dark: NSColor) {
        guard eyeOpen > 0.15 || curve != 0 else { return }
        dark.setFill()
        dark.setStroke()
        if open > 0.35 {
            // Bocca aperta che ride: mezza ellisse piena.
            let w: CGFloat = 2.0 + open * 1.4
            let h: CGFloat = 1.4 + open * 1.6
            let mouth = NSBezierPath()
            mouth.move(to: NSPoint(x: -w, y: y))
            mouth.curve(to: NSPoint(x: w, y: y),
                        controlPoint1: NSPoint(x: -w * 0.6, y: y - 0.4),
                        controlPoint2: NSPoint(x: w * 0.6, y: y - 0.4))
            mouth.curve(to: NSPoint(x: -w, y: y),
                        controlPoint1: NSPoint(x: w * 0.7, y: y - h),
                        controlPoint2: NSPoint(x: -w * 0.7, y: y - h))
            mouth.fill()
        } else {
            // Sorriso a linea.
            let w: CGFloat = 2.6
            let mouth = NSBezierPath()
            mouth.lineWidth = 1.2
            mouth.lineCapStyle = .round
            // curve > 0 ⇒ sorriso (concavità verso l'alto, ‿); < 0 ⇒ imbronciato.
            mouth.move(to: NSPoint(x: -w, y: y))
            mouth.curve(to: NSPoint(x: w, y: y),
                        controlPoint1: NSPoint(x: -w * 0.3, y: y - curve * 2.4),
                        controlPoint2: NSPoint(x: w * 0.3, y: y - curve * 2.4))
            mouth.stroke()
        }
    }

    /// Bacchetta magica dalla manina: stelo + stella che brilla + iconcine di app
    /// che salgono nel "fumo". Richiama la funzione dell'app (toggle di sistema).
    private func drawWand(from hand: NSPoint, t: CGFloat, dark: NSColor, body: NSColor) {
        let tip = NSPoint(x: hand.x + 4.0, y: hand.y + 4.5)
        // Stelo.
        NSColor(white: 0.5, alpha: 1).setStroke()
        let stick = NSBezierPath()
        stick.lineWidth = 1.3
        stick.lineCapStyle = .round
        stick.move(to: hand)
        stick.line(to: tip)
        stick.stroke()

        // Stella che pulsa sulla punta.
        let twinkle = 0.7 + 0.3 * sin(phase * 12)
        drawSparkle(at: tip, size: 2.6 * twinkle, color: NSColor.white)

        // Iconcine di app che salgono e svaniscono.
        let icons = 3
        for i in 0..<icons {
            let local = (t * 1.4 + CGFloat(i) / CGFloat(icons)).truncatingRemainder(dividingBy: 1)
            let alpha = (1 - local) * 0.9
            guard alpha > 0.05 else { continue }
            let ix = tip.x + 1.5 + CGFloat(i - 1) * 2.2 + sin(local * 6) * 0.8
            let iy = tip.y + 1.5 + local * 4
            let s: CGFloat = 2.6
            body.withAlphaComponent(alpha).setFill()
            NSBezierPath(roundedRect: NSRect(x: ix - s / 2, y: iy - s / 2, width: s, height: s),
                         xRadius: 0.8, yRadius: 0.8).fill()
            dark.withAlphaComponent(alpha * 0.7).setStroke()
            let glyph = NSBezierPath(roundedRect: NSRect(x: ix - s / 2, y: iy - s / 2, width: s, height: s),
                                     xRadius: 0.8, yRadius: 0.8)
            glyph.lineWidth = 0.4
            glyph.stroke()
        }

        // Qualche scintilla sparsa.
        for i in 0..<3 {
            let a = (t + CGFloat(i) * 0.33).truncatingRemainder(dividingBy: 1)
            let sx = tip.x - 1.5 + CGFloat(i) * 1.6
            let sy = tip.y - 1 + a * 4
            drawSparkle(at: NSPoint(x: sx, y: sy), size: 1.1, color: NSColor.white.withAlphaComponent(1 - a))
        }
    }

    private func drawSparkle(at p: NSPoint, size: CGFloat, color: NSColor) {
        color.setFill()
        let star = NSBezierPath()
        star.move(to: NSPoint(x: p.x, y: p.y + size))
        star.line(to: NSPoint(x: p.x + size * 0.28, y: p.y + size * 0.28))
        star.line(to: NSPoint(x: p.x + size, y: p.y))
        star.line(to: NSPoint(x: p.x + size * 0.28, y: p.y - size * 0.28))
        star.line(to: NSPoint(x: p.x, y: p.y - size))
        star.line(to: NSPoint(x: p.x - size * 0.28, y: p.y - size * 0.28))
        star.line(to: NSPoint(x: p.x - size, y: p.y))
        star.line(to: NSPoint(x: p.x - size * 0.28, y: p.y + size * 0.28))
        star.close()
        star.fill()
    }

    private func drawSleepZ(originX: CGFloat, originY: CGFloat, alpha: CGFloat, body: NSColor) {
        for index in 0..<3 {
            let progress = CGFloat(index)
            let size: CGFloat = 1.5 + progress * 0.8
            let px = originX + progress * 2.4
            let py = originY + progress * 2.6
            let a = alpha * (1 - progress * 0.28)
            body.withAlphaComponent(max(0, a)).setStroke()
            let z = NSBezierPath()
            z.lineWidth = 1
            z.lineCapStyle = .round
            z.lineJoinStyle = .round
            z.move(to: NSPoint(x: px, y: py + size))
            z.line(to: NSPoint(x: px + size, y: py + size))
            z.line(to: NSPoint(x: px, y: py))
            z.line(to: NSPoint(x: px + size, y: py))
            z.stroke()
        }
    }
}
