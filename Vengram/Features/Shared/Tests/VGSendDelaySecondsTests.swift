import Foundation
import XCTest

// Host tests of the one send delay (since 2026-10-27), compiled together with
// Sources/GhostMode/VGSendDelaySeconds.swift (target VGFeaturesSharedTests).
// Run: ./build-input/bazel-9.2.0-darwin-arm64 test //Vengram/Features/Shared:VGFeaturesSharedTests

final class VGSendDelaySecondsTests: XCTestCase {
    func testDefaultIsTheLargerOldDefault() {
        XCTAssertEqual(VGSendDelaySeconds.defaultValue, 20.0)
        XCTAssertTrue(VGSendDelaySeconds.range.contains(VGSendDelaySeconds.defaultValue))
    }

    func testMergeTakesTheLargerOfTheTwo() {
        // Nothing stored: the default already is max(12, 20).
        XCTAssertNil(VGSendDelaySeconds.merged(text: nil, media: nil))
        XCTAssertEqual(VGSendDelaySeconds.merged(text: 30.0, media: nil), 30.0)
        XCTAssertEqual(VGSendDelaySeconds.merged(text: 15.0, media: nil), 20.0)
        XCTAssertEqual(VGSendDelaySeconds.merged(text: nil, media: 90.0), 90.0)
        XCTAssertEqual(VGSendDelaySeconds.merged(text: 45.0, media: 25.0), 45.0)
        XCTAssertEqual(VGSendDelaySeconds.merged(text: 12.0, media: 180.0), 180.0)
    }

    func testValuesStayInTheRange() {
        XCTAssertEqual(VGSendDelaySeconds.merged(text: 500.0, media: nil), 180.0)
        XCTAssertEqual(VGSendDelaySeconds.clamped(3.0), 12.0)
        XCTAssertEqual(VGSendDelaySeconds.clamped(.nan), VGSendDelaySeconds.defaultValue)
        XCTAssertEqual(VGSendDelaySeconds.clamped(61.0), 61.0)
    }
}
