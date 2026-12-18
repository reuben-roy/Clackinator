import AppKit
import ClackinatorCore

@MainActor
final class AppStoreAppDelegate: NSObject, NSApplicationDelegate {
    let coordinator = ClackinatorCoordinator(channel: .appStore)

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        coordinator.start()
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
