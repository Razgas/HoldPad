import AppKit

enum Zone: Equatable { case left, right, bottom, button(Int), middle }

final class HUDModel: ObservableObject {
    @Published var layout = PadLayout()
    @Published var sizes = PadSizes()
    @Published var zone: Zone = .middle
    @Published var level: Double?
    @Published var trail: [CGPoint] = []       // 0…1, origin bottom-left
    @Published var message = ""
    @Published var symbol = ""
    @Published var failed = false
}

/// Turns finger movement into slider steps, button presses and shapes. Main thread only.
final class Engine {
    let hud = HUDModel()
    var config: () -> Config = { Store.shared.config }
    var frontmost: () -> String? = { NSWorkspace.shared.frontmostApplication?.bundleIdentifier }
    var runner = Runner.shared
    var pointer: PointerHold? = PointerHold()
    var tick: () -> Void = { TouchReader.shared.tick() }
    var showHUD: () -> Void = {}
    var hideHUD: () -> Void = {}
    /// While teaching a shape, strokes go here instead of running actions.
    var teach: (([CGPoint]) -> Void)?

    private struct Session {
        var zone: Zone, layout: PadLayout, size: CGSize, finger: Int32
        var start: CGPoint, last: CGPoint, startTime = Date()
        var path: [CGPoint] = []       // millimetres
        var level: Double?, carry = 0.0, engaged = false
    }
    private var s: Session?
    private var watchdog: Timer?
    private var lastFrame = Date()

    func handle(_ e: TouchEvent) {
        lastFrame = Date()
        switch e {
        case .began(let f, let size): begin(f, size)
        case .moved(let fingers): move(fingers)
        case .ended: end()
        case .cancelled: finish(show: false)
        }
    }

