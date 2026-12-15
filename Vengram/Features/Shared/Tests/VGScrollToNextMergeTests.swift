import Foundation
import XCTest

// Host tests of «Без перехода к следующему каналу и теме» as one switch (2026-10-27), compiled together
// with Sources/Messages/VGScrollToNextMerge.swift (target VGFeaturesSharedTests).
// Run: ./build-input/bazel-9.2.0-darwin-arm64 test //Vengram/Features/Shared:VGFeaturesSharedTests

final class VGScrollToNextMergeTests: XCTestCase {
    func testEitherOldSwitchTurnsTheOneOn() {
        XCTAssertNil(VGScrollToNextMerge.merged(channel: nil, topic: nil))
        XCTAssertEqual(VGScrollToNextMerge.merged(channel: true, topic: nil), true)
        XCTAssertEqual(VGScrollToNextMerge.merged(channel: nil, topic: true), true)
        XCTAssertEqual(VGScrollToNextMerge.merged(channel: true, topic: false), true)
        XCTAssertEqual(VGScrollToNextMerge.merged(channel: false, topic: true), true)
        XCTAssertEqual(VGScrollToNextMerge.merged(channel: true, topic: true), true)
    }

    func testBothStoredOffStaysOff() {
        XCTAssertEqual(VGScrollToNextMerge.merged(channel: false, topic: false), false)
        XCTAssertEqual(VGScrollToNextMerge.merged(channel: false, topic: nil), false)
        XCTAssertEqual(VGScrollToNextMerge.merged(channel: nil, topic: false), false)
    }
}
