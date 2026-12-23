import PreferencePanes
import SwiftUI

/// HoldPad's page in System Settings. macOS loads it into a process of its own; Link.swift connects it to the app.
@objc(HoldPadSettingsPane) final class HoldPadSettingsPane: NSPreferencePane {
    override func loadMainView() -> NSView {
        let view = NSHostingView(rootView: SettingsView(store: .shared))
        view.sizingOptions = []
        view.frame = NSRect(x: 0, y: 0, width: 500, height: 560)   // fits the System Settings window at its normal size
        view.autoresizingMask = [.width, .height]
        mainView = view
        mainViewDidLoad()
        return view
    }
}
