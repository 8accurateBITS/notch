// Notch — taeuscht eine MacBook-Air-13"-Notch vor.
//
// Die App laeuft als Hintergrund-/Menueleisten-App ohne Dock-Icon und legt
// ein schwarzes, klick-durchlaessiges Overlay-Fenster auf hoechstem
// Fensterlevel oben mittig auf den Hauptbildschirm. Dadurch bleibt die
// Notch ueber allen Fenstern (auch im Vollbild) sichtbar.
//
// Was macOS nicht erlaubt: Echte Fenster- oder Menueleisten-Umleitung
// (Fenster oder Menueeintraege unter der Notch automatisch verschieben)
// geht ohne Accessibility-Berechtigung und private APIs nicht. Diese App
// ist ein rein visuelles Overlay; Klicks gehen durch die Notch hindurch.
// Gezeichnet wird nur die schwarze Notch-Form selbst: oben buendig,
// exakt so hoch wie die Menueleiste, untere Ecken abgerundet.
// Faert der Cursor ueber die Notch, wird sie milchig durchsichtig
// (Frosted Glass), sodass man verschwommen sieht, was dahinter liegt;
// beim Wegfahren wird sie wieder schwarz wie beim echten MacBook Air.

import AppKit
import Foundation
import QuartzCore

// MARK: - Konfiguration

enum Config {
    /// GitHub-Repo, aus dem OTA-Updates geladen werden.
    static let updateRepo = "8accurateBITS/notch"

    /// "dev" = bei jedem Start nach Updates suchen,
    /// "stable" = nur beim ersten Start des Tages.
    /// Wird beim Bauen ueber die Info.plist gesetzt (NotchUpdateChannel).
    static var channel: String {
        (Bundle.main.object(forInfoDictionaryKey: "NotchUpdateChannel") as? String) ?? "stable"
    }

    static var isDev: Bool { channel == "dev" }

    static var version: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "0.0.0"
    }

    /// Name des Release-Assets, das diese Variante installiert.
    static var assetName: String { isDev ? "Notch-DEV.dmg" : "Notch.dmg" }

    // Notch-Breite, orientiert am 13" MacBook Air (M2/M3/M4).
    // Die Hoehe ist exakt die Menueleisten-Hoehe des Hauptdisplays
    // und wird beim Positionieren gelesen, nicht fest verdrahtet.
    static let notchWidth: CGFloat = 190
    static let notchCornerRadius: CGFloat = 11

    /// Hover-Effekt: Dauer des weichen Uebergangs schwarz <-> milchig
    /// und Rest-Schwarzanteil ueber dem Frosted Glass beim Hovern
    /// (0 = nur Glas, 1 = komplett schwarz).
    static let hoverFadeDuration: TimeInterval = 0.3
    static let hoverBlackAlpha: CGFloat = 0.3
}

// MARK: - Log

func log(_ message: String) {
    let line = "[Notch] \(message)\n"
    FileHandle.standardError.write(Data(line.utf8))
    let logURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/Notch.log")
    if let handle = try? FileHandle(forWritingTo: logURL) {
        handle.seekToEndOfFile()
        handle.write(Data(line.utf8))
        try? handle.close()
    } else {
        try? Data(line.utf8).write(to: logURL)
    }
}

// MARK: - Notch-Zeichnung

