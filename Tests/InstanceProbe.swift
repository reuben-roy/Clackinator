import SwiftUI

@main
@MainActor
enum InstanceProbe {
    static let lifecycle = ClackinatorLifecycle(identifiers: Array(CommandLine.arguments.dropFirst().prefix(2)))

    static func main() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { exit(2) }
        if CommandLine.arguments.contains("--exercise-election") {
            lifecycle.runSingleInstance { ProbeApp.main() }
        } else {
            lifecycle.launch { ProbeApp.main() }
        }
    }

    static func report(_ event: String) {
        FileHandle.standardOutput.write(Data((event + "\n").utf8))
    }
}

@MainActor
private final class ProbeDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        InstanceProbe.report("primary")
        if ClackinatorLifecycle.allowsLoginItem { InstanceProbe.report("signed") }
        InstanceProbe.lifecycle.onReopen { InstanceProbe.report("reopen") }
    }
}

private struct ProbeApp: App {
    @NSApplicationDelegateAdaptor(ProbeDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra { Text("Launch test") } label: {
            Text("QA").onAppear { InstanceProbe.report("icon") }
        }
        .menuBarExtraStyle(.window)
    }
}
