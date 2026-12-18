import AppKit
import Carbon.HIToolbox

struct LaunchCandidate: Comparable {
    let date: Date
    let pid: pid_t

    static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.date, lhs.pid) < (rhs.date, rhs.pid)
    }
}

@MainActor
public final class ClackinatorLifecycle: NSObject {
    public static let shared = ClackinatorLifecycle(identifiers: AppChannel.allCases.map(\.bundleIdentifier))

    private let identifiers: [String]
    private var pendingReopen = false
    private var reopen: (() -> Void)?

    init(identifiers: [String]) {
        self.identifiers = identifiers
    }

    public static var isPreview: Bool { CommandLine.arguments.contains("--local-preview") }

    static func permitsLaunch(signed: Bool, preview: Bool, verification: Bool) -> Bool {
        !verification && (signed || preview)
    }

    public static var allowsLoginItem: Bool {
        !isPreview && KeyboardPermissionManager.hasTeamSignature
    }

    public func launch(_ run: () -> Void) {
        guard Self.permitsLaunch(
            signed: KeyboardPermissionManager.hasTeamSignature,
            preview: Self.isPreview,
            verification: CommandLine.arguments.contains("--verify")
        ) else { return }
        runSingleInstance(run)
    }

    func runSingleInstance(_ run: () -> Void) {
        // Register with Launch Services before SwiftUI builds the menu label or coordinator.
        _ = NSApplication.shared
        let center = DistributedNotificationCenter.default()
        center.addObserver(
            self, selector: #selector(receiveReopen), name: Self.notification(for: getpid()),
            object: nil, suspensionBehavior: .deliverImmediately
        )
        defer { center.removeObserver(self) }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
        if earlierPeer() != nil {
            // A previous copy may still be exiting during an update or a permission restart.
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.35))
            if let peer = earlierPeer() {
                if !Self.isPreview {
                    let delegate = ReopenDelegate(peer: peer.processIdentifier)
                    NSApp.delegate = delegate
                    withExtendedLifetime(delegate) { NSApp.run() }
                }
                return
            }
        }
        run()
    }

    public func onReopen(_ handler: @escaping () -> Void) {
        reopen = handler
        if pendingReopen {
            pendingReopen = false
            handler()
        }
    }

    @objc private func receiveReopen(_ notification: Notification) {
        if let reopen { reopen() } else { pendingReopen = true }
    }

    private static func notification(for pid: pid_t) -> Notification.Name {
        Notification.Name("com.clackinator.reopen.\(pid)")
    }

    @MainActor
    private final class ReopenDelegate: NSObject, NSApplicationDelegate {
        let peer: pid_t
        init(peer: pid_t) { self.peer = peer }

        func applicationDidFinishLaunching(_ notification: Notification) {
            let event = NSAppleEventManager.shared().currentAppleEvent
            let launchReason = event?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue
            if launchReason != keyAELaunchedAsLogInItem {
                DistributedNotificationCenter.default().postNotificationName(
                    ClackinatorLifecycle.notification(for: peer), object: nil, userInfo: nil, deliverImmediately: true
                )
            }
            NSApp.terminate(nil)
        }
    }

    private func earlierPeer() -> NSRunningApplication? {
        let current = NSRunningApplication.current
        let peers = identifiers.flatMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0) }
        let live = peers.filter { !$0.isTerminated && $0.processIdentifier > 0 }
        let useDate = current.launchDate != nil && live.allSatisfy { $0.launchDate != nil }
        func candidate(_ app: NSRunningApplication) -> LaunchCandidate {
            LaunchCandidate(date: useDate ? app.launchDate ?? .distantPast : .distantPast, pid: app.processIdentifier)
        }
        let me = candidate(current)
        return live.filter { candidate($0) < me }.min { candidate($0) < candidate($1) }
    }
}
