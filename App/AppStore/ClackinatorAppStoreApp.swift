import SwiftUI
import ClackinatorCore

@main
enum AppStoreEntryPoint {
    @MainActor static func main() {
        ClackinatorLifecycle.shared.launch { ClackinatorAppStoreApp.main() }
    }
}

struct ClackinatorAppStoreApp: App {
    @NSApplicationDelegateAdaptor(AppStoreAppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuBarContentView(coordinator: appDelegate.coordinator)
                .tint(.teal)
        } label: {
            MenuBarLabelView(coordinator: appDelegate.coordinator)
        }
        .menuBarExtraStyle(.window)
    }
}
