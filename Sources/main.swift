import AppKit
import SwiftUI
import Combine
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let engine = Engine()
    lazy var hud = HUDController(engine.hud)
    private var item: NSStatusItem?
    private var window: NSWindow?
    private var link: LinkHost?
    private var bag: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ n: Notification) {
        engine.showHUD = { [weak self] in self?.hud.show() }
        engine.hideHUD = { [weak self] in self?.hud.hide() }
        TouchReader.shared.handler = { [weak self] in self?.engine.handle($0) }
        Store.shared.$config.sink { TouchReader.shared.configure(key: $0.holdKey, enabled: $0.enabled) }.store(in: &bag)
        TouchReader.shared.start()
        link = LinkHost(engine: engine)

        Store.shared.$config.map(\.menuBarIcon).removeDuplicates().sink { [weak self] in self?.showIcon($0) }.store(in: &bag)

        let nc = NSWorkspace.shared.notificationCenter
        nc.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.engine.finish(show: false); TouchReader.shared.stop()
        }
        nc.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { TouchReader.shared.start() }
        }
        let t = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { _ in TouchReader.shared.rescanIfChanged() }
        t.tolerance = 5

        if !UserDefaults.standard.bool(forKey: "welcomed") { UserDefaults.standard.set(true, forKey: "welcomed"); openSettings() }
    }
    private func showIcon(_ on: Bool) {
        if !on { if let item { NSStatusBar.system.removeStatusItem(item) }; item = nil; return }
        guard item == nil else { return }
        let i = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        i.button?.image = NSImage(systemSymbolName: "rectangle.and.hand.point.up.left.filled", accessibilityDescription: "HoldPad")
        let menu = NSMenu(); menu.delegate = self; i.menu = menu
        item = i
    }
    func applicationWillTerminate(_ n: Notification) { engine.finish(show: false); TouchReader.shared.stop() }
    /// Opening the app again (Spotlight, Finder) shows its settings, with or without the icon.
    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows: Bool) -> Bool { openSettings(); return false }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let c = Store.shared.config
        let hint = NSMenuItem(title: TouchReader.shared.deviceCount == 0 ? "No trackpad found" : "Hold \(c.holdKey.title) and use the trackpad", action: nil, keyEquivalent: "")
        hint.isEnabled = false; menu.addItem(hint); menu.addItem(.separator())
        let on = NSMenuItem(title: "Trackpad Controls On", action: #selector(toggle), keyEquivalent: ""); on.target = self; on.state = c.enabled ? .on : .off
        menu.addItem(on)
        let s = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ","); s.target = self; menu.addItem(s)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit HoldPad", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }
    @objc func toggle() { Store.shared.config.enabled.toggle() }
    @objc func openSettings() {
        // The page in System Settings; a window of our own only when that page is not installed.
        let pane = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/PreferencePanes/HoldPad.prefPane")
        if FileManager.default.fileExists(atPath: pane.path) { NSWorkspace.shared.open(pane); return }
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(store: .shared).frame(width: 560, height: 700)))
            w.title = "HoldPad"; w.styleMask = [.titled, .closable, .miniaturizable]; w.isReleasedWhenClosed = false; w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

let args = CommandLine.arguments
if args.contains("--selftest") { exit(SelfTest.run()) }
if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count { SelfTest.snapshot(to: args[i + 1]); exit(0) }
if args.contains("--listen") { SelfTest.listen() }
if args.contains("--login-on") || args.contains("--login-status") {
    if args.contains("--login-on") { do { try SMAppService.mainApp.register() } catch { print("error:", error.localizedDescription) } }
    let names: [SMAppService.Status: String] = [.enabled: "on", .notRegistered: "off", .requiresApproval: "needs approval in System Settings", .notFound: "not found"]
    print("open at login:", names[SMAppService.mainApp.status] ?? "unknown"); exit(0)
}
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
