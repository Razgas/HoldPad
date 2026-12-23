import AppKit
import CoreAudio
import AudioToolbox

private func symbol<T>(_ path: String, _ name: String, _ type: T.Type) -> T? {
    guard let h = dlopen(path, RTLD_NOW), let s = dlsym(h, name) else { return nil }
    return unsafeBitCast(s, to: type)
}
private let frameworks = "/System/Library/PrivateFrameworks/"

// MARK: Levels

enum Volume {
    private static var device: AudioDeviceID? {
        var id = AudioDeviceID(0), size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var a = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        return AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id) == noErr && id != 0 ? id : nil
    }
    private static func address(_ s: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: s, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
    }
    static var level: Float? {
        get {
            guard let d = device else { return nil }
            var a = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume), v = Float32(0), size = UInt32(4)
            return AudioObjectGetPropertyData(d, &a, 0, nil, &size, &v) == noErr ? v : nil
        }
        set {
            guard let d = device, var v = newValue else { return }
            var a = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
            AudioObjectSetPropertyData(d, &a, 0, nil, 4, &v)
        }
    }
    static var muted: Bool {
        get {
            guard let d = device else { return false }
            var a = address(kAudioDevicePropertyMute), v = UInt32(0), size = UInt32(4)
            return AudioObjectGetPropertyData(d, &a, 0, nil, &size, &v) == noErr && v != 0
        }
        set {
            guard let d = device else { return }
            var a = address(kAudioDevicePropertyMute), v: UInt32 = newValue ? 1 : 0
            AudioObjectSetPropertyData(d, &a, 0, nil, 4, &v)
        }
    }
}

enum Brightness {
    private typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private static let lib = frameworks + "DisplayServices.framework/DisplayServices"
    private static let get = symbol(lib, "DisplayServicesGetBrightness", Get.self)
    private static let set = symbol(lib, "DisplayServicesSetBrightness", Set.self)
    private static var display: CGDirectDisplayID {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), n: UInt32 = 0
        CGGetActiveDisplayList(16, &ids, &n)
        return ids.prefix(Int(n)).first { CGDisplayIsBuiltin($0) != 0 } ?? CGMainDisplayID()
    }
    static var level: Float? {
        get { var v: Float = 0; return get?(display, &v) == 0 ? v : nil }
        set { if let v = newValue { _ = set?(display, v) } }
    }
}

enum KeyboardLight {
    private static let client: NSObject? = {
        guard dlopen(frameworks + "CoreBrightness.framework/CoreBrightness", RTLD_NOW) != nil,
              let c = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else { return nil }
        return c.init()
    }()
    private static let keyboard: UInt64 = {
        let s = NSSelectorFromString("copyKeyboardBacklightIDs")
        guard let c = client, c.responds(to: s), let ids = c.perform(s)?.takeRetainedValue() as? [NSNumber] else { return 1 }
        return ids.first?.uint64Value ?? 1
    }()
    static var level: Float? {
        get {
            let s = NSSelectorFromString("brightnessForKeyboard:")
            guard let c = client, c.responds(to: s) else { return nil }
            typealias F = @convention(c) (NSObject, Selector, UInt64) -> Float
            return unsafeBitCast(c.method(for: s), to: F.self)(c, s, keyboard)
        }
        set {
            let s = NSSelectorFromString("setBrightness:forKeyboard:")
            guard let v = newValue, let c = client, c.responds(to: s) else { return }
            typealias F = @convention(c) (NSObject, Selector, Float, UInt64) -> Bool
            _ = unsafeBitCast(c.method(for: s), to: F.self)(c, s, v, keyboard)
        }
    }
}

// MARK: Running actions

enum Permission {
    static var granted: Bool { CGPreflightPostEventAccess() }
    static func openSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
}

final class Runner {
    static let shared = Runner()
    /// Tests set this so that nothing really happens.
    var intercept: ((String) -> Void)?
    private var recent: [NSRunningApplication] = []