    private func begin(_ f: Finger, _ size: CGSize) {
        finish(show: false)
        let layout = config().layout(for: frontmost())
        let zone: Zone = teach != nil ? .middle : PadGeometry(layout, config().sizes).zone(at: f.pos)
        if zone == .middle && teach == nil && !layout.drawEnabled { return }
        var n = Session(zone: zone, layout: layout, size: size, finger: f.id, start: f.pos, last: f.pos)
        n.path = [mm(f.pos, size)]
        hud.layout = layout; hud.sizes = config().sizes; hud.zone = zone; hud.trail = []; hud.level = nil; hud.failed = false
        pointer?.hold(shield: zone != .middle)
        switch zone {
        case .left, .right, .bottom:
            let k = slider(zone, layout)
            n.level = read(k).map(Double.init)
            hud.level = n.level; hud.message = k.shortTitle; hud.symbol = k.symbol
            n.engaged = true; showHUD()
        case .button(let i):
            hud.message = layout.buttons[i].label; hud.symbol = layout.buttons[i].kind.symbol
            n.engaged = true; showHUD()
        case .middle: hud.message = ""; hud.symbol = ""
        }
        s = n
        // If touch frames stop arriving, the pointer must never stay frozen.
        watchdog = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self, Date().timeIntervalSince(self.lastFrame) > 0.75 else { return }
            self.finish(show: false)
        }
    }

    private func move(_ fingers: [Finger]) {
        guard var n = s else { return }
        guard fingers.count == 1, let f = fingers.first(where: { $0.id == n.finger }) else { finish(show: false); return }  // two fingers belong to macOS
        let was = n.last
        n.last = f.pos
        n.path.append(mm(f.pos, n.size))
        switch n.zone {
        case .left, .right: slide(&n, slider(n.zone, n.layout), f.pos.y - was.y, n.size.height)
        case .bottom: slide(&n, n.layout.bottom, f.pos.x - was.x, n.size.width)
        case .button: break
        case .middle:
            if !n.engaged, travelled(n) > 3 { n.engaged = true; showHUD() }
            if n.engaged { hud.trail.append(f.pos) }
        }
        if n.engaged { pointer?.pin() }
        s = n
    }

    private func slide(_ n: inout Session, _ k: SliderKind, _ delta: Double, _ length: Double) {
        let d = delta * config().sensitivity
        if k.isLevel {
            guard let old = n.level else { hud.failed = true; hud.message = "Not available here"; return }
            let new = min(1, max(0, old + d * 1.25))
            guard new != old else { return }
            n.level = new; hud.level = new
            write(k, Float(new))
            if Int(new * 16) != Int(old * 16) { feel() }
            return
        }
        guard runner.intercept != nil || Permission.granted else { hud.failed = true; hud.message = "Needs permission"; return }
        let step = k == .scroll ? 2.0 : (k == .desktops ? 18.0 : 8.0)       // millimetres per step
        n.carry += d * length
        while abs(n.carry) >= step {
            let up = n.carry > 0
            n.carry -= up ? step : -step
            switch k {
            case .scroll: runner.scroll(up ? 2 : -2)
            case .zoom: runner.press(up ? KeyCombo(24, .maskCommand) : KeyCombo(27, .maskCommand))
            case .tabs: _ = runner.run(.init(up ? .previousTab : .nextTab))
            case .desktops: _ = runner.run(.init(up ? .desktopRight : .desktopLeft))
            case .undoRedo: _ = runner.run(.init(up ? .redo : .undo))
            default: break
            }
            if k != .scroll { feel() }
        }
    }

    private func end() {
        guard let n = s else { finish(show: false); return }
        switch n.zone {
        case .button(let i):
            // A press, not a swipe that happened to start here.
            guard travelled(n) < 7, Date().timeIntervalSince(n.startTime) < 1, i < n.layout.buttons.count else { finish(show: false); return }
            perform(n.layout.buttons[i])
            finish(show: true)
        case .middle:
            guard Recognizer.length(n.path) > 18 else { finish(show: false); return }   // a tap stays a normal click
            if let teach { teach(n.path); finish(show: true); return }
            if let m = Recognizer.match(n.path, in: config().shapes) { perform(m.action) }
            else { hud.message = "No matching shape"; hud.symbol = "questionmark"; hud.failed = true }
            finish(show: true)
        default: finish(show: true)
        }
    }

    private func perform(_ a: PadAction) {
        hud.message = a.label; hud.symbol = a.kind.symbol
        if let problem = runner.run(a) { hud.failed = true; hud.message = "\(a.label): \(problem)" } else { feel() }
    }

    func finish(show: Bool) {
        watchdog?.invalidate(); watchdog = nil
        s = nil
        pointer?.release()
        hideHUD()
    }

    private func feel() { if config().haptics { tick() } }
    private func mm(_ p: CGPoint, _ size: CGSize) -> CGPoint { CGPoint(x: p.x * size.width, y: p.y * size.height) }
    private func travelled(_ n: Session) -> Double {
        let a = n.path[0]; return n.path.map { hypot($0.x - a.x, $0.y - a.y) }.max() ?? 0
    }
    private func slider(_ z: Zone, _ l: PadLayout) -> SliderKind { z == .left ? l.left : z == .right ? l.right : l.bottom }

    private func read(_ k: SliderKind) -> Float? {
        switch k { case .volume: return Volume.level; case .brightness: return Brightness.level; case .keyboardLight: return KeyboardLight.level; default: return nil }
    }
    private func write(_ k: SliderKind, _ v: Float) {
        if let i = runner.intercept { i("\(k.rawValue) \(v)"); return }
        switch k {
        case .volume: Volume.level = v; if v > 0, Volume.muted { Volume.muted = false }
        case .brightness: Brightness.level = v
        case .keyboardLight: KeyboardLight.level = v
        default: break
        }
    }
}

/// Keeps the pointer where it is while the pad is in use, without any special permission.
final class PointerHold {
    private var point: CGPoint?
    private var shield: NSPanel?
    private var dropShield: DispatchWorkItem?

    func hold(shield wanted: Bool) {
        point = CGEvent(source: nil)?.location
        CGAssociateMouseAndMouseCursorPosition(0)
        if wanted { raiseShield() }
    }
    func pin() { if let point { CGWarpMouseCursorPosition(point) } }
    func release() {
        guard point != nil else { return }
        point = nil
        CGAssociateMouseAndMouseCursorPosition(1)
        // Tap to click fires a moment after the finger lifts, so the shield stays up a little longer.
        let w = DispatchWorkItem { [weak self] in self?.shield?.orderOut(nil) }
        dropShield = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: w)
    }

    /// An invisible window under the pointer that swallows the click a tap on a button would cause.
    private func raiseShield() {
        dropShield?.cancel()
        let p = shield ?? {
            let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.level = .screenSaver; p.isOpaque = false; p.hasShadow = false
            p.backgroundColor = NSColor.black.withAlphaComponent(0.005)
            p.ignoresMouseEvents = false
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            shield = p; return p
        }()
        let m = NSEvent.mouseLocation
        p.setFrame(NSRect(x: m.x - 60, y: m.y - 60, width: 120, height: 120), display: true)
        p.orderFrontRegardless()
    }
}
