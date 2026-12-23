import SwiftUI
import AppKit
import ServiceManagement

struct SettingsView: View {
    @ObservedObject var store: Store
    let engine: Engine
    @State var tab = 0
    var body: some View {
        TabView(selection: $tab) {
            PadTab(store: store).tabItem { Label("Pad", systemImage: "rectangle.and.hand.point.up.left") }.tag(0)
            ShapesTab(store: store, engine: engine).tabItem { Label("Shapes", systemImage: "scribble") }.tag(1)
            GeneralTab(store: store).tabItem { Label("General", systemImage: "gearshape") }.tag(2)
        }
        .padding(12)
        .frame(width: 620, height: 720)
    }
}

// MARK: Action picker

struct ActionPicker: View {
    @Binding var action: PadAction
    @State private var shortcuts: [String] = []
    var body: some View {
        HStack {
            Picker("", selection: Binding(get: { action.kind }, set: { let w = action.width; action = PadAction($0); action.width = w })) {
                Text("Nothing").tag(ActionKind.none)
                ForEach(ActionKind.groups, id: \.0) { g in
                    Section(g.0) { ForEach(g.1) { Label($0.title, systemImage: $0.symbol).tag($0) } }
                }
            }.labelsHidden().frame(width: 210, alignment: .leading)
            switch action.kind {
            case .openApp:
                Button(action.value.isEmpty ? "Choose…" : action.label) {
                    let p = NSOpenPanel(); p.canChooseDirectories = true; p.directoryURL = URL(fileURLWithPath: "/Applications")
                    if p.runModal() == .OK, let u = p.url { action.value = u.path }
                }
            case .openLink: TextField("https://…", text: $action.value)
            case .typeText: TextField("Text to type", text: $action.value)
            case .runShortcut:
                Picker("", selection: $action.value) {
                    Text("Choose…").tag("")
                    if !action.value.isEmpty, !shortcuts.contains(action.value) { Text(action.value).tag(action.value) }
                    ForEach(shortcuts, id: \.self) { Text($0).tag($0) }
                }.labelsHidden().onAppear(perform: loadShortcuts)
            case .keystroke: KeyRecorder(combo: $action.combo)
            default: EmptyView()
            }
        }
    }
    private func loadShortcuts() {
        DispatchQueue.global().async {
            let p = Process(), pipe = Pipe()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts"); p.arguments = ["list"]; p.standardOutput = pipe
            guard (try? p.run()) != nil else { return }
            let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            DispatchQueue.main.async { shortcuts = Array(Set(text.split(separator: "\n").map(String.init))).sorted() }
        }
    }
}

struct KeyRecorder: View {
    @Binding var combo: KeyCombo?
    @State private var monitor: Any?
    var body: some View {
        Button(monitor != nil ? "Press keys…" : (combo?.label ?? "Record keys")) { monitor == nil ? listen() : stop() }
            .onDisappear(perform: stop)
    }
    private func listen() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            let m = e.modifierFlags.intersection([.command, .option, .control, .shift, .function, .numericPad])
            var label = ""
            if m.contains(.control) { label += "⌃" }; if m.contains(.option) { label += "⌥" }
            if m.contains(.shift) { label += "⇧" }; if m.contains(.command) { label += "⌘" }
            let names: [UInt16: String] = [36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "esc", 123: "←", 124: "→", 125: "↓", 126: "↑"]
            label += names[e.keyCode] ?? (e.charactersIgnoringModifiers ?? "?").uppercased()
            combo = KeyCombo(e.keyCode, CGEventFlags(rawValue: UInt64(m.rawValue)), label: label)
            stop()
            return nil
        }
    }
    private func stop() { if let monitor { NSEvent.removeMonitor(monitor) }; monitor = nil }
}

// MARK: Pad