final class NotchView: NSView {
    /// Frosted-Glass-Ebene (Blur von dem, was hinter der Notch liegt),
    /// normal unsichtbar, beim Hovern eingeblendet.
    private let effectView = NSVisualEffectView()
    /// Schwarze Ebene darueber; beim Hovern auf Rest-Schwarz abgeblendet,
    /// sodass die Notch milchig durchsichtig wird statt ganz zu verschwinden.
    private let blackView = NSView()
    private(set) var isHovering = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) wird nicht benutzt")
    }

    private func setup() {
        // Milchiges Glas, das sich an Hell/Dunkel der Menueleiste anpasst.
        // behindWindow verwischt den Inhalt hinter dem Overlay-Fenster,
        // also auch verdeckte Menueeintraege.
        effectView.material = .popover
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.alphaValue = 0
        effectView.isHidden = true

        blackView.wantsLayer = true
        blackView.layer?.backgroundColor = NSColor.black.cgColor

        // Reihenfolge: Glas unten, Schwarz oben. Beide fuellen die View
        // und bekommen nur unten abgerundete Ecken, oben buendig.
        // Keine Uebergaenge, keine Verlaengerungen, kein Punkt.
        for subview in [effectView, blackView] {
            subview.frame = bounds
            subview.autoresizingMask = [.width, .height]
            addSubview(subview)
        }
        updateCornerMasks()
    }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        updateCornerMasks()
    }

    private func updateCornerMasks() {
        let radius = min(Config.notchCornerRadius, bounds.height / 2)
        for subview in [effectView, blackView] {
            subview.wantsLayer = true
            subview.layer?.cornerRadius = radius
            // AppKit-Koordinaten: minY ist unten, also nur die beiden
            // unteren Ecken abrunden, oben bleibt die Kante gerade.
            subview.layer?.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
            subview.layer?.masksToBounds = true
        }
    }

    /// Weicher Uebergang: Hovern blendet das Glas ein und das Schwarz
    /// auf den Restanteil ab, Wegfahren umgekehrt.
    func setHovering(_ hovering: Bool) {
        guard hovering != isHovering else { return }
        isHovering = hovering
        if hovering {
            effectView.isHidden = false
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = Config.hoverFadeDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            effectView.animator().alphaValue = hovering ? 1 : 0
            blackView.animator().alphaValue = hovering ? Config.hoverBlackAlpha : 1
        }, completionHandler: { [weak self] in
            // Glas erst verstecken, wenn ganz ausgeblendet und der
            // Cursor nicht schon wieder darueber ist.
            guard let self, !self.isHovering else { return }
            self.effectView.isHidden = true
        })
    }

    /// Sofort zurueck auf schwarz, z. B. wenn die Notch ausgeblendet wird,
    /// damit sie beim Einblenden nicht milchig startet.
    func resetHover() {
        isHovering = false
        effectView.alphaValue = 0
        effectView.isHidden = true
        blackView.alphaValue = 1
    }
}

// MARK: - Overlay-Fenster

final class NotchWindow: NSWindow {
    private let notchView = NotchView()

    /// Bereich, in dem der Cursor als "ueber der Notch" zaehlt.
    /// 1 pt groesser als das Fenster, damit auch die oberste
    /// Bildschirmkante (y = Bildschirmoberkante) noch zaehlt.
    var hoverFrame: NSRect { frame.insetBy(dx: -1, dy: -1) }

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0,
                                       width: Config.notchWidth,
                                       height: NSStatusBar.system.thickness),
                   styleMask: [.borderless],
                   backing: .buffered,
                   defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true          // Klicks gehen durch die Notch hindurch
        level = .screenSaver               // ueber normalen Fenstern und Vollbild-Apps
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false
        contentView = notchView
    }

    func setHovering(_ hovering: Bool) {
        notchView.setHovering(hovering)
    }

    func resetHover() {
        notchView.resetHover()
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Zentriert die Notch oben auf dem Hauptbildschirm.
    /// Hat der Bildschirm eine echte Notch, wird deren Groesse uebernommen.
    func reposition() {
        guard let screen = NSScreen.main else { return }
        let frame = screen.frame

        var width = Config.notchWidth

        // Hoehe exakt wie die Menueleiste, nicht hoeher.
        // visibleFrame laesst die Menueleiste aus.
        var height = frame.maxY - screen.visibleFrame.maxY
        if height < 10 || height > 40 {
            height = NSStatusBar.system.thickness
        }

        // Echte Notch vorhanden: deren Breite uebernehmen.
        if #available(macOS 12.0, *), screen.safeAreaInsets.top > 0,
           let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea {
            let gap = frame.width - left.width - right.width
            if gap > 50 { width = gap }
        }

        let x = frame.midX - width / 2
        let y = frame.maxY - height
        setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
        contentView?.needsDisplay = true
    }
}

// MARK: - OTA-Updates

struct GitHubRelease: Decodable {
    struct Asset: Decodable {
        let name: String
        let browser_download_url: String
    }
    let tag_name: String
    let assets: [Asset]
}

