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
// Die Menueleiste "fliesst" nur optisch um die Notch herum: konkave
// Uebergaenge an der Menueleisten-Unterkante plus eine auslaufende
// Verlaengerung in Menueleisten-Farbe links und rechts der Notch.

import AppKit
import Foundation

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

    // Notch-Masse, orientiert am 13" MacBook Air (M2/M3/M4):
    // ca. 190 pt breit, ca. 36 pt hoch (etwas tiefer als die Menueleiste,
    // damit unter der Menueleiste Platz fuer den abgerundeten Uebergang ist).
    static let notchWidth: CGFloat = 190
    static let notchHeight: CGFloat = 36
    static let notchCornerRadius: CGFloat = 11
    /// Breite der optischen Menueleisten-Verlaengerung links/rechts der Notch.
    static let shoulderWidth: CGFloat = 36
    /// Radius der konkaven Uebergaenge von der Menueleiste zur Notch.
    static let transitionRadius: CGFloat = 10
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
    override var isFlipped: Bool { false }

    /// Breite der eigentlichen Notch (ohne Menueleisten-Verlaengerung).
    var notchWidth: CGFloat = Config.notchWidth
    /// Hoehe der System-Menueleiste auf dem Hauptdisplay.
    var menuBarHeight: CGFloat = 24

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let b = bounds
        let r = Config.notchCornerRadius
        let notchLeft = b.midX - notchWidth / 2
        let notchRight = b.midX + notchWidth / 2
        let menuBottom = b.maxY - menuBarHeight
        // Konkaver Uebergang nur, soweit die Notch unter die Menueleiste ragt.
        let fillet = min(Config.transitionRadius, max(0, menuBottom - b.minY))

        drawMenuBarShoulders(bounds: b, notchLeft: notchLeft,
                             notchRight: notchRight, menuBottom: menuBottom)

        // Notch-Form: oben buendig mit der Bildschirmkante, an der
        // Menueleisten-Unterkante konkav auslaufend (die Menueleiste
        // "fliesst" optisch um die Notch herum), unten abgerundet.
        let path = NSBezierPath()
        path.move(to: NSPoint(x: notchLeft, y: b.maxY))
        path.line(to: NSPoint(x: notchRight, y: b.maxY))
        path.line(to: NSPoint(x: notchRight, y: menuBottom))
        path.line(to: NSPoint(x: notchRight + fillet, y: menuBottom))
        path.curve(to: NSPoint(x: notchRight, y: menuBottom - fillet),
                   controlPoint1: NSPoint(x: notchRight + fillet * 0.55, y: menuBottom),
                   controlPoint2: NSPoint(x: notchRight, y: menuBottom - fillet * 0.55))
        path.line(to: NSPoint(x: notchRight, y: b.minY + r))
        path.curve(to: NSPoint(x: notchRight - r, y: b.minY),
                   controlPoint1: NSPoint(x: notchRight, y: b.minY + r * 0.45),
                   controlPoint2: NSPoint(x: notchRight - r * 0.45, y: b.minY))
        path.line(to: NSPoint(x: notchLeft + r, y: b.minY))
        path.curve(to: NSPoint(x: notchLeft, y: b.minY + r),
                   controlPoint1: NSPoint(x: notchLeft + r * 0.45, y: b.minY),
                   controlPoint2: NSPoint(x: notchLeft, y: b.minY + r * 0.45))
        path.line(to: NSPoint(x: notchLeft, y: menuBottom - fillet))
        path.curve(to: NSPoint(x: notchLeft - fillet, y: menuBottom),
                   controlPoint1: NSPoint(x: notchLeft, y: menuBottom - fillet * 0.55),
                   controlPoint2: NSPoint(x: notchLeft - fillet * 0.55, y: menuBottom))
        path.line(to: NSPoint(x: notchLeft, y: menuBottom))
        path.close()

        NSColor.black.setFill()
        path.fill()
    }

    /// Zeichnet links und rechts der Notch eine Verlängerung in
    /// Menüleisten-Farbe (Hell/Dunkel passend), die nach außen ausläuft.
    /// Dadurch wirkt die Menüleiste wie ein Stück mit der Notch, statt
    /// dass die Notch als fremder Block in ihr hängt. Menüeinträge
    /// dahinter werden dadurch nicht verschoben, nur optisch überblendet.
    private func drawMenuBarShoulders(bounds b: NSRect, notchLeft: CGFloat,
                                      notchRight: CGFloat, menuBottom: CGFloat) {
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let menuColor = isDark
            ? NSColor(white: 0.08, alpha: 0.95)
            : NSColor(white: 0.98, alpha: 0.92)
        let clear = menuColor.withAlphaComponent(0)

        let leftRect = NSRect(x: b.minX, y: menuBottom,
                              width: notchLeft - b.minX, height: b.maxY - menuBottom)
        if leftRect.width > 0, let gradient = NSGradient(colors: [clear, menuColor]) {
            gradient.draw(in: leftRect, angle: 0)
        }
        let rightRect = NSRect(x: notchRight, y: menuBottom,
                               width: b.maxX - notchRight, height: b.maxY - menuBottom)
        if rightRect.width > 0, let gradient = NSGradient(colors: [menuColor, clear]) {
            gradient.draw(in: rightRect, angle: 0)
        }
    }
}

