import AppKit

struct Finger { var id: Int32; var pos: CGPoint }   // 0…1, origin bottom-left

enum TouchEvent {
    case began(Finger, size: CGSize)
    case moved([Finger])
    case ended
    case cancelled
}

/// Reads raw finger positions through Apple's private MultitouchSupport framework.
/// Only touches that start while the hold key is down leave this class; others are dropped at once.
final class TouchReader {
    static let shared = TouchReader()
    typealias Device = UnsafeMutableRawPointer
    private typealias Callback = @convention(c) (Device?, UnsafeMutableRawPointer?, Int32, Double, Int32) -> Int32

    private struct State { var down = false; var live = false; var size: CGSize }
    private let lock = NSLock()
    private var states: [Device: State] = [:]
    private var key: HoldKey = .rightCommand
    private var enabled = true
    private var list: CFArray?          // keeps the devices alive
    private var devices: [Device] = []
    private var actuators: [Device: CFTypeRef] = [:]
    private var lastDevice: Device?
    private(set) var frames = 0
    var handler: ((TouchEvent) -> Void)?
    var deviceCount: Int { devices.count }

    private static func fn<T>(_ n: String, _ t: T.Type) -> T? {
        guard let h = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW), let s = dlsym(h, n) else { return nil }
        return unsafeBitCast(s, to: t)
    }
    private let createList = fn("MTDeviceCreateList", (@convention(c) () -> Unmanaged<CFArray>?).self)
    private let register = fn("MTRegisterContactFrameCallback", (@convention(c) (Device, Callback) -> Void).self)
    private let unregister = fn("MTUnregisterContactFrameCallback", (@convention(c) (Device, Callback) -> Void).self)
    private let startDevice = fn("MTDeviceStart", (@convention(c) (Device, Int32) -> Int32).self)
    private let stopDevice = fn("MTDeviceStop", (@convention(c) (Device) -> Int32).self)
    private let surface = fn("MTDeviceGetSensorSurfaceDimensions", (@convention(c) (Device, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32).self)
    private let deviceID = fn("MTDeviceGetDeviceID", (@convention(c) (Device, UnsafeMutablePointer<UInt64>) -> Int32).self)
    private let actuatorCreate = fn("MTActuatorCreateFromDeviceID", (@convention(c) (UInt64) -> Unmanaged<CFTypeRef>?).self)
    private let actuatorOpen = fn("MTActuatorOpen", (@convention(c) (CFTypeRef) -> Int32).self)
    private let actuate = fn("MTActuatorActuate", (@convention(c) (CFTypeRef, Int32, UInt32, Float, Float) -> Int32).self)

    private static let callback: Callback = { dev, data, n, _, _ in
        if let dev { TouchReader.shared.frame(dev, data, Int(n)) }
        return 0
    }

    func configure(key: HoldKey, enabled: Bool) { lock.lock(); self.key = key; self.enabled = enabled; lock.unlock() }

    private func find() -> (CFArray, [(Device, CGSize)])? {
        guard let l = createList?()?.takeRetainedValue() else { return nil }
        var out: [(Device, CGSize)] = []
        for i in 0..<CFArrayGetCount(l) {
            guard let raw = CFArrayGetValueAtIndex(l, i) else { continue }
            let d = UnsafeMutableRawPointer(mutating: raw)
            var w: Int32 = 0, h: Int32 = 0
            _ = surface?(d, &w, &h)              // hundredths of a millimetre
            // The Touch Bar is also a multitouch device (8 mm tall): leave it alone.
            if h > 3000 { out.append((d, CGSize(width: Double(w) / 100, height: Double(h) / 100))) }
        }
        return (l, out)
    }

    func start() {
        stop()
        guard let (l, found) = find() else { return }
        list = l
        lock.lock(); for (d, s) in found { states[d] = State(size: s) }; lock.unlock()
        for (d, _) in found {
            devices.append(d)
            register?(d, Self.callback)
            _ = startDevice?(d, 0)
            var id: UInt64 = 0
            if deviceID?(d, &id) == 0, let a = actuatorCreate?(id)?.takeRetainedValue(), actuatorOpen?(a) == 0 { actuators[d] = a }
        }
    }

    func stop() {
        for d in devices { unregister?(d, Self.callback); _ = stopDevice?(d) }
        devices = []; actuators = [:]; lastDevice = nil
        lock.lock(); states = [:]; lock.unlock()
        list = nil
    }

    /// Picks up a Magic Trackpad that was connected or removed.
    func rescanIfChanged() { if let (_, f) = find(), f.count != devices.count { start() } }

    func tick() {
        lock.lock(); let d = lastDevice; lock.unlock()
        if let d, let a = actuators[d] { _ = actuate?(a, 3, 0, 0, 0) }
    }

    private func frame(_ dev: Device, _ data: UnsafeMutableRawPointer?, _ n: Int) {
        var fingers: [Finger] = []
        if let data {
            for i in 0..<n {
                let p = data + i * 96            // size and offsets of one touch record
                let state = p.load(fromByteOffset: 20, as: Int32.self)
                guard state == 3 || state == 4 else { continue }   // touching, not hovering or lifting
                fingers.append(Finger(id: p.load(fromByteOffset: 16, as: Int32.self),
                                      pos: CGPoint(x: Double(p.load(fromByteOffset: 32, as: Float.self)), y: Double(p.load(fromByteOffset: 36, as: Float.self)))))
            }
        }
        lock.lock()
        frames += 1
        guard var s = states[dev] else { lock.unlock(); return }
        var event: TouchEvent?
        if fingers.isEmpty {
            if s.live { event = .ended }
            s.live = false; s.down = false
        } else if !s.down {
            s.down = true
            if enabled && key.isDown { s.live = true; lastDevice = dev; event = .began(fingers[0], size: s.size) }
        } else if s.live {
            if key.isDown { event = .moved(fingers) } else { s.live = false; event = .cancelled }
        }
        states[dev] = s
        lock.unlock()
        if let event { DispatchQueue.main.async { self.handler?(event) } }
    }
}
