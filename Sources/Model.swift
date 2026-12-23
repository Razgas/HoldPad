import Foundation
import CoreGraphics

// MARK: Actions

enum ActionKind: String, Codable, CaseIterable, Identifiable {
    case none
    case playPause, nextTrack, previousTrack, mute
    case missionControl, appWindows, showDesktop, lockScreen, lastApp
    case openApp, openLink, runShortcut
    case copy, paste, cut, undo, redo, selectAll
    case newTab, closeTab, nextTab, previousTab, back, forward, reload
    case minimize, fullScreen, spotlight, screenshot, desktopLeft, desktopRight
    case keystroke, typeText
    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return "Nothing"
        case .playPause: return "Play / Pause"
        case .nextTrack: return "Next Track"
        case .previousTrack: return "Previous Track"
        case .mute: return "Mute"
        case .missionControl: return "Mission Control"
        case .appWindows: return "App Windows"
        case .showDesktop: return "Show Desktop"
        case .lockScreen: return "Lock Screen"
        case .lastApp: return "Switch to Last App"
        case .openApp: return "Open App, File or Folder…"
        case .openLink: return "Open Link…"
        case .runShortcut: return "Run a Shortcut…"
        case .copy: return "Copy"
        case .paste: return "Paste"
        case .cut: return "Cut"
        case .undo: return "Undo"
        case .redo: return "Redo"
        case .selectAll: return "Select All"
        case .newTab: return "New Tab"
        case .closeTab: return "Close Tab"
        case .nextTab: return "Next Tab"
        case .previousTab: return "Previous Tab"
        case .back: return "Back"
        case .forward: return "Forward"
        case .reload: return "Reload"
        case .minimize: return "Minimize"
        case .fullScreen: return "Full Screen"
        case .spotlight: return "Spotlight"
        case .screenshot: return "Screenshot Area"
        case .desktopLeft: return "Desktop to the Left"
        case .desktopRight: return "Desktop to the Right"
        case .keystroke: return "Keyboard Shortcut…"
        case .typeText: return "Type Text…"
        }
    }

    var symbol: String {
        switch self {
        case .none: return "circle.dashed"
        case .playPause: return "playpause.fill"
        case .nextTrack: return "forward.fill"
        case .previousTrack: return "backward.fill"
        case .mute: return "speaker.slash.fill"
        case .missionControl: return "rectangle.3.group"
        case .appWindows: return "macwindow.on.rectangle"
        case .showDesktop: return "menubar.dock.rectangle"
        case .lockScreen: return "lock.fill"
        case .lastApp: return "arrow.left.arrow.right"
        case .openApp: return "app.fill"
        case .openLink: return "link"
        case .runShortcut: return "square.stack.3d.up.fill"
        case .copy: return "doc.on.doc"
        case .paste: return "doc.on.clipboard"
        case .cut: return "scissors"
        case .undo: return "arrow.uturn.backward"
        case .redo: return "arrow.uturn.forward"
        case .selectAll: return "selection.pin.in.out"
        case .newTab: return "plus.square.on.square"
        case .closeTab: return "xmark.square"
        case .nextTab: return "chevron.right.2"
        case .previousTab: return "chevron.left.2"
        case .back: return "chevron.left"
        case .forward: return "chevron.right"
        case .reload: return "arrow.clockwise"
        case .minimize: return "minus.square"
        case .fullScreen: return "arrow.up.left.and.arrow.down.right"
        case .spotlight: return "magnifyingglass"
        case .screenshot: return "camera.viewfinder"
        case .desktopLeft: return "arrow.left.square"
        case .desktopRight: return "arrow.right.square"
        case .keystroke: return "keyboard"
        case .typeText: return "character.cursor.ibeam"
        }
    }

    /// These press keys on the user's behalf, which macOS only allows with its control permission.
    var needsPermission: Bool {
        keyCombo != nil || self == .keystroke || self == .typeText
    }

    var keyCombo: KeyCombo? {
        let c = CGEventFlags.maskCommand, s = CGEventFlags.maskShift, t = CGEventFlags.maskControl
        switch self {
        case .copy: return KeyCombo(8, c)
        case .paste: return KeyCombo(9, c)
        case .cut: return KeyCombo(7, c)
        case .undo: return KeyCombo(6, c)
        case .redo: return KeyCombo(6, [c, s])
        case .selectAll: return KeyCombo(0, c)
        case .newTab: return KeyCombo(17, c)
        case .closeTab: return KeyCombo(13, c)
        case .nextTab: return KeyCombo(48, t)
        case .previousTab: return KeyCombo(48, [t, s])
        case .back: return KeyCombo(33, c)
        case .forward: return KeyCombo(30, c)
        case .reload: return KeyCombo(15, c)
        case .minimize: return KeyCombo(46, c)
        case .fullScreen: return KeyCombo(3, [c, t])
        case .spotlight: return KeyCombo(49, c)
        case .screenshot: return KeyCombo(21, [c, s])
        case .desktopLeft: return KeyCombo(123, [t, .maskSecondaryFn, .maskNumericPad])
        case .desktopRight: return KeyCombo(124, [t, .maskSecondaryFn, .maskNumericPad])
        default: return nil
        }
    }

    static let groups: [(String, [ActionKind])] = [
        ("Music", [.playPause, .nextTrack, .previousTrack, .mute]),
        ("Mac", [.missionControl, .appWindows, .showDesktop, .lockScreen, .lastApp]),
        ("Open", [.openApp, .openLink, .runShortcut]),
        ("Editing (needs permission)", [.copy, .paste, .cut, .undo, .redo, .selectAll]),
        ("Tabs & windows (needs permission)", [.newTab, .closeTab, .nextTab, .previousTab, .back, .forward, .reload,
                                               .minimize, .fullScreen, .spotlight, .screenshot, .desktopLeft, .desktopRight]),
        ("Keys (needs permission)", [.keystroke, .typeText]),
    ]
}

