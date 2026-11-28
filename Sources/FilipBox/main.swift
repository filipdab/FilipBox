import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!

    func applicationDidFinishLaunching(_ notification: Notification) {
        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "O grze \(About.gameName)", action: #selector(showAbout), keyEquivalent: "")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "Zakończ \(About.gameName)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        NSApp.mainMenu = mainMenu
        if let icon = AppIcon.nsImage { NSApp.applicationIconImage = icon }

        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1320, height: 880),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = "\(About.gameName) – \(About.website.replacingOccurrences(of: "https://", with: ""))"
        window.minSize = NSSize(width: 900, height: 800)
        let view = GameView(frame: window.contentView!.bounds)
        view.autoresizingMask = [.width, .height]
        window.contentView = view
        window.acceptsMouseMovedEvents = true
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(view)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func showAbout() {
        (window.contentView as? GameView)?.showAbout()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

// Tryb pomocniczy dla build_app.sh: zapisz ikonę i zakończ.
if let k = CommandLine.arguments.firstIndex(of: "--export-iconset"), k + 1 < CommandLine.arguments.count {
    exit(AppIcon.exportIconset(to: CommandLine.arguments[k + 1]) ? 0 : 1)
}

let app = NSApplication.shared

// Tryb pomocniczy: zapisz zrzut okna gry (renderowany przez grę) do PNG i zakończ.
if let k = CommandLine.arguments.firstIndex(of: "--snapshot"), k + 1 < CommandLine.arguments.count {
    SoundFX.shared.muted = true
    let a = CommandLine.arguments
    let sw = k + 3 < a.count ? Double(a[k + 2]) ?? 1320 : 1320, sh = k + 3 < a.count ? Double(a[k + 3]) ?? 880 : 880
    let view = GameView(frame: NSRect(x: 0, y: 0, width: sw, height: sh))
    view.timer?.invalidate()
    let w = view.world
    var placed = 0
    for race in [Tool.human, .elf, .dwarf, .orc, .sheep, .wolf] {
        for _ in 0..<400 where placed < 4 {
            let x = Int(w.rng.i(w.W)), y = Int(w.rng.i(w.H))
            if w.terrain[w.idx(x, y)] == .grass { for _ in 0..<3 { w.apply(race, x, y, 2, first: true) }; placed += 1 }
        }
        placed = 0
    }
    for _ in 0..<1500 { w.step() }
    view.tick()
    guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { exit(1) }
    view.cacheDisplay(in: view.bounds, to: rep)
    let ok = (try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: CommandLine.arguments[k + 1]))) != nil
    exit(ok ? 0 : 1)
}

let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
