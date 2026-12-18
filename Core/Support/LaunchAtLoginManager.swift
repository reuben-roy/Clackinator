import Foundation
import ServiceManagement

@MainActor
public protocol LaunchAtLoginManaging: AnyObject {
    func isEnabled() -> Bool
    func update(enabled: Bool) throws
}

@MainActor
public final class LaunchAtLoginManager: LaunchAtLoginManaging {
    public static let shared = LaunchAtLoginManager()

    private init() {}

    public func isEnabled() -> Bool {
        guard ClackinatorLifecycle.allowsLoginItem else { return false }
        let status = SMAppService.mainApp.status
        return status == .enabled || status == .requiresApproval
    }

    public func update(enabled: Bool) throws {
        guard ClackinatorLifecycle.allowsLoginItem else { throw CocoaError(.featureUnsupported) }
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }
}