struct KeyCombo: Codable, Equatable {
    var key: UInt16
    var flags: UInt64
    var label: String?
    init(_ key: UInt16, _ flags: CGEventFlags, label: String? = nil) {
        self.key = key; self.flags = flags.rawValue; self.label = label
    }
}

struct PadAction: Codable, Equatable {
    var kind: ActionKind = .none
    var value: String = ""
    var combo: KeyCombo? = nil
    var width: Double? = nil      // share of the top strip, compared with its neighbours (1 = normal)
    init(_ kind: ActionKind = .none, value: String = "") { self.kind = kind; self.value = value }

    var label: String {
        switch kind {
        case .openApp: return value.isEmpty ? "Open…" : ((value as NSString).lastPathComponent as NSString).deletingPathExtension
        case .openLink: return value.isEmpty ? "Link" : (URL(string: value)?.host ?? value)
        case .runShortcut: return value.isEmpty ? "Shortcut" : value
        case .keystroke: return combo?.label ?? "Shortcut keys"
        case .typeText: return "Type text"
        default: return kind.title
        }
    }
}

// MARK: Sliders

enum SliderKind: String, Codable, CaseIterable, Identifiable {
    case none, volume, brightness, keyboardLight, scroll, zoom, tabs, desktops, undoRedo
    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: return "Off"
        case .volume: return "Volume"
        case .brightness: return "Screen Brightness"
        case .keyboardLight: return "Keyboard Brightness"
        case .scroll: return "Scroll (needs permission)"
        case .zoom: return "Zoom (needs permission)"
        case .tabs: return "Switch Tabs (needs permission)"
        case .desktops: return "Switch Desktops (needs permission)"
        case .undoRedo: return "Undo / Redo (needs permission)"
        }
    }
    var shortTitle: String { title.replacingOccurrences(of: " (needs permission)", with: "") }
    var symbol: String {
        switch self {
        case .none: return "minus"
        case .volume: return "speaker.wave.2.fill"
        case .brightness: return "sun.max.fill"
        case .keyboardLight: return "light.max"
        case .scroll: return "arrow.up.arrow.down"
        case .zoom: return "plus.magnifyingglass"
        case .tabs: return "square.on.square"
        case .desktops: return "rectangle.split.3x1"
        case .undoRedo: return "arrow.uturn.backward"
        }
    }
    var isLevel: Bool { self == .volume || self == .brightness || self == .keyboardLight }
}

// MARK: Layouts and settings

struct PadLayout: Codable, Equatable {
    var left: SliderKind = .brightness
    var right: SliderKind = .volume
    var bottom: SliderKind = .none
    var buttons: [PadAction] = [PadAction(.previousTrack), PadAction(.playPause), PadAction(.nextTrack)]
    var drawEnabled = true

    static let templates: [(String, PadLayout)] = [
        ("Music and screen", PadLayout()),
        ("Browser", PadLayout(left: .tabs, right: .volume,
            buttons: [.init(.back), .init(.forward), .init(.reload), .init(.newTab), .init(.closeTab)])),
        ("Writing and editing", PadLayout(left: .undoRedo, right: .zoom,
            buttons: [.init(.cut), .init(.copy), .init(.paste), .init(.selectAll)])),
        ("Windows and desktops", PadLayout(left: .brightness, right: .volume, bottom: .desktops,
            buttons: [.init(.missionControl), .init(.appWindows), .init(.showDesktop), .init(.lastApp)])),
    ]
}

