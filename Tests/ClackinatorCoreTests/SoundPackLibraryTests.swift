import AVFoundation
import XCTest
@testable import ClackinatorCore

final class SoundPackLibraryTests: XCTestCase {
    func testBuiltInPackNamesStayStable() {
        let packNames = SoundPackLibrary.all.map(\.name)

        XCTAssertEqual(packNames, ["Linear", "Tactile", "Clicky", "Burst", "Workbench"])
    }

    func testEveryPackContainsPrimaryKeyClassesForKeyDown() {
        let requiredClasses: [KeyClass] = [.standard, .space, .return, .delete, .modifier]

        for pack in SoundPackLibrary.all {
            for keyClass in requiredClasses {
                XCTAssertTrue(pack.hasSamples(for: keyClass, phase: .down), "\(pack.name) is missing \(keyClass.rawValue) down samples.")
            }
        }
    }

    func testEveryPackContainsReleaseSamples() {
        for pack in SoundPackLibrary.all {
            XCTAssertTrue(pack.hasSamples(for: .standard, phase: .up))
            XCTAssertTrue(pack.hasSamples(for: .space, phase: .up))
        }
    }

    func testEveryKeySoundsAndReturnsToSilenceWithHeadroom() throws {
        for pack in SoundPackLibrary.all {
            for key in KeyClass.allCases {
                for phase in KeyPhase.allCases {
                    XCTAssertTrue(pack.hasSamples(for: key, phase: phase))
                    let buffer = try XCTUnwrap(pack.randomBuffer(for: key, phase: phase))
                    let samples = UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))
                    XCTAssertEqual(samples.first, 0)
                    XCTAssertEqual(samples.last, 0)
                    XCTAssertTrue(samples.allSatisfy { $0.isFinite && abs($0) <= 0.62 })
                    XCTAssertGreaterThan(samples.map(abs).max()!, 0.02)
                }
            }
        }
    }
}
