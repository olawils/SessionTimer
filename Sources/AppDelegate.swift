import AppKit
import SwiftUI

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSMenuItemValidation {
    private static var retained: AppDelegate?

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        retained = delegate
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
    }

    private var model: TimerModel!
    private var window: NSWindow!
    private var statusItem: NSStatusItem?
    private var didAutoFullScreen = false
    private var lastStatusTitle = ""

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Our own Cmd+F item replaces AppKit's automatic "Enter Full Screen".
        UserDefaults.standard.set(false, forKey: "NSFullScreenMenuItemEverywhere")

        model = TimerModel()
        NSApp.mainMenu = buildMainMenu()
        makeWindow()

        model.onUpdate = { [weak self] in self?.updateStatusTitle() }
        model.onMenuBarSettingChange = { [weak self] in self?.syncStatusItem() }
        syncStatusItem()

        // Go full screen the first time the app is actually in front, so a
        // background launch (open -g) never switches the user's Space.
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.enterFullScreenOnce() }
        }
        if NSApp.isActive { enterFullScreenOnce() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.save()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showTimer(nil)
        return true
    }

    // MARK: - Window

    private func makeWindow() {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 960, height: 540),
                         styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                         backing: .buffered, defer: false)
        w.title = "Session Timer"
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.backgroundColor = .black
        w.appearance = NSAppearance(named: .darkAqua)
        w.collectionBehavior = [.fullScreenPrimary]
        w.isReleasedWhenClosed = false
        w.minSize = NSSize(width: 360, height: 200)
        w.contentView = NSHostingView(rootView: TimerFaceView(model: model) { [weak self] visible in
            self?.setWindowButtonsVisible(visible)
        })
        w.center()
        w.setFrameAutosaveName("SessionTimerWindow")
        window = w
        setWindowButtonsVisible(false)
        w.orderFront(nil)
    }

    private func setWindowButtonsVisible(_ visible: Bool) {
        for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            window?.standardWindowButton(kind)?.isHidden = !visible
        }
    }

    private func enterFullScreenOnce() {
        guard !didAutoFullScreen, let window else { return }
        didAutoFullScreen = true
        if !window.isVisible { window.makeKeyAndOrderFront(nil) }
        if !window.styleMask.contains(.fullScreen) { window.toggleFullScreen(nil) }
    }

    // MARK: - Actions

    @objc func showTimer(_ sender: Any?) {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    @objc func toggleRun(_ sender: Any?) { model.toggleRun() }
    @objc func reset(_ sender: Any?) { model.reset() }
    @objc func countUpMode(_ sender: Any?) { model.setMode(.countUp) }
    @objc func countdownMode(_ sender: Any?) { model.setMode(.countdown) }
    @objc func toggleBlink(_ sender: Any?) { model.blinkColons.toggle() }
    @objc func toggleMenuBarItem(_ sender: Any?) { model.showInMenuBar.toggle() }
    @objc func toggleTimerFullScreen(_ sender: Any?) {
        if !window.isVisible { window.makeKeyAndOrderFront(nil) }
        window.toggleFullScreen(nil)
    }
    @objc func preset(_ sender: NSMenuItem) { model.setCountdown(hours: sender.tag, minutes: 0) }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(toggleRun(_:)): item.title = model.isRunning ? "Pause" : "Start"
        case #selector(countUpMode(_:)): item.state = model.mode == .countUp ? .on : .off
        case #selector(countdownMode(_:)): item.state = model.mode == .countdown ? .on : .off
        case #selector(toggleBlink(_:)): item.state = model.blinkColons ? .on : .off
        case #selector(toggleMenuBarItem(_:)): item.state = model.showInMenuBar ? .on : .off
        case #selector(toggleTimerFullScreen(_:)):
            item.title = window.styleMask.contains(.fullScreen) ? "Exit Full Screen" : "Enter Full Screen"
        case #selector(preset(_:)):
            item.state = model.countdownHours == item.tag && model.countdownMinutes == 0 ? .on : .off
        default: break
        }
        return true
    }

    // MARK: - Menu bar item

    private func syncStatusItem() {
        if model.showInMenuBar, statusItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            item.button?.font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            item.menu = buildStatusMenu()
            statusItem = item
            lastStatusTitle = ""
            updateStatusTitle()
        } else if !model.showInMenuBar, let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    private func updateStatusTitle() {
        guard let button = statusItem?.button else { return }
        let dim = !model.isRunning || model.isHeld
        if button.appearsDisabled != dim { button.appearsDisabled = dim }
        let title = model.timeString
        guard title != lastStatusTitle else { return }
        lastStatusTitle = title
        button.title = title
    }

    private func buildStatusMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(item("Show Timer", #selector(showTimer(_:))))
        menu.addItem(item("Start", #selector(toggleRun(_:))))
        menu.addItem(item("Reset", #selector(reset(_:))))
        menu.addItem(.separator())
        menu.addItem(item("Count Up", #selector(countUpMode(_:))))
        menu.addItem(item("Countdown", #selector(countdownMode(_:))))
        menu.addItem(.separator())
        menu.addItem(item("Show in Menu Bar", #selector(toggleMenuBarItem(_:))))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Session Timer", action: #selector(NSApplication.terminate(_:)), keyEquivalent: ""))
        return menu
    }

    // MARK: - Main menu

    private func item(_ title: String, _ action: Selector, _ key: String = "",
                      _ mods: NSEvent.ModifierFlags = .command, tag: Int = 0) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.keyEquivalentModifierMask = mods
        i.target = self
        i.tag = tag
        return i
    }

    private func buildMainMenu() -> NSMenu {
        let main = NSMenu()

        let appMenu = NSMenu()
        appMenu.addItem(NSMenuItem(title: "About Session Timer",
                                   action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: ""))
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: "Hide Session Timer", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"))
        let hideOthers = NSMenuItem(title: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(hideOthers)
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: "Quit Session Timer", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        main.addItem(submenu("Session Timer", appMenu))

        let timerMenu = NSMenu(title: "Timer")
        timerMenu.addItem(item("Start", #selector(toggleRun(_:)), " ", []))
        timerMenu.addItem(item("Reset", #selector(reset(_:)), "r"))
        timerMenu.addItem(.separator())
        timerMenu.addItem(item("Count Up", #selector(countUpMode(_:)), "1"))
        timerMenu.addItem(item("Countdown", #selector(countdownMode(_:)), "2"))
        let presets = NSMenu(title: "Countdown Length")
        for h in [1, 2, 4, 6] {
            presets.addItem(item("\(h) hour\(h == 1 ? "" : "s")", #selector(preset(_:)), tag: h))
        }
        timerMenu.addItem(submenu("Countdown Length", presets))
        main.addItem(submenu("Timer", timerMenu))

        let viewMenu = NSMenu(title: "View")
        viewMenu.addItem(item("Enter Full Screen", #selector(toggleTimerFullScreen(_:)), "f"))
        viewMenu.addItem(.separator())
        viewMenu.addItem(item("Blink Colons", #selector(toggleBlink(_:))))
        viewMenu.addItem(item("Show in Menu Bar", #selector(toggleMenuBarItem(_:))))
        main.addItem(submenu("View", viewMenu))

        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(item("Show Timer", #selector(showTimer(_:)), "0"))
        windowMenu.addItem(NSMenuItem(title: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"))
        windowMenu.addItem(NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        main.addItem(submenu("Window", windowMenu))
        NSApp.windowsMenu = windowMenu

        return main
    }

    private func submenu(_ title: String, _ menu: NSMenu) -> NSMenuItem {
        menu.title = title
        let i = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        i.submenu = menu
        return i
    }
}