// MARK: - Overlay-Fenster

final class NotchWindow: NSWindow {
    init() {
        super.init(contentRect: NSRect(x: 0, y: 0,
                                       width: Config.notchWidth + 2 * Config.shoulderWidth,
                                       height: Config.notchHeight),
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
        contentView = NotchView()
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Zentriert die Notch oben auf dem Hauptbildschirm.
    /// Hat der Bildschirm eine echte Notch, wird deren Groesse uebernommen.
    func reposition() {
        guard let screen = NSScreen.main else { return }
        let frame = screen.frame

        var width = Config.notchWidth
        var height = Config.notchHeight

        // Echte Menüleisten-Höhe, damit der Übergang genau an ihrer
        // Unterkante sitzt. visibleFrame lässt die Menüleiste aus.
        var menuBarHeight = frame.maxY - screen.visibleFrame.maxY
        if menuBarHeight < 10 || menuBarHeight > 40 {
            menuBarHeight = NSStatusBar.system.thickness
        }

        if #available(macOS 12.0, *) {
            let safeTop = screen.safeAreaInsets.top
            if safeTop > 0 {
                height = safeTop
                menuBarHeight = safeTop
                if let left = screen.auxiliaryTopLeftArea,
                   let right = screen.auxiliaryTopRightArea {
                    let gap = frame.width - left.width - right.width
                    if gap > 50 { width = gap }
                }
            }
        }

        if let view = contentView as? NotchView {
            view.notchWidth = width
            view.menuBarHeight = menuBarHeight
        }
        let totalWidth = width + 2 * Config.shoulderWidth
        let x = frame.midX - totalWidth / 2
        let y = frame.maxY - height
        setFrame(NSRect(x: x, y: y, width: totalWidth, height: height), display: true)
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

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Hintergrund-App: kein Dock-Icon, Notch bleibt trotzdem sichtbar.
        NSApp.setActivationPolicy(.accessory)

        let window = NotchWindow()
        notchWindow = window
        window.reposition()
        window.orderFrontRegardless()

        setupStatusItem()

        NotificationCenter.default.addObserver(
            self, selector: #selector(screenChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(screenChanged),
            name: NSWorkspace.didWakeNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(screenChanged),
            name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        // Hell/Dunkel-Wechsel: Menüleisten-Verlängerung neu einfärben.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(screenChanged),
            name: Notification.Name("AppleInterfaceThemeChangedNotification"), object: nil)

        log("Notch \(Config.version) (\(Config.channel)) gestartet.")
        // Kurz warten, damit die Notch zuerst sichtbar ist, dann OTA.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            Updater.shared.checkOnLaunchIfNeeded()
        }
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
