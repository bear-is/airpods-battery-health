import AppKit
import PreferencePanes
import SwiftUI

/// System Settings pane. Loaded by System Settings' legacy pane host; hosts the SwiftUI view.
@objc(AirPodsHealthPane)
final class AirPodsHealthPane: NSPreferencePane {
    private var store: Store?

    override func loadMainView() -> NSView {
        let store = MainActor.assumeIsolated { Store() }
        self.store = store
        let root = MainActor.assumeIsolated {
            ScrollView { HealthView(store: store) }
                .frame(minWidth: 520, idealWidth: 620, minHeight: 560, idealHeight: 720)
        }
        let host = NSHostingView(rootView: root)
        host.frame = NSRect(x: 0, y: 0, width: 620, height: 720)
        mainView = host
        mainViewDidLoad()
        return host
    }

    override func willSelect() {
        MainActor.assumeIsolated { store?.reload(); store?.startWatching() }
    }

    override func didUnselect() {
        MainActor.assumeIsolated { store?.stopWatching() }
    }
}
