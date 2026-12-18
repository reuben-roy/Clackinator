import Sparkle
import AppKit
import ClackinatorCore

@MainActor
final class DirectAppDelegate: NSObject, NSApplicationDelegate {
    lazy var updates = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil)
    let coordinator = ClackinatorCoordinator(channel: .direct)

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        coordinator.start()
        if !ClackinatorLifecycle.isPreview { updates.startUpdater() }
        ClackinatorLifecycle.shared.onReopen { [weak self] in
            self?.coordinator.presentSettings()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        coordinator.presentSettings()
        return false
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        coordinator.refreshPermissionStatus()
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator.shutdown()
    }
}