struct PadTab: View {
    @ObservedObject var store: Store
    @State private var target = ""      // "" = every app
    private var layout: Binding<PadLayout> {
        Binding(get: { store.config.layout(for: target) }, set: { new in
            if let i = store.config.appLayouts.firstIndex(where: { $0.bundleID == target }) { store.config.appLayouts[i].layout = new }
            else { store.config.layout = new }
        })
    }
    private var addable: [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter { a in
            a.activationPolicy == .regular && a.bundleIdentifier != nil && !store.config.appLayouts.contains { $0.bundleID == a.bundleIdentifier }
        }.sorted { ($0.localizedName ?? "") < ($1.localizedName ?? "") }
    }
    var body: some View {
        Form {
            Section {
                Picker("Layout for", selection: $target) {
                    Text("All apps").tag("")
                    ForEach(store.config.appLayouts) { Text($0.name).tag($0.bundleID) }
                }
                HStack {
                    Menu("Add an open app") {
                        ForEach(addable, id: \.processIdentifier) { a in
                            Button(a.localizedName ?? "?") {
                                store.config.appLayouts.append(AppLayout(bundleID: a.bundleIdentifier!, name: a.localizedName ?? a.bundleIdentifier!, layout: store.config.layout))
                                target = a.bundleIdentifier!
                            }
                        }
                    }.fixedSize()
                    Menu("Start from a template") {
                        ForEach(PadLayout.templates, id: \.0) { t in Button(t.0) { layout.wrappedValue = t.1 } }
                    }.fixedSize()
                    Spacer()
                    if !target.isEmpty {
                        Button("Remove", role: .destructive) { let t = target; target = ""; store.config.appLayouts.removeAll { $0.bundleID == t } }
                    }
                }
            }
            Section("Sizes (shared by all layouts)") {
                PadDiagram(layout: layout.wrappedValue, sizes: store.config.sizes, showSliderSymbols: true)
                    .frame(width: 260, height: 160).frame(maxWidth: .infinity)
                size("Left edge width", \.left, 0.05...0.35, on: layout.wrappedValue.left != .none)
                size("Right edge width", \.right, 0.05...0.35, on: layout.wrappedValue.right != .none)
                size("Top buttons height", \.top, 0.10...0.45, on: !layout.wrappedValue.buttons.isEmpty)
                size("Bottom edge height", \.bottom, 0.06...0.35, on: layout.wrappedValue.bottom != .none)
                Toggle("Left and right edges use the full height", isOn: $store.config.sizes.fullHeightSides)
                Button("Reset sizes") { store.config.sizes = PadSizes() }
            }
            Section("Edge sliders") {
                slider("Left edge", layout.left); slider("Right edge", layout.right); slider("Bottom edge", layout.bottom)
            }
            Section("Top buttons, left to right") {
                ForEach(Array(layout.wrappedValue.buttons.indices), id: \.self) { i in
                    HStack {
                        Text("\(i + 1)").foregroundStyle(.secondary).frame(width: 16)
                        ActionPicker(action: Binding(get: { i < layout.wrappedValue.buttons.count ? layout.wrappedValue.buttons[i] : .init() },
                                                     set: { if i < layout.wrappedValue.buttons.count { layout.wrappedValue.buttons[i] = $0 } }))
                        Spacer()
                        if layout.wrappedValue.buttons.count > 1 {
                            Slider(value: Binding(get: { i < layout.wrappedValue.buttons.count ? layout.wrappedValue.buttons[i].width ?? 1 : 1 },
                                                  set: { if i < layout.wrappedValue.buttons.count { layout.wrappedValue.buttons[i].width = $0 } }), in: 0.5...3)
                                .frame(width: 80).help("Width of this button compared with the others")
                        }
                        Button { layout.wrappedValue.buttons.remove(at: i) } label: { Image(systemName: "minus.circle") }.buttonStyle(.borderless)
                    }
                }
                if layout.wrappedValue.buttons.count < 8 { Button("Add button") { layout.wrappedValue.buttons.append(.init()) } }
            }
            Section { Toggle("Draw shapes in the middle", isOn: layout.drawEnabled) }
        }.formStyle(.grouped)
    }
    private func size(_ t: String, _ k: WritableKeyPath<PadSizes, Double>, _ range: ClosedRange<Double>, on: Bool) -> some View {
        LabeledContent(t) {
            HStack {
                Slider(value: Binding(get: { store.config.sizes[keyPath: k] }, set: { store.config.sizes[keyPath: k] = $0 }), in: range).frame(width: 220)
                Text("\(Int((store.config.sizes[keyPath: k] * 100).rounded()))%").monospacedDigit().foregroundStyle(.secondary).frame(width: 40, alignment: .trailing)
            }
        }.disabled(!on)
    }
    private func slider(_ t: String, _ b: Binding<SliderKind>) -> some View {
        Picker(t, selection: b) { ForEach(SliderKind.allCases) { Text($0.title).tag($0) } }
    }
}

// MARK: Shapes

struct ShapeThumb: View {
    let points: [CGPoint]
    var body: some View {
        GeometryReader { g in
            let n = Recognizer.normalize(points), k = min(g.size.width, g.size.height) * 0.8
            Path { p in
                for (i, q) in n.enumerated() {
                    let c = CGPoint(x: g.size.width / 2 + q.x * k, y: g.size.height / 2 - q.y * k)
                    if i == 0 { p.move(to: c) } else { p.addLine(to: c) }
                }
            }.stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        }.frame(width: 34, height: 34)
    }
}

