import XCTest
@testable import ClackinatorCore

final class SampledSoundPackRendererTests: XCTestCase {
    @MainActor
    func testSilentRecordingCannotBecomeASilentPack() throws {
        let directory = try AudioTestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = try AudioTestSupport.makeTransientWAV(in: directory, transientFrames: [])
        let catalog = SoundPackCatalog(customStore: CustomSoundPackStore(baseURL: directory))
        XCTAssertThrowsError(try catalog.importPack(from: file))
        XCTAssertTrue(catalog.availableCustomPacks.isEmpty)
        let reopened = CustomSoundPackStore(baseURL: directory)
        XCTAssertTrue(try reopened.loadRecords().isEmpty, "Silent import left a saved record")
    }

    func testTransientFallbackStillCreatesUsableSamples() throws {
        let directory = try AudioTestSupport.temporaryDirectory()
        let sourceURL = try AudioTestSupport.makeTransientWAV(
            in: directory,
            name: "fallback.wav",
            transientFrames: [22_050]
        )

        let sampleGroups = try SampledSoundPackRenderer.renderSamples(
            from: [sourceURL],
            seedPrefix: "fallback",
            pitchJitterRange: -0.02...0.02
        )

        XCTAssertFalse(sampleGroups[SoundSampleKey(keyClass: .standard, phase: .down)]?.isEmpty ?? true)
        XCTAssertFalse(sampleGroups[SoundSampleKey(keyClass: .space, phase: .up)]?.isEmpty ?? true)
    }
}