/// How much of the trackpad each part takes, as a share of its width or height. Shared by all layouts,
/// so the parts stay where your fingers expect them.
struct PadSizes: Codable, Equatable {
    var left = 0.15, right = 0.15, top = 0.20, bottom = 0.12
    var fullHeightSides = true
}

/// The one place that decides where each part is; touch handling and drawing both use it.
struct PadGeometry {
    let parts: [(zone: Zone, rect: CGRect)]      // 0…1, origin bottom-left

    init(_ l: PadLayout, _ s: PadSizes) {
        let left = l.left == .none ? 0 : s.left, right = l.right == .none ? 0 : s.right
        let top = l.buttons.isEmpty ? 0 : s.top, bottom = l.bottom == .none ? 0 : s.bottom
        let full = s.fullHeightSides
        var p: [(zone: Zone, rect: CGRect)] = []
        let sideHeight = full ? 1 : 1 - top
        if left > 0 { p.append((.left, CGRect(x: 0, y: 0, width: left, height: sideHeight))) }
        if right > 0 { p.append((.right, CGRect(x: 1 - right, y: 0, width: right, height: sideHeight))) }
        if top > 0 {
            var x = full ? left : 0
            let room = full ? 1 - left - right : 1
            let weights = l.buttons.map { max(0.1, $0.width ?? 1) }, total = weights.reduce(0, +)
            for (i, w) in weights.enumerated() {
                let width = room * w / total
                p.append((.button(i), CGRect(x: x, y: 1 - top, width: width, height: top)))
                x += width
            }
        }
        if bottom > 0 { p.append((.bottom, CGRect(x: left, y: 0, width: 1 - left - right, height: bottom))) }
        parts = p
    }

    func zone(at p: CGPoint) -> Zone {
        // Readings at the very rim can fall slightly outside 0…1.
        let q = CGPoint(x: min(0.9999, max(0, p.x)), y: min(0.9999, max(0, p.y)))
        return parts.first { $0.rect.contains(q) }?.zone ?? .middle
    }
}

struct AppLayout: Codable, Equatable, Identifiable {
    var bundleID: String
    var name: String
    var layout: PadLayout
    var id: String { bundleID }
}

struct PadShape: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var action: PadAction
    var enabled = true
    var samples: [[CGPoint]]
}

enum HoldKey: Int, Codable, CaseIterable, Identifiable {
    case rightCommand = 54, rightOption = 61, rightShift = 60, leftOption = 58, leftControl = 59, leftCommand = 55, fn = 63
    case eitherCommand = 1000, eitherOption = 1001, eitherShift = 1002      // not key codes: these stand for two keys
    static let allCases: [HoldKey] = [.eitherCommand, .rightCommand, .leftCommand, .eitherOption, .rightOption, .leftOption,
                                      .eitherShift, .rightShift, .leftControl, .fn]
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .eitherCommand: return "Either ⌘ Command"
        case .eitherOption: return "Either ⌥ Option"
        case .eitherShift: return "Either ⇧ Shift"
        case .rightCommand: return "Right ⌘ Command"
        case .rightOption: return "Right ⌥ Option"
        case .rightShift: return "Right ⇧ Shift"
        case .leftOption: return "Left ⌥ Option"
        case .leftControl: return "Left ⌃ Control"
        case .leftCommand: return "Left ⌘ Command"
        case .fn: return "fn / 🌐"
        }
    }
    var keyCodes: [CGKeyCode] {
        switch self {
        case .eitherCommand: return [55, 54]
        case .eitherOption: return [58, 61]
        case .eitherShift: return [56, 60]
        default: return [CGKeyCode(rawValue)]
        }
    }
    /// Left/right-specific bits in the modifier flags (IOLLEvent.h NX_DEVICE…KEYMASK).
    var deviceBits: UInt64 {
        switch self {
        case .leftControl: return 0x1
        case .rightShift: return 0x4
        case .leftCommand: return 0x8
        case .rightCommand: return 0x10
        case .leftOption: return 0x20
        case .rightOption: return 0x40
        case .fn: return 0x800000
        case .eitherCommand: return 0x8 | 0x10
        case .eitherOption: return 0x20 | 0x40
        case .eitherShift: return 0x2 | 0x4
        }
    }
    func matches(flags: UInt64) -> Bool { flags & deviceBits != 0 }
    var isDown: Bool {
        keyCodes.contains { CGEventSource.keyState(.hidSystemState, key: $0) }
            || matches(flags: CGEventSource.flagsState(.hidSystemState).rawValue)
    }
}