    init() {
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            guard let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication, app.activationPolicy == .regular else { return }
            self?.recent.removeAll { $0 == app || $0.isTerminated }
            self?.recent.insert(app, at: 0)
        }
    }

    /// Returns nil when it ran, or a short reason when it could not.
    func run(_ a: PadAction) -> String? {
        if let intercept { intercept(a.kind.rawValue); return nil }
        if a.kind.needsPermission && !Permission.granted { return "Needs permission" }
        if let combo = a.kind.keyCombo { press(combo); return nil }
        switch a.kind {
        case .playPause: media(2, key: 16)
        case .nextTrack: media(4, key: 17)
        case .previousTrack: media(5, key: 18)
        case .mute: Volume.muted.toggle()
        case .missionControl: return dock("com.apple.expose.awake")
        case .appWindows: return dock("com.apple.expose.front.awake")
        case .showDesktop: return dock("com.apple.showdesktop.awake")
        case .lockScreen:
            typealias F = @convention(c) () -> Int32
            guard let f = symbol(frameworks + "login.framework/login", "SACLockScreenImmediate", F.self) else { return "Not available" }
            _ = f()
        case .lastApp:
            guard let app = recent.dropFirst().first(where: { !$0.isTerminated }), let url = app.bundleURL else { return "No other app yet" }
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        case .openApp:
            guard FileManager.default.fileExists(atPath: a.value) else { return "Not found" }
            NSWorkspace.shared.open(URL(fileURLWithPath: a.value))
        case .openLink:
            let text = a.value.contains(":") ? a.value : "https://" + a.value
            guard !a.value.isEmpty, let u = URL(string: text) else { return "Not a link" }
            NSWorkspace.shared.open(u)
        case .runShortcut:
            guard !a.value.isEmpty else { return "No shortcut chosen" }
            let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts"); p.arguments = ["run", a.value]
            do { try p.run() } catch { return "Could not run" }
        case .keystroke:
            guard let c = a.combo else { return "No keys set" }
            press(c)
        case .typeText: type(a.value)
        default: break
        }
        return nil
    }

    func press(_ c: KeyCombo) {
        if let intercept { intercept("key \(c.key)"); return }
        // A private source, so the key being held down is not mixed into the shortcut.
        let src = CGEventSource(stateID: .privateState)
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: src, virtualKey: c.key, keyDown: down)
            e?.flags = CGEventFlags(rawValue: c.flags)
            e?.post(tap: .cghidEventTap)
        }
    }

    func scroll(_ lines: Int32) {
        if let intercept { intercept("scroll \(lines)"); return }
        let e = CGEvent(scrollWheelEvent2Source: CGEventSource(stateID: .privateState), units: .line, wheelCount: 1, wheel1: lines, wheel2: 0, wheel3: 0)
        e?.flags = []
        e?.post(tap: .cghidEventTap)
    }

    private func type(_ text: String) {
        let src = CGEventSource(stateID: .privateState)
        for ch in text {
            let u = Array(String(ch).utf16)
            for down in [true, false] {
                let e = CGEvent(keyboardEventSource: src, virtualKey: 0, keyDown: down)
                e?.keyboardSetUnicodeString(stringLength: u.count, unicodeString: u)
                e?.flags = []
                e?.post(tap: .cghidEventTap)
            }
        }
    }

    private func dock(_ name: String) -> String? {
        typealias F = @convention(c) (CFString, Int32) -> Void
        guard let s = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CoreDockSendNotification") else { return "Not available" }
        unsafeBitCast(s, to: F.self)(name as CFString, 0)
        return nil
    }

    private func media(_ command: Int32, key: Int) {
        if Permission.granted {   // the real media key: works with every player
            for down in [true, false] {
                let data = (key << 16) | ((down ? 0xA : 0xB) << 8)
                NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: .init(rawValue: down ? 0xA00 : 0xB00), timestamp: 0,
                                   windowNumber: 0, context: nil, subtype: 8, data1: data, data2: -1)?.cgEvent?.post(tap: .cghidEventTap)
            }
            return
        }
        typealias F = @convention(c) (Int32, CFDictionary?) -> Bool
        _ = symbol(frameworks + "MediaRemote.framework/MediaRemote", "MRMediaRemoteSendCommand", F.self)?(command, nil)
    }
}
