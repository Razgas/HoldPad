import AppKit
import ServiceManagement

/// The settings page runs inside System Settings, in another process. It edits the settings file itself and
/// asks the running app for everything only the app can do. The messages carry no private data.
enum AppLink {
    static let appID = "local.holdpad"
    static func post(_ name: String, _ info: [String: Any] = [:]) {
        DistributedNotificationCenter.default().postNotificationName(.init("\(appID).\(name)"), object: nil, userInfo: info, deliverImmediately: true)
    }
    static func on(_ name: String, _ run: @escaping ([AnyHashable: Any]) -> Void) -> NSObjectProtocol {
        DistributedNotificationCenter.default().addObserver(forName: .init("\(appID).\(name)"), object: nil, queue: .main) { run($0.userInfo ?? [:]) }
    }
}

/// The settings page's side: what the app last said about itself.
final class AppStatus: ObservableObject {
    @Published private(set) var running = true
    @Published private(set) var granted = false
    @Published private(set) var login = false
    @Published private(set) var loginError = ""
    private var token: NSObjectProtocol?

    init() {
        token = AppLink.on("status") { [weak self] i in
            guard let self else { return }
            let g = i["granted"] as? Bool ?? false, l = i["login"] as? Bool ?? false, e = i["loginError"] as? String ?? ""
            if granted != g { granted = g }
            if login != l { login = l }
            if loginError != e { loginError = e }
        }
        refresh()
    }
    deinit { if let token { DistributedNotificationCenter.default().removeObserver(token) } }

    func refresh() {
        let r = !NSRunningApplication.runningApplications(withBundleIdentifier: AppLink.appID).isEmpty
        if running != r { running = r }
        if r { AppLink.post("ask") }
    }
    func openApp() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: AppLink.appID) else { NSSound.beep(); return }
        let c = NSWorkspace.OpenConfiguration(); c.activates = false
        NSWorkspace.shared.openApplication(at: url, configuration: c)
    }
}

/// The app's side: answers the settings page.
final class LinkHost {
    private var tokens: [NSObjectProtocol] = []
    private var loginError = ""
    private var teachEnds: DispatchWorkItem?

    init(engine: Engine) {
        tokens = [
            AppLink.on("ask") { [weak self] _ in self?.sendStatus() },
            AppLink.on("login") { [weak self] i in
                guard let self, let on = i["on"] as? Bool else { return }
                do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }; loginError = "" }
                catch { loginError = error.localizedDescription }
                sendStatus()
            },
            // The page repeats this while someone is teaching a shape. If it goes away, the pad works as usual again.
            AppLink.on("teach") { [weak self, weak engine] i in
                guard let self, let engine else { return }
                teachEnds?.cancel(); teachEnds = nil
                guard i["on"] as? Bool == true else { engine.teach = nil; return }
                engine.teach = { s in AppLink.post("stroke", ["x": s.map { Double($0.x) }, "y": s.map { Double($0.y) }]) }
                let w = DispatchWorkItem { [weak engine] in engine?.teach = nil }
                teachEnds = w
                DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: w)
            },
            AppLink.on("quit") { _ in NSApp.terminate(nil) },
        ]
    }
    private func sendStatus() {
        AppLink.post("status", ["granted": Permission.granted, "login": SMAppService.mainApp.status == .enabled, "loginError": loginError])
    }
}
