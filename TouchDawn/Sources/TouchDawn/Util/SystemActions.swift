import AppKit
import ApplicationServices
import Darwin
import IOKit.ps

/// Window management via API di Accessibilità: sposta/ridimensiona la finestra
/// in primo piano. Richiede il permesso Accessibilità (già necessario all'app).
enum WindowManager {

    static func snap(_ snap: Action.WindowSnap) {
        guard let app = NSWorkspace.shared.frontmostApplication else { return }
        let axApp = AXUIElementCreateApplication(app.processIdentifier)

        var windowRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXFocusedWindowAttribute as CFString, &windowRef) == .success,
              let windowValue = windowRef else { return }
        // AXUIElementRef è un CFType: il cast forzato è quello idiomatico qui.
        let window = windowValue as! AXUIElement

        guard let screen = NSScreen.main else { return }
        let vf = screen.visibleFrame  // esclude menu bar e Dock; origine in basso-sx

        let target = frame(for: snap, in: vf)

        // Conversione da coordinate Cocoa (origine in basso-sx, y verso l'alto)
        // a coordinate AX (origine in alto-sx dello schermo primario, y verso il
        // basso). L'altezza dello schermo primario è quella di screens[0].
        let primaryHeight = NSScreen.screens.first?.frame.height ?? screen.frame.height
        var position = CGPoint(x: target.origin.x,
                               y: primaryHeight - target.origin.y - target.height)
        var size = CGSize(width: target.width, height: target.height)

        // Impostare prima la dimensione, poi la posizione, poi di nuovo la
        // dimensione: alcune app limitano l'una in base all'altra.
        setSize(window, &size)
        setPosition(window, &position)
        setSize(window, &size)
    }

    private static func frame(for snap: Action.WindowSnap, in vf: NSRect) -> NSRect {
        let w = vf.width, h = vf.height
        switch snap {
        case .leftHalf:    return NSRect(x: vf.minX, y: vf.minY, width: w / 2, height: h)
        case .rightHalf:   return NSRect(x: vf.midX, y: vf.minY, width: w / 2, height: h)
        case .maximize:    return vf
        case .center:      return NSRect(x: vf.minX + w * 0.15, y: vf.minY + h * 0.08,
                                         width: w * 0.7, height: h * 0.84)
        case .leftThird:   return NSRect(x: vf.minX, y: vf.minY, width: w / 3, height: h)
        case .centerThird: return NSRect(x: vf.minX + w / 3, y: vf.minY, width: w / 3, height: h)
        case .rightThird:  return NSRect(x: vf.minX + 2 * w / 3, y: vf.minY, width: w / 3, height: h)
        }
    }

    private static func setPosition(_ window: AXUIElement, _ point: inout CGPoint) {
        if let value = AXValueCreate(.cgPoint, &point) {
            AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value)
        }
    }

    private static func setSize(_ window: AXUIElement, _ size: inout CGSize) {
        if let value = AXValueCreate(.cgSize, &size) {
            AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value)
        }
    }
}

/// Comandi di sistema rapidi. AppleScript per il volume, `screencapture`/`pmset`
/// via Process per il resto.
enum SystemControls {

    static func run(_ control: Action.SystemControl) {
        switch control {
        case .mute:       toggleMute()
        case .sleep:      sleepNow()
        case .screenshot: screenshot()
        case .lock:       lockScreen()
        }
    }

    /// Inverte il mute dell'uscita audio.
    private static func toggleMute() {
        runAppleScript("set volume output muted (not (output muted of (get volume settings)))")
    }

    /// Mette il Mac in sospensione (non richiede privilegi di root).
    private static func sleepNow() {
        runProcess("/usr/bin/pmset", ["sleepnow"])
    }

    /// Cattura interattiva (selezione) salvata sulla Scrivania con timestamp.
    private static func screenshot() {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd 'alle' HH.mm.ss"
        let name = "Schermata \(fmt.string(from: Date())).png"
        let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
        let path = desktop?.appendingPathComponent(name).path ?? "/tmp/\(name)"
        runProcess("/usr/sbin/screencapture", ["-i", path])
    }

