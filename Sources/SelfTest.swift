import AppKit
import SwiftUI

/// `HoldPad --selftest` drives the real engine with made-up finger movements. No action really runs.
enum SelfTest {
    static var failures = 0
    static func check(_ ok: Bool, _ what: String) { print(ok ? "  ok    " : "  FAIL  ", what); if !ok { failures += 1 } }

    static func run() -> Int32 {
        let size = CGSize(width: 127, height: 78)
        var cfg = Config(), log: [String] = [], ticks = 0
        let e = Engine(); e.pointer = nil
        e.config = { cfg }; e.frontmost = { "test.app" }; e.tick = { ticks += 1 }
        let r = Runner(); r.intercept = { log.append($0) }; e.runner = r

        func stroke(_ pts: [CGPoint], fingers: Int = 1) -> [String] {
            log = []
            e.handle(.began(Finger(id: 1, pos: pts[0]), size: size))
            for p in pts.dropFirst() {
                e.handle(.moved((0..<fingers).map { Finger(id: Int32($0 + 1), pos: CGPoint(x: p.x + 0.1 * Double($0), y: p.y)) }))
            }
            e.handle(.ended)
            return log
        }
        func line(_ a: CGPoint, _ b: CGPoint, _ n: Int = 30) -> [CGPoint] {
            (0...n).map { let t = Double($0) / Double(n); return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t) }
        }
        func wobble(_ p: [CGPoint]) -> [CGPoint] { p.enumerated().map { CGPoint(x: $1.x + 0.008 * sin(Double($0) * 1.3), y: $1.y + 0.012 * cos(Double($0) * 0.9)) } }
        func circle(from a0: Double, clockwise: Bool, squash: Double = 1) -> [CGPoint] {
            (0...50).map { let a = a0 + (clockwise ? -1 : 1) * Double($0) / 50 * 6.1
                return CGPoint(x: 0.5 + 15 * cos(a) / 127, y: 0.42 + 15 * squash * sin(a) / 78) }
        }

        print("Buttons")
        for (x, want) in [(0.2, "previousTrack"), (0.5, "playPause"), (0.8, "nextTrack")] {
            check(stroke([CGPoint(x: x, y: 0.93), CGPoint(x: x + 0.005, y: 0.93)]) == [want], "tap at \(x) runs \(want)")
        }
        check(stroke(line(CGPoint(x: 0.5, y: 0.95), CGPoint(x: 0.5, y: 0.4))).isEmpty, "a swipe starting on a button does nothing")

        print("Shapes")
        for a in [0.0, 1.5, 3.0, 4.6] { for cw in [true, false] {
            check(stroke(wobble(circle(from: a, clockwise: cw, squash: 0.85))) == ["missionControl"], "wobbly circle from angle \(a), clockwise \(cw)")
        } }
        let v = line(CGPoint(x: 0.38, y: 0.65), CGPoint(x: 0.5, y: 0.2)) + line(CGPoint(x: 0.5, y: 0.2), CGPoint(x: 0.62, y: 0.65))
        check(stroke(wobble(v)) == ["showDesktop"], "V")
        check(stroke(wobble(v.reversed())) == ["showDesktop"], "V drawn backwards")
        check(stroke(wobble(v.map { CGPoint(x: $0.x, y: 0.85 - $0.y) })) == ["appWindows"], "caret")
        check(stroke(wobble(line(CGPoint(x: 0.3, y: 0.4), CGPoint(x: 0.7, y: 0.4)))).isEmpty, "a plain line matches nothing")
        let z = line(CGPoint(x: 0.35, y: 0.65), CGPoint(x: 0.6, y: 0.65)) + line(CGPoint(x: 0.6, y: 0.65), CGPoint(x: 0.35, y: 0.2)) + line(CGPoint(x: 0.35, y: 0.2), CGPoint(x: 0.6, y: 0.2))
        check(stroke(z).isEmpty, "an untaught Z matches nothing")
        cfg.shapes.append(PadShape(name: "Z", action: .init(.mute), samples: [z.map { CGPoint(x: $0.x * 127, y: $0.y * 78) }]))
        check(stroke(wobble(z)) == ["mute"], "the Z works once taught")
        check(stroke([CGPoint(x: 0.5, y: 0.5), CGPoint(x: 0.505, y: 0.5)]).isEmpty, "a tap in the middle is left alone")
        check(stroke(circle(from: 0, clockwise: true), fingers: 2).isEmpty, "two fingers are left to macOS")