enum UpdateError: Error, CustomStringConvertible {
    case message(String)
    var description: String {
        switch self {
        case .message(let text): return text
        }
    }
}

final class Updater {
    static let shared = Updater()
    private var isChecking = false
    private let lastCheckKey = "NotchLastUpdateCheckDay"

    /// Entscheidet anhand der Variante, ob beim Start geprueft wird:
    /// DEV immer, normal nur beim ersten Start des Tages.
    func checkOnLaunchIfNeeded() {
        if Config.isDev {
            log("DEV-Version: Update-Suche bei jedem Start.")
            check(manual: false)
            return
        }
        let today = Self.dayString(Date())
        let last = UserDefaults.standard.string(forKey: lastCheckKey)
        if last == today {
            log("Normale Version: heute schon nach Updates gesucht, ueberspringe.")
            return
        }
        UserDefaults.standard.set(today, forKey: lastCheckKey)
        log("Normale Version: erster Start heute, suche nach Updates.")
        check(manual: false)
    }

    private static func dayString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter.string(from: date)
    }

    /// Vergleicht Versionsnummern wie "1.0.12" numerisch.
    static func isNewer(_ remote: String, than current: String) -> Bool {
        func parts(_ v: String) -> [Int] {
            v.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
                .split(separator: ".")
                .map { Int($0.filter(\.isNumber)) ?? 0 }
        }
        let r = parts(remote)
        let c = parts(current)
        for i in 0..<max(r.count, c.count) {
            let rv = i < r.count ? r[i] : 0
            let cv = i < c.count ? c[i] : 0
            if rv != cv { return rv > cv }
        }
        return false
    }

    func check(manual: Bool) {
        guard !isChecking else { return }
        isChecking = true

        let urlString = "https://api.github.com/repos/\(Config.updateRepo)/releases/latest"
        guard let url = URL(string: urlString) else {
            isChecking = false
            return
        }
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Notch/\(Config.version)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 30

        URLSession.shared.dataTask(with: request) { [weak self] data, _, error in
            guard let self else { return }

            if let error {
                self.isChecking = false
                log("Update-Suche fehlgeschlagen: \(error.localizedDescription)")
                if manual { Self.showAlert(title: "Update-Suche fehlgeschlagen", text: error.localizedDescription) }
                return
            }
            guard let data,
                  let release = try? JSONDecoder().decode(GitHubRelease.self, from: data) else {
                self.isChecking = false
                log("Update-Suche: Release-Antwort nicht lesbar.")
                if manual { Self.showAlert(title: "Update-Suche fehlgeschlagen", text: "Antwort von GitHub nicht lesbar.") }
                return
            }

            let remoteVersion = release.tag_name
            log("Neueste Version: \(remoteVersion), installiert: \(Config.version)")
            guard Self.isNewer(remoteVersion, than: Config.version) else {
                self.isChecking = false
                if manual {
                    Self.showAlert(title: "Kein Update",
                                   text: "Notch \(Config.version) ist die neueste Version.")
                }
                return
            }
            guard let asset = release.assets.first(where: { $0.name == Config.assetName }),
                  let downloadURL = URL(string: asset.browser_download_url) else {
                self.isChecking = false
                log("Update \(remoteVersion) gefunden, aber Asset \(Config.assetName) fehlt im Release.")
                if manual {
                    Self.showAlert(title: "Update unvollstaendig",
                                   text: "Im Release \(remoteVersion) fehlt \(Config.assetName).")
                }
                return
            }

            log("Update \(remoteVersion) gefunden, lade \(Config.assetName) und installiere automatisch.")
            self.downloadAndInstall(from: downloadURL, version: remoteVersion, manual: manual)
        }.resume()
    }

    private func downloadAndInstall(from url: URL, version: String, manual: Bool) {
        URLSession.shared.downloadTask(with: url) { [weak self] tempURL, _, error in
            guard let self else { return }
            defer { self.isChecking = false }
            if let error {
                log("Download fehlgeschlagen: \(error.localizedDescription)")
                if manual { Self.showAlert(title: "Download fehlgeschlagen", text: error.localizedDescription) }
                return
            }
            guard let tempURL else { return }
            do {
                try self.install(dmgAt: tempURL)
                log("Update \(version) installiert, starte neu.")
            } catch {
                log("Installation fehlgeschlagen: \(error)")
                if manual {
                    Self.showAlert(title: "Installation fehlgeschlagen",
                                   text: "\(error)\n\nBitte die neue Version manuell aus dem GitHub-Release laden.")
                }
            }
        }.resume()
    }

    /// Mountet die DMG, kopiert die neue App in einen Zwischenordner und
    /// startet ein Helfer-Skript, das nach dem Beenden dieser App die alte
    /// App ersetzt und die neue startet. Kein Bestaetigungsdialog.
    private func install(dmgAt dmgURL: URL) throws {
        let fm = FileManager.default
        let currentAppURL = Bundle.main.bundleURL
        guard currentAppURL.pathExtension == "app" else {
            throw UpdateError.message("App laeuft nicht als .app-Bundle, Selbst-Update nicht moeglich.")
        }

        let workDir = fm.temporaryDirectory
            .appendingPathComponent("NotchUpdate-\(UUID().uuidString)")
        let mountDir = workDir.appendingPathComponent("mount")
        let stagedApp = workDir.appendingPathComponent("Notch.app")
        try fm.createDirectory(at: mountDir, withIntermediateDirectories: true)
        defer {
            _ = Self.run("/usr/bin/hdiutil", ["detach", mountDir.path, "-quiet"])
            try? fm.removeItem(at: workDir)
        }

        let attach = Self.run("/usr/bin/hdiutil",
                              ["attach", dmgURL.path, "-nobrowse", "-readonly",
                               "-mountpoint", mountDir.path, "-quiet"])
        guard attach.status == 0 else {
            throw UpdateError.message("DMG konnte nicht geoeffnet werden (hdiutil \(attach.status)).")
        }

        let newAppInDMG = mountDir.appendingPathComponent("Notch.app")
        guard fm.fileExists(atPath: newAppInDMG.path) else {
            throw UpdateError.message("Notch.app nicht in der DMG gefunden.")
        }
        let ditto = Self.run("/usr/bin/ditto", [newAppInDMG.path, stagedApp.path])
        guard ditto.status == 0 else {
            throw UpdateError.message("Neue App konnte nicht kopiert werden (ditto \(ditto.status)).")
        }
        // Quarantaene entfernen, damit die neue Version ohne Warnung startet.
        _ = Self.run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", stagedApp.path])

        // Staging ausserhalb von workDir, damit das defer-Aufraeumen es nicht loescht.
        let finalStaged = fm.temporaryDirectory
            .appendingPathComponent("NotchStaged-\(UUID().uuidString).app")
        try fm.moveItem(at: stagedApp, to: finalStaged)

        let pid = ProcessInfo.processInfo.processIdentifier
        let script = """
        #!/bin/bash
        # Wartet, bis die alte Notch-App beendet ist, ersetzt sie dann
        # durch die neue Version und startet diese.
        while kill -0 \(pid) 2>/dev/null; do sleep 0.2; done
        rm -rf "\(currentAppURL.path)"
        if mv "\(finalStaged.path)" "\(currentAppURL.path)"; then
          xattr -dr com.apple.quarantine "\(currentAppURL.path)" 2>/dev/null
          open "\(currentAppURL.path)"
        else
          # Ziel nicht beschreibbar (z. B. /Applications ohne Rechte):
          # neue Version wenigstens aus dem Temp-Ordner starten.
          open "\(finalStaged.path)"
        fi
        """
        let scriptURL = fm.temporaryDirectory
            .appendingPathComponent("NotchUpdate-\(UUID().uuidString).sh")
        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/bash")
        helper.arguments = [scriptURL.path]
        try helper.run()

        DispatchQueue.main.async {
            NSApp.terminate(nil)
        }
    }

    @discardableResult
    private static func run(_ path: String, _ arguments: [String]) -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
        } catch {
            return (-1, "\(error)")
        }
        process.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return (process.terminationStatus, String(data: data, encoding: .utf8) ?? "")
    }

    private static func showAlert(title: String, text: String) {
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.messageText = title
            alert.informativeText = text
            alert.addButton(withTitle: "OK")
            alert.runModal()
        }
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var notchWindow: NotchWindow?
    private var statusItem: NSStatusItem?
    private var notchVisible = true
    private var hoverTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Hintergrund-App: kein Dock-Icon, Notch bleibt trotzdem sichtbar.
        NSApp.setActivationPolicy(.accessory)

        let window = NotchWindow()
        notchWindow = window
        window.reposition()
        window.orderFrontRegardless()

        setupStatusItem()
        startHoverWatch()

        NotificationCenter.default.addObserver(
            self, selector: #selector(screenChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(screenChanged),
            name: NSWorkspace.didWakeNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(screenChanged),
            name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        log("Notch \(Config.version) (\(Config.channel)) gestartet.")
        // Kurz warten, damit die Notch zuerst sichtbar ist, dann OTA.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            Updater.shared.checkOnLaunchIfNeeded()
        }
    }

    /// Hover-Erkennung trotz klick-durchlaessigem Overlay: Das Fenster
    /// bekommt wegen ignoresMouseEvents keine Maus-Events, also wird die
    /// globale Cursorposition 20-mal pro Sekunde geprueft. Das braucht
    /// keine Accessibility-Berechtigung und funktioniert auch im
    /// Vollbild und waehrend ein Menue offen ist (.common-Modus).
    private func startHoverWatch() {
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            self?.updateHover()
        }
        timer.tolerance = 0.02
        RunLoop.main.add(timer, forMode: .common)
        hoverTimer = timer
    }

    private func updateHover() {
        guard notchVisible, let window = notchWindow else { return }
        window.setHovering(window.hoverFrame.contains(NSEvent.mouseLocation))
    }

    @objc private func screenChanged() {
        notchWindow?.reposition()
        if notchVisible { notchWindow?.orderFrontRegardless() }
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            // Kleines Notch-Symbol: schwarzes Rechteck mit abgerundeten
            // unteren Ecken, als Template-Icon fuer die Menueleiste.
            let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
                let notch = NSRect(x: rect.minX + 2, y: rect.maxY - 8, width: 14, height: 6)
                let path = NSBezierPath()
                path.move(to: NSPoint(x: notch.minX, y: notch.maxY))
                path.line(to: NSPoint(x: notch.maxX, y: notch.maxY))
                path.line(to: NSPoint(x: notch.maxX, y: notch.minY + 3))
                path.curve(to: NSPoint(x: notch.maxX - 3, y: notch.minY),
                           controlPoint1: NSPoint(x: notch.maxX, y: notch.minY + 1.4),
                           controlPoint2: NSPoint(x: notch.maxX - 1.4, y: notch.minY))
                path.line(to: NSPoint(x: notch.minX + 3, y: notch.minY))
                path.curve(to: NSPoint(x: notch.minX, y: notch.minY + 3),
                           controlPoint1: NSPoint(x: notch.minX + 1.4, y: notch.minY),
                           controlPoint2: NSPoint(x: notch.minX, y: notch.minY + 1.4))
                path.close()
                NSColor.black.setFill()
                path.fill()
                return true
            }
            image.isTemplate = true
            button.image = image
            button.toolTip = "Notch \(Config.version)\(Config.isDev ? " DEV" : "")"
        }

        let menu = NSMenu()
        let versionItem = NSMenuItem(
            title: "Notch \(Config.version)\(Config.isDev ? " DEV" : "")",
            action: nil, keyEquivalent: "")
        versionItem.isEnabled = false
        menu.addItem(versionItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Notch ausblenden",
                                action: #selector(toggleNotch), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Nach Updates suchen",
                                action: #selector(checkUpdates), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Notch beenden",
                                action: #selector(quit), keyEquivalent: "q"))
        for menuItem in menu.items where menuItem.action != nil {
            menuItem.target = self
        }
        item.menu = menu
        statusItem = item
    }

    @objc private func toggleNotch(_ sender: NSMenuItem) {
        notchVisible.toggle()
        if notchVisible {
            notchWindow?.reposition()
            notchWindow?.orderFrontRegardless()
            sender.title = "Notch ausblenden"
        } else {
            notchWindow?.resetHover()
            notchWindow?.orderOut(nil)
            sender.title = "Notch einblenden"
        }
    }

    @objc private func checkUpdates() {
        Updater.shared.check(manual: true)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