    /// Blocca lo schermo (sessione sospesa).
    private static func lockScreen() {
        runProcess("/System/Library/CoreServices/Menu Extras/User.menu/Contents/Resources/CGSession",
                   ["-suspend"])
    }

    private static func runProcess(_ launchPath: String, _ args: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launchPath)
        process.arguments = args
        do { try process.run() }
        catch { NSLog("[TouchDawn] Comando '\(launchPath)' fallito: \(error)") }
    }

    private static func runAppleScript(_ source: String) {
        if let script = NSAppleScript(source: source) {
            var error: NSDictionary?
            script.executeAndReturnError(&error)
            if let error = error { NSLog("[TouchDawn] AppleScript fallito: \(error)") }
        }
    }
}

/// Metriche di sistema lette dalle API mach/IOKit. Nessun permesso aggiuntivo.
enum SystemMetrics {

    /// Tick CPU dell'ultima misura, per calcolare l'uso come delta (cumulativi).
    private static var previousTicks: (user: UInt32, system: UInt32, idle: UInt32, nice: UInt32)?

    /// Percentuale CPU "occupata" dall'ultima chiamata a questa funzione.
    static func cpuUsage() -> Double {
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        var info = host_cpu_load_info_data_t()
        let result = withUnsafeMutablePointer(to: &info) { ptr -> kern_return_t in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }

        let user = info.cpu_ticks.0, system = info.cpu_ticks.1
        let idle = info.cpu_ticks.2, nice = info.cpu_ticks.3
        defer { previousTicks = (user, system, idle, nice) }
        guard let prev = previousTicks else { return 0 }

        let busy = Double(user &- prev.user) + Double(system &- prev.system) + Double(nice &- prev.nice)
        let total = busy + Double(idle &- prev.idle)
        return total > 0 ? min(100, (busy / total) * 100) : 0
    }

    /// Percentuale di RAM in uso (attiva + wired + compressa) sul totale fisico.
    static func ramUsage() -> Double {
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        var stats = vm_statistics64_data_t()
        let result = withUnsafeMutablePointer(to: &stats) { ptr -> kern_return_t in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }

        let pageSize = Double(vm_page_size)
        let used = (Double(stats.active_count) + Double(stats.wire_count) + Double(stats.compressor_page_count)) * pageSize
        let total = Double(ProcessInfo.processInfo.physicalMemory)
        return total > 0 ? min(100, (used / total) * 100) : 0
    }

    /// Percentuale batteria, o nil se il Mac non ne ha (desktop) o non disponibile.
    static func batteryPercent() -> Int? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else {
            return nil
        }
        for source in sources {
            guard let desc = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any] else {
                continue
            }
            if let current = desc[kIOPSCurrentCapacityKey] as? Int,
               let maximum = desc[kIOPSMaxCapacityKey] as? Int, maximum > 0 {
                return Int((Double(current) / Double(maximum)) * 100)
            }
        }
        return nil
    }

    /// Indirizzo IPv4 locale dell'interfaccia Wi-Fi/Ethernet (en0/en1), o nil.
    static func localIP() -> String? {
        var address: String?
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        var pointer: UnsafeMutablePointer<ifaddrs>? = first
        while let current = pointer {
            let interface = current.pointee
            let flags = Int32(interface.ifa_flags)
            if (flags & (IFF_UP | IFF_RUNNING)) == (IFF_UP | IFF_RUNNING),
               let addr = interface.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) {
                let name = String(cString: interface.ifa_name)
                if name == "en0" || name == "en1" {
                    var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    if getnameinfo(addr, socklen_t(addr.pointee.sa_len),
                                   &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                        address = String(cString: host)
                    }
                }
            }
            pointer = interface.ifa_next
        }
        return address
    }
}
