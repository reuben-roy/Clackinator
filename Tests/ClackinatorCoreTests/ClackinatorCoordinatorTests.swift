import AppKit
import AVFoundation
import XCTest
@testable import ClackinatorCore

@MainActor
final class ClackinatorCoordinatorTests: XCTestCase {
    private final class PermissionManagerMock: KeyboardPermissionManaging {
        var granted = true
        func preflight() -> Bool { granted }
        func requestAccess() -> Bool { true }
        func openSystemSettings() {}
    }

    private final class LaunchAtLoginManagerMock: LaunchAtLoginManaging {
        func isEnabled() -> Bool { false }
        func update(enabled: Bool) throws {}
    }

    func testDeletingSelectedCustomPackFallsBackToFirstBuiltInPack() throws {
        let directory = try AudioTestSupport.temporaryDirectory()
        let sourceURL = try AudioTestSupport.makeTransientWAV(
            in: directory,
            name: "custom.wav",
            transientFrames: [1_500, 8_200, 14_600]
        )
        let store = CustomSoundPackStore(baseURL: directory.appendingPathComponent("CustomStore", isDirectory: true))
        let catalog = SoundPackCatalog(customStore: store)
        let importedPack = try catalog.importPack(from: sourceURL)

        let suiteName = "ClackinatorCoordinatorTests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            XCTFail("Expected isolated UserDefaults suite.")
            return
        }

        let coordinator = ClackinatorCoordinator(
            channel: .direct,
            defaults: defaults,
            soundPackCatalog: catalog,
            permissionManager: PermissionManagerMock(),
            launchAtLoginManager: LaunchAtLoginManagerMock()
        )

        coordinator.selectedSoundPackID = importedPack.id
        coordinator.deleteCustomSoundPack(id: importedPack.id)

        XCTAssertEqual(coordinator.selectedSoundPackID, coordinator.builtInSoundPacks.first?.id)
        XCTAssertTrue(coordinator.customSoundPacks.isEmpty)
        defaults.removePersistentDomain(forName: suiteName)
    }

    private final class Source: KeyboardEventSource {
        let backend: KeyboardCaptureBackend = .eventMonitor
        var onKeyEvent: ((KeyEvent) -> Void)?
        var stopped = false
        func start() -> Bool { true }
        func stop() { stopped = true }
    }

    func testBackgroundAccessTransitionsWakeAndShutdown() async throws {
        let suite = "Clackinator.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "hasCompletedOnboarding")
        let permission = PermissionManagerMock()
        permission.granted = false
        let coordinator = ClackinatorCoordinator(
            channel: .appStore, defaults: defaults, permissionManager: permission,
            launchAtLoginManager: LaunchAtLoginManagerMock()
        )
        var sources: [Source] = []
        var statuses: [KeyboardPermissionStatus] = []
        coordinator.makeSource = { _, status, handler in
            let source = Source()
            source.onKeyEvent = handler
            sources.append(source)
            statuses.append(status)
            return source
        }
        coordinator.start()
        coordinator.start()
        permission.granted = true
        coordinator.refreshPermissionStatus()
        coordinator.refreshPermissionStatus()
        permission.granted = false
        coordinator.refreshPermissionStatus()
        XCTAssertEqual(statuses, [.unknown, .granted, .unknown])
        XCTAssertTrue(sources.dropLast().allSatisfy(\.stopped))
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.didWakeNotification, object: nil)
        await Task.yield()
        XCTAssertEqual(sources.count, 4)
        coordinator.isEnabled = false
        XCTAssertTrue(sources.allSatisfy(\.stopped))
        coordinator.masterVolume = 0.23
        coordinator.selectedSoundPackID = "burst"
        XCTAssertEqual(defaults.double(forKey: "masterVolume"), 0.23)
        XCTAssertEqual(defaults.string(forKey: "selectedSoundPackID"), "burst")
        XCTAssertFalse(defaults.bool(forKey: "isEnabled"))
        coordinator.isEnabled = true
        coordinator.shutdown()
        permission.granted = true
        coordinator.refreshPermissionStatus()
        XCTAssertEqual(sources.count, 5)
        XCTAssertTrue(sources.allSatisfy(\.stopped), "Monitoring survived shutdown")
    }

    func testNoPermissionUsesLocalOnlyForBothChannels() throws {
        for channel in AppChannel.allCases {
            let source = KeyboardEventSourceFactory.make(channel: channel, permissionStatus: .denied) { _ in }
            defer { source.stop() }
            let monitor = try XCTUnwrap(source as? MonitorKeyboardEventSource)
            XCTAssertFalse(monitor.hasGlobalMonitor)
            XCTAssertTrue(monitor.hasLocalMonitor)
        }
    }

    func testUnavailableOutputDoesNotScheduleOrRetryOnEveryKey() {
        let playback = AudioPlaybackEngine()
        var attempts = 0
        playback.startEngine = { _ in
            attempts += 1
            throw CocoaError(.fileReadUnknown)
        }
        let press = KeyEvent(keyCode: 49, phase: .down, isRepeat: false, modifiers: [], timestamp: 0)
        for _ in 0..<100 { XCTAssertFalse(playback.play(press)) }
        XCTAssertLessThanOrEqual(attempts, 1)
        XCTAssertTrue(playback.failed)
        XCTAssertNil(playback.engine)
        playback.reset()
        playback.setMasterVolume(0)
        XCTAssertFalse(playback.play(press))
        XCTAssertFalse(playback.failed)
        XCTAssertNil(playback.engine)
    }

    func testLiveOutputRestartAndRapidTyping() async throws {
        guard ProcessInfo.processInfo.environment["CLACK_LIVE_AUDIO"] == "1" else {
            throw XCTSkip("Set TEST_RUNNER_CLACK_LIVE_AUDIO=1 on a Mac with an audio output.")
        }
        let playback = AudioPlaybackEngine(poolSize: 4)
        defer { playback.reset() }
        playback.setMasterVolume(0.035)
        let press = KeyEvent(keyCode: 49, phase: .down, isRepeat: false, modifiers: [], timestamp: 0)
        let repeated = KeyEvent(keyCode: 49, phase: .down, isRepeat: true, modifiers: [], timestamp: 0)
        XCTAssertTrue(playback.play(press))
        let original = try XCTUnwrap(playback.engine)
        original.stop()
        XCTAssertTrue(playback.play(press), "Stopped engine did not recover")
        let recovered = try XCTUnwrap(playback.engine)
        XCTAssertFalse(original === recovered)
        NotificationCenter.default.post(name: .AVAudioEngineConfigurationChange, object: recovered)
        await Task.yield()
        XCTAssertNil(playback.engine)
        for _ in 0..<100 { XCTAssertTrue(playback.play(press)) }
        XCTAssertFalse(playback.play(repeated))
        let graph = try XCTUnwrap(playback.engine)
        let rendered = expectation(description: "Nonzero samples reached the mixer")
        rendered.assertForOverFulfill = false
        graph.mainMixerNode.installTap(onBus: 0, bufferSize: 512, format: nil) { buffer, _ in
            guard let data = buffer.floatChannelData?[0] else { return }
            if (0..<Int(buffer.frameLength)).contains(where: { abs(data[$0]) > 0.00001 }) {
                rendered.fulfill()
            }
        }
        defer { graph.mainMixerNode.removeTap(onBus: 0) }
        for pack in SoundPackLibrary.all {
            playback.activatePack(id: pack.id)
            XCTAssertTrue(playback.play(press))
            try await Task.sleep(for: .milliseconds(90))
        }
        await fulfillment(of: [rendered], timeout: 2)
    }
}
