import Foundation

@MainActor
public enum KeyboardEventSourceFactory {
    public static func make(
        channel: AppChannel,
        permissionStatus: KeyboardPermissionStatus,
        onKeyEvent: @escaping (KeyEvent) -> Void
    ) -> any KeyboardEventSource {
        if channel.prefersEventTap, permissionStatus == .granted {
            let eventTap = EventTapKeyboardEventSource()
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
