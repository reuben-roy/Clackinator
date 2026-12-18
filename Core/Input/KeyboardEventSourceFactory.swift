import Foundation

@MainActor
public enum KeyboardEventSourceFactory {
    public static func make(
        channel: AppChannel,
        permissionStatus: KeyboardPermissionStatus,
        onKeyEvent: @escaping (KeyEvent) -> Void
    ) -> any KeyboardEventSource {
        start(permissionStatus: permissionStatus, eventTap: EventTapKeyboardEventSource(), onKeyEvent: onKeyEvent)
    }

    static func start(
        permissionStatus: KeyboardPermissionStatus,
        eventTap: any KeyboardEventSource,
        onKeyEvent: @escaping (KeyEvent) -> Void
    ) -> any KeyboardEventSource {
        if permissionStatus == .granted {
            eventTap.onKeyEvent = onKeyEvent

            if eventTap.start() {
                return eventTap
            }

            ClackinatorLogger.input.warning("Falling back to NSEvent monitors after event tap initialization failed.")
        }

        let monitor = MonitorKeyboardEventSource(allowGlobal: permissionStatus == .granted)
        monitor.onKeyEvent = onKeyEvent
        if !monitor.start() {
            ClackinatorLogger.input.error("Could not install all keyboard monitors.")
        }
        return monitor
    }
}
