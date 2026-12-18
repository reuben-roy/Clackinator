import Foundation

public enum KeyboardPermissionStatus: String, Sendable {
    case unknown
    case denied
    case granted

    public var title: String {
        switch self {
        case .unknown:
            return "Optional Keyboard Access"
        case .denied:
            return "Keyboard Access Denied"
        case .granted:
            return "Keyboard Access Granted"
        }
    }

    public var summary: String {
        switch self {
        case .unknown:
            return "You can preview sounds without access."
        case .denied:
            return "In Privacy & Security → Input Monitoring, enable Clackinator. If missing, click + and choose this app. Quit and reopen this same copy if prompted."
        case .granted:
            return "Input Monitoring is allowed."
        }
    }
}
