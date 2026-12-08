import AppKit
import MetalKit
import AVFoundation

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let audio = AudioAnalyzer()
    private var windows: [NSWindow] = []
    private var renderers: [Renderer] = []
    private var item: NSStatusItem!
    private var paused = false, overlay = false
    private let themes = ["Sakura Blush 🌸", "Cotton Candy 🍭", "Lavender Midnight 🌙"]
    private let sens: [(String, Float)] = [("Soft", 0.7), ("Sweet", 1.0), ("Sparkly", 1.4)]

    func applicationDidFinishLaunching(_ note: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "🎀"
        let menu = NSMenu(); menu.delegate = self; item.menu = menu
        NotificationCenter.default.addObserver(self, selector: #selector(rebuild),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        rebuild()
        audio.start()
    }

    // One click-through window per display.
    @objc private func rebuild() {
        windows.forEach { $0.close() }
        windows = []; renderers = []
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        for screen in NSScreen.screens {
            let renderer: Renderer
            do { renderer = try Renderer(device: device, audio: audio) }
            catch { NSLog("Metal failed: \(error)"); return }
            let w = NSWindow(contentRect: screen.frame, styleMask: .borderless,
                             backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false
            w.ignoresMouseEvents = true
            w.hasShadow = false
            w.isOpaque = false
            w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            let view = MTKView(frame: NSRect(origin: .zero, size: screen.frame.size), device: device)
            view.autoResizeDrawable = false
            view.drawableSize = screen.frame.size   // 1x resolution saves GPU on Retina
            view.preferredFramesPerSecond = 60
            view.delegate = renderer
            w.contentView = view
            windows.append(w); renderers.append(renderer)
        }
        apply()
    }

    private func apply() {
        let desktop = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))
        for w in windows {
            w.level = overlay ? .floating : desktop
            w.alphaValue = overlay ? 0.3 : 1
            (w.contentView as? MTKView)?.isPaused = paused
            w.orderFrontRegardless()   // shows without stealing focus
        }
    }

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: Selector?,
                     tag: Int = 0, on: Bool = false) -> NSMenuItem {
        let i = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
        i.target = self; i.tag = tag; i.state = on ? .on : .off
        return i
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if AVCaptureDevice.authorizationStatus(for: .audio) == .denied {
            add(menu, "Turn on microphone access…", #selector(openPrivacy))
        }
        add(menu, paused ? "Resume ♡" : "Pause", #selector(togglePause))
        add(menu, "Overlay mode", #selector(toggleOverlay), on: overlay)
        let themeMenu = NSMenu(), sensMenu = NSMenu()
        for (n, name) in themes.enumerated() {
            add(themeMenu, name, #selector(pickTheme), tag: n, on: Settings.theme == n)
        }
        for (n, s) in sens.enumerated() {
            add(sensMenu, s.0, #selector(pickSens), tag: n, on: Settings.sensitivity == s.1)
        }
        add(menu, "Theme", nil).submenu = themeMenu
        add(menu, "Sensitivity", nil).submenu = sensMenu
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit BlushBeats", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    @objc private func togglePause() {
        paused.toggle()
        if paused { audio.stop() } else { audio.start() }
        apply()
    }
    @objc private func toggleOverlay() { overlay.toggle(); apply() }
    @objc private func pickTheme(_ i: NSMenuItem) { Settings.theme = i.tag }
    @objc private func pickSens(_ i: NSMenuItem) { Settings.sensitivity = sens[i.tag].1 }
    @objc private func openPrivacy() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