        print("Sliders")
        cfg.layout = PadLayout(left: .tabs, right: .volume, bottom: .desktops, buttons: [.init(.copy)])
        check(stroke(line(CGPoint(x: 0.03, y: 0.7), CGPoint(x: 0.03, y: 0.3))) == ["nextTab", "nextTab", "nextTab"], "31 mm down the edge is 3 tabs forward")
        check(stroke(line(CGPoint(x: 0.3, y: 0.05), CGPoint(x: 0.65, y: 0.05))) == ["desktopRight", "desktopRight"], "bottom edge moves desktops")
        if let v0 = Volume.level {
            let up = v0 < 0.5
            let l = stroke(line(CGPoint(x: 0.97, y: up ? 0.3 : 0.7), CGPoint(x: 0.97, y: up ? 0.6 : 0.4))).compactMap { Double($0.split(separator: " ").last ?? "") }
            check(abs((l.last ?? 0) - (Double(v0) + (up ? 0.375 : -0.375))) < 0.01, "volume slider moves by the right amount")
            check(l.allSatisfy { (0...1).contains($0) }, "volume stays within 0 and 1")
        }

        print("Hold key")
        let leftCmd: UInt64 = 0x8, rightCmd: UInt64 = 0x10, leftOpt: UInt64 = 0x20
        check(HoldKey.eitherCommand.matches(flags: leftCmd) && HoldKey.eitherCommand.matches(flags: rightCmd), "either Command: both keys work")
        check(!HoldKey.eitherCommand.matches(flags: leftOpt) && !HoldKey.eitherCommand.matches(flags: 0), "either Command: other keys don't")
        check(HoldKey.rightCommand.matches(flags: rightCmd) && !HoldKey.rightCommand.matches(flags: leftCmd), "right Command only: left doesn't count")
        check(Set(HoldKey.allCases.map(\.title)).count == 10, "every hold key is listed once")