enum HUDPlace: String, Codable, CaseIterable, Identifiable {
    case bottom, pointer, hidden
    var id: String { rawValue }
    var title: String {
        switch self { case .bottom: return "Bottom of the screen"; case .pointer: return "Beside the pointer"; case .hidden: return "Don't show" }
    }
}

struct Config: Codable, Equatable {
    var enabled = true
    var holdKey: HoldKey = .rightCommand
    var hud: HUDPlace = .bottom
    var haptics = true
    var menuBarIcon = true
    var sensitivity = 1.0
    var sizes = PadSizes()
    var layout = PadLayout()
    var appLayouts: [AppLayout] = []
    var shapes: [PadShape] = Config.starterShapes

    func layout(for bundleID: String?) -> PadLayout {
        appLayouts.first { $0.bundleID == bundleID }?.layout ?? layout
    }

    static var starterShapes: [PadShape] {
        let circle = (0...40).map { i -> CGPoint in
            let a = Double(i) / 40 * 2 * .pi + .pi / 2
            return CGPoint(x: cos(a), y: sin(a))
        }
        let v = [CGPoint(x: 0, y: 1), CGPoint(x: 0.5, y: 0), CGPoint(x: 1, y: 1)]
        let caret = v.map { CGPoint(x: $0.x, y: 1 - $0.y) }
        return [
            PadShape(name: "Circle", action: .init(.missionControl), samples: [circle]),
            PadShape(name: "V", action: .init(.showDesktop), samples: [v, v.reversed()]),
            PadShape(name: "Caret ^", action: .init(.appWindows), samples: [caret, caret.reversed()]),
        ]
    }
}

extension Config {
    /// Settings saved by an older version lack the newer entries; those get their defaults.
    init(from d: Decoder) throws {
        self.init()
        let c = try d.container(keyedBy: CodingKeys.self)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? enabled
        holdKey = try c.decodeIfPresent(HoldKey.self, forKey: .holdKey) ?? holdKey
        hud = try c.decodeIfPresent(HUDPlace.self, forKey: .hud) ?? hud
        haptics = try c.decodeIfPresent(Bool.self, forKey: .haptics) ?? haptics
        menuBarIcon = try c.decodeIfPresent(Bool.self, forKey: .menuBarIcon) ?? menuBarIcon
        sensitivity = try c.decodeIfPresent(Double.self, forKey: .sensitivity) ?? sensitivity
        sizes = try c.decodeIfPresent(PadSizes.self, forKey: .sizes) ?? sizes
        layout = try c.decodeIfPresent(PadLayout.self, forKey: .layout) ?? layout
        appLayouts = try c.decodeIfPresent([AppLayout].self, forKey: .appLayouts) ?? appLayouts
        shapes = try c.decodeIfPresent([PadShape].self, forKey: .shapes) ?? shapes
    }
}

final class Store: ObservableObject {
    static let shared = Store()
    @Published var config: Config { didSet { if config != oldValue && !reloading { save() } } }
    let url: URL
    private(set) var loadProblem: String?
    private var reloading = false
    private var token: NSObjectProtocol?

    init(url: URL? = nil) {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        self.url = url ?? base.appendingPathComponent("HoldPad/config.json")
        config = Config()
        if url == nil { token = AppLink.on("config") { [weak self] i in if i["pid"] as? Int != Int(getpid()) { self?.reload() } } }
        guard let data = try? Data(contentsOf: self.url) else { return }
        do { config = try JSONDecoder().decode(Config.self, from: data) }
        catch {
            // Never silently overwrite settings we could not read.
            let backup = self.url.deletingPathExtension().appendingPathExtension("unreadable-\(Int(Date().timeIntervalSince1970)).json")
            try? data.write(to: backup)
            loadProblem = "Settings could not be read; a copy was kept at \(backup.path)"
            NSLog("HoldPad: %@", loadProblem!)
        }
    }

    /// The app and its page in System Settings both edit the file; each takes over what the other saved.
    private func reload() {
        guard let data = try? Data(contentsOf: url), let new = try? JSONDecoder().decode(Config.self, from: data), new != config else { return }
        reloading = true; config = new; reloading = false
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]
            try e.encode(config).write(to: url, options: .atomic)
            if token != nil { AppLink.post("config", ["pid": Int(getpid())]) }
        } catch { NSLog("HoldPad: could not save settings: %@", "\(error)") }
    }
}
