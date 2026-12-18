import Sparkle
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
            MenuBarContentView(coordinator: appDelegate.coordinator) {
                if !ClackinatorLifecycle.isPreview {
                    UpdateControls(updater: appDelegate.updates.updater)
                }
            }
            .tint(.teal)
        } label: {
            MenuBarLabelView(coordinator: appDelegate.coordinator)
        }
        .menuBarExtraStyle(.window)
    }
}

private struct UpdateControls: View {
    let updater: SPUUpdater
    @State private var canCheck = false
    @State private var automatic = false

    var body: some View {
        Toggle("Automatically check for updates", isOn: Binding(
            get: { automatic },
            set: { updater.automaticallyChecksForUpdates = $0 }
        ))
        .onReceive(updater.publisher(for: \.automaticallyChecksForUpdates)) { automatic = $0 }

        Button("Check for Updates…") { updater.checkForUpdates() }
            .disabled(!canCheck)
            .onReceive(updater.publisher(for: \.canCheckForUpdates)) { canCheck = $0 }
    }
}
