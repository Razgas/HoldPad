import SwiftUI
import AppKit

struct PadView: View {
    @ObservedObject var model: HUDModel
    var body: some View {
        VStack(spacing: 8) {
            PadDiagram(layout: model.layout, sizes: model.sizes, zone: model.zone, level: model.level, trail: model.trail, failed: model.failed)
                .frame(width: 232, height: 142)
            HStack(spacing: 6) {
                if !model.symbol.isEmpty { Image(systemName: model.symbol) }
                Text(model.message.isEmpty ? "Draw" : model.message).lineLimit(1)
                if let l = model.level { Text("\(Int((l * 100).rounded()))%").monospacedDigit().foregroundStyle(.secondary) }
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(model.failed ? Color.orange : Color.primary)
            .frame(height: 18)
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// A small drawing of the trackpad, with every part at its real position and size.
struct PadDiagram: View {
    let layout: PadLayout, sizes: PadSizes
    var zone: Zone = .middle
    var level: Double?
    var trail: [CGPoint] = []
    var failed = false
    var showSliderSymbols = false

    var body: some View {
        GeometryReader { g in
            let s = g.size
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.06))
                ForEach(Array(PadGeometry(layout, sizes).parts.enumerated()), id: \.offset) { _, p in
                    part(p.zone)
                        .frame(width: max(2, p.rect.width * s.width - 4), height: max(2, p.rect.height * s.height - 4))
                        .offset(x: p.rect.minX * s.width + 2, y: (1 - p.rect.maxY) * s.height + 2)
                }
                Path { p in
                    for (i, t) in trail.enumerated() {
                        let q = CGPoint(x: t.x * s.width, y: (1 - t.y) * s.height)
                        if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
                    }
                }.stroke(failed ? Color.orange : Color.accentColor, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            }
        }
    }

    @ViewBuilder private func part(_ z: Zone) -> some View {
        switch z {
        case .left: bar(z, layout.left)
        case .right: bar(z, layout.right)
        case .bottom: block(z, showSliderSymbols ? layout.bottom.symbol : nil)
        case .button(let i): block(z, i < layout.buttons.count ? layout.buttons[i].kind.symbol : nil)
        case .middle: EmptyView()
        }
    }
    private func block(_ z: Zone, _ symbol: String?) -> some View {
        RoundedRectangle(cornerRadius: 6).fill(zone == z ? Color.accentColor : Color.primary.opacity(0.1))
            .overlay { if let symbol { Image(systemName: symbol).font(.system(size: 11)).foregroundStyle(zone == z ? .white : .primary) } }
    }
    private func bar(_ z: Zone, _ k: SliderKind) -> some View {
        GeometryReader { g in
            ZStack(alignment: .bottom) {
                Rectangle().fill(Color.primary.opacity(0.1))
                if zone == z { Rectangle().fill(Color.accentColor).frame(height: g.size.height * (k.isLevel ? (level ?? 0) : 1)) }
                if showSliderSymbols { Image(systemName: k.symbol).font(.system(size: 11)).frame(maxHeight: .infinity) }
            }.clipShape(RoundedRectangle(cornerRadius: 7))
        }
    }
}

final class HUDController {
    let model: HUDModel
    private var panel: NSPanel?
    private var pending: DispatchWorkItem?
    init(_ m: HUDModel) { model = m }

    func show() {
        pending?.cancel()
        let place = Store.shared.config.hud
        guard place != .hidden else { return }
        let p = panel ?? make()
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main else { return }
        let f = screen.visibleFrame, size = p.frame.size
        var o = NSPoint(x: f.midX - size.width / 2, y: f.minY + 40)
        if place == .pointer {
            o.x = mouse.x + 24 + size.width < f.maxX ? mouse.x + 24 : mouse.x - 24 - size.width
            o.y = min(max(mouse.y - size.height / 2, f.minY + 8), f.maxY - size.height - 8)
        }
        p.setFrameOrigin(o)
        p.alphaValue = 1
        p.orderFrontRegardless()
    }
    func hide() {
        pending?.cancel()
        let w = DispatchWorkItem { [weak self] in
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.2; self?.panel?.animator().alphaValue = 0 },
                                                 completionHandler: { if self?.panel?.alphaValue == 0 { self?.panel?.orderOut(nil) } })
        }
        pending = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: w)
    }
    private func make() -> NSPanel {
        let host = NSHostingView(rootView: PadView(model: model))
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.contentView = host
        p.level = .statusBar; p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = true
        p.ignoresMouseEvents = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel = p
        return p
    }
}
