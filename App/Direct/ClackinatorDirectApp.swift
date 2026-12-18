import SwiftUI
import ClackinatorCore

@main
enum DirectEntryPoint {
    @MainActor static func main() {
        ClackinatorLifecycle.shared.launch { ClackinatorDirectApp.main() }
    }
}

struct ClackinatorDirectApp: App {
    @NSApplicationDelegateAdaptor(DirectAppDelegate.self) private var appDelegate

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