struct ShapesTab: View {
    @ObservedObject var store: Store
    let engine: Engine
    @State private var teaching = false
    var body: some View {
        Form {
            Section("Hold the key, then draw with one finger in the middle of the trackpad") {
                ForEach(store.config.shapes) { shape in
                    HStack {
                        ShapeThumb(points: shape.samples.first ?? [])
                        TextField("", text: bind(shape, \.name)).labelsHidden().frame(width: 90)
                        ActionPicker(action: bind(shape, \.action))
                        Spacer()
                        Toggle("", isOn: bind(shape, \.enabled)).labelsHidden()
                        Button { store.config.shapes.removeAll { $0.id == shape.id } } label: { Image(systemName: "minus.circle") }.buttonStyle(.borderless)
                    }
                }
                Button("Teach a new shape…") { teaching = true }
            }
        }
        .formStyle(.grouped)
        .sheet(isPresented: $teaching) { TeachSheet(store: store, engine: engine) }
    }
    private func bind<T>(_ s: PadShape, _ k: WritableKeyPath<PadShape, T>) -> Binding<T> {
        Binding(get: { (store.config.shapes.first { $0.id == s.id } ?? s)[keyPath: k] },
                set: { v in if let i = store.config.shapes.firstIndex(where: { $0.id == s.id }) { store.config.shapes[i][keyPath: k] = v } })
    }
}

struct TeachSheet: View {
    @ObservedObject var store: Store
    let engine: Engine
    @Environment(\.dismiss) private var dismiss
    @State private var samples: [[CGPoint]] = []
    @State private var note = ""
    @State private var name = ""
    @State private var action = PadAction(.missionControl)
    var body: some View {
        VStack(spacing: 16) {
            Text("Teach a new shape").font(.headline)
            Text("Hold \(store.config.holdKey.title) and draw the shape on the trackpad three times.").multilineTextAlignment(.center)
            HStack(spacing: 14) {
                ForEach(0..<3, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.06)).frame(width: 72, height: 72)
                        .overlay { if i < samples.count { ShapeThumb(points: samples[i]) } else { Text("\(i + 1)").foregroundStyle(.tertiary) } }
                }
            }
            Text(note).font(.callout).foregroundStyle(.orange).frame(minHeight: 32).multilineTextAlignment(.center)
            HStack { TextField("Name", text: $name).frame(width: 110); ActionPicker(action: $action) }
            HStack {
                Button("Start over") { samples = []; note = "" }
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save") {
                    store.config.shapes.append(PadShape(name: name.isEmpty ? "Shape \(store.config.shapes.count + 1)" : name, action: action, samples: samples))
                    dismiss()
                }.keyboardShortcut(.defaultAction).disabled(samples.count < 3)
            }
        }
        .padding(20).frame(width: 440)
        .onAppear { engine.teach = add }
        .onDisappear { engine.teach = nil }
    }
    private func add(_ stroke: [CGPoint]) {
        guard samples.count < 3 else { return }
        if let first = samples.first, Recognizer.distance(stroke, first) > 0.2 { note = "That looked different from the first one. Try again."; return }
        note = ""
        samples.append(stroke)
        if let near = store.config.shapes.first(where: { Recognizer.distance(stroke, to: $0) < Recognizer.matchLimit }) {
            note = "This is very close to “\(near.name)”. They may get mixed up."
        }
    }
}

// MARK: General

struct GeneralTab: View {
    @ObservedObject var store: Store
    @State private var granted = Permission.granted
    @State private var login = SMAppService.mainApp.status == .enabled
    @State private var loginError = ""
    private let timer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()
    var body: some View {
        Form {
            Section {
                Toggle("Trackpad controls on", isOn: $store.config.enabled)
                Picker("Hold this key", selection: $store.config.holdKey) { ForEach(HoldKey.allCases) { Text($0.title).tag($0) } }
                Picker("Show the pad", selection: $store.config.hud) { ForEach(HUDPlace.allCases) { Text($0.title).tag($0) } }
                Toggle("Tap back on each step", isOn: $store.config.haptics)
                LabeledContent("Slider speed") { Slider(value: $store.config.sensitivity, in: 0.4...2) }
                Toggle("Open at login", isOn: Binding(get: { login }, set: { on in
                    do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }; loginError = "" }
                    catch { loginError = error.localizedDescription }
                    login = SMAppService.mainApp.status == .enabled
                }))
                if !loginError.isEmpty { Text(loginError).foregroundStyle(.orange) }
                if let p = store.loadProblem { Text(p).foregroundStyle(.orange) }
            }
            Section("Permission (optional)") {
                Label(granted ? "Keyboard actions are allowed" : "Keyboard actions are off", systemImage: granted ? "checkmark.circle.fill" : "keyboard")
                    .foregroundStyle(granted ? .green : .primary)
                Text("Music, volume, brightness, Mission Control, lock and opening things work without it. Copy, paste, tabs, zoom, scroll and your own keyboard shortcuts press keys for you, and macOS only allows that with System & App Protection Override. That permission is very broad: an app that has it can control the whole Mac. HoldPad never goes online.")
                    .font(.callout).foregroundStyle(.secondary)
                Button("Open Privacy & Security") { Permission.openSettings() }
            }
        }
        .formStyle(.grouped)
        .onReceive(timer) { _ in granted = Permission.granted }
    }
}