        print("Sizes")
        func zone(_ x: Double, _ y: Double, _ l: PadLayout, _ s: PadSizes) -> Zone { PadGeometry(l, s).zone(at: CGPoint(x: x, y: y)) }
        var l = PadLayout(), s = PadSizes()
        check(zone(0.01, 0.99, l, s) == .left && zone(0.99, 0.99, l, s) == .right, "full-height edges reach the top corners")
        check(zone(0, 0, l, s) == .left && zone(1, 1, l, s) == .right && zone(1.01, -0.01, l, s) == .right, "the very rim still counts")
        check(zone(0.14, 0.5, l, s) == .left && zone(0.16, 0.5, l, s) == .middle, "left edge ends where its width says")
        s.left = 0.30
        check(zone(0.29, 0.5, l, s) == .left && zone(0.31, 0.95, l, s) == .button(0), "a wider left edge pushes the buttons over")
        s.fullHeightSides = false
        check(zone(0.01, 0.99, l, s) == .button(0) && zone(0.01, 0.5, l, s) == .left, "full height can be switched off")
        l.buttons[1].width = 3
        check(zone(0.25, 0.95, l, s) == .button(1) && zone(0.19, 0.95, l, s) == .button(0), "a button can be wider than the others")
        l.left = .none
        check(zone(0.01, 0.5, l, s) == .middle, "an edge that is off takes no room")
        s = PadSizes(left: 0.35, right: 0.35, top: 0.45, bottom: 0.35); l = PadLayout(bottom: .desktops)
        check(zone(0.5, 0.5, l, s) == .middle, "at the largest sizes there is still room to draw")
        let old = #"{"enabled":true,"holdKey":61,"hud":"pointer","haptics":false,"sensitivity":1.5,"layout":{"left":"zoom","right":"volume","bottom":"none","buttons":[{"kind":"copy","value":""}],"drawEnabled":true},"appLayouts":[],"shapes":[]}"#
        let c = try? JSONDecoder().decode(Config.self, from: Data(old.utf8))
        check(c?.holdKey == .rightOption && c?.layout.left == .zoom && c?.shapes.isEmpty == true && c?.sizes == PadSizes(), "settings from the first version still load")
        if let i = CommandLine.arguments.firstIndex(of: "--config"), i + 1 < CommandLine.arguments.count {
            let d = try? Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[i + 1]))
            check(d.flatMap { try? JSONDecoder().decode(Config.self, from: $0) } != nil, "your current settings load")
        }

        print("Layouts and settings")
        cfg.appLayouts = [AppLayout(bundleID: "test.app", name: "T", layout: PadLayout(buttons: [.init(.paste)]))]
        check(stroke([CGPoint(x: 0.5, y: 0.93), CGPoint(x: 0.5, y: 0.93)]) == ["paste"], "a per-app layout takes over")
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("holdpad-\(UUID().uuidString)/config.json")
        let st = Store(url: tmp); st.config = cfg
        check(Store(url: tmp).config == cfg, "settings survive a restart")
        try? Data("broken".utf8).write(to: tmp)
        check(Store(url: tmp).loadProblem != nil, "damaged settings are backed up, not lost")
        try? FileManager.default.removeItem(at: tmp.deletingLastPathComponent())
        check(ticks > 0, "haptic steps are requested")

        print("This Mac (read only)")
        check(Volume.level != nil, "volume readable: \(Volume.level.map { "\($0)" } ?? "-")")
        check(Brightness.level != nil, "screen brightness readable: \(Brightness.level.map { "\($0)" } ?? "-")")
        check(KeyboardLight.level != nil, "keyboard brightness readable: \(KeyboardLight.level.map { "\($0)" } ?? "-")")
        TouchReader.shared.start()
        check(TouchReader.shared.deviceCount > 0, "trackpads found: \(TouchReader.shared.deviceCount)")
        TouchReader.shared.stop()
        print("  note  ", "keyboard permission:", Permission.granted)
        print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
        return failures == 0 ? 0 : 1
    }

    /// Counts raw touch frames for 20 s; prints counts only.
    static func listen() -> Never {
        TouchReader.shared.start()
        for _ in 0..<10 { RunLoop.main.run(until: Date().addingTimeInterval(2)); print("frames", TouchReader.shared.frames); fflush(stdout) }
        TouchReader.shared.stop(); exit(0)
    }

    static func snapshot(to dir: String) {
        _ = NSApplication.shared
        func save<V: View>(_ v: V, _ name: String, _ size: CGSize) {
            let host = NSHostingView(rootView: v.background(Color(nsColor: .windowBackgroundColor)))
            let w = NSWindow(contentRect: CGRect(origin: CGPoint(x: -5000, y: -5000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            w.contentView = host
            w.orderFrontRegardless()
            RunLoop.main.run(until: Date().addingTimeInterval(1))
            guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
            host.cacheDisplay(in: host.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
            w.orderOut(nil)
        }
        let store = Store(url: FileManager.default.temporaryDirectory.appendingPathComponent("holdpad-snap-\(UUID().uuidString).json"))
        for t in 0..<3 { save(SettingsView(store: store, engine: Engine(), tab: t), "settings\(t).png", CGSize(width: 644, height: 744)) }
        let m = HUDModel(); m.zone = .right; m.level = 0.62; m.message = "Volume"; m.symbol = "speaker.wave.2.fill"
        save(PadView(model: m), "hud-slider.png", CGSize(width: 260, height: 196))
        let d = HUDModel(); d.message = "Mission Control"; d.symbol = "rectangle.3.group"
        d.trail = (0...40).map { CGPoint(x: 0.5 + 0.13 * cos(Double($0) / 6.4), y: 0.42 + 0.21 * sin(Double($0) / 6.4)) }
        save(PadView(model: d), "hud-draw.png", CGSize(width: 260, height: 196))
    }
}
