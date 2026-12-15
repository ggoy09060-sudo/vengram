import Foundation
import XCTest

// Host tests of «Записывать звонки» as one choice (2026-10-27), compiled together with
// Sources/Settings/VGCallRecordingMode.swift only.
// Run: ./build-input/bazel-9.2.0-darwin-arm64 test //Vengram/Features/CallsMedia:VGCallRecordingModeTests

final class VGCallRecordingModeTests: XCTestCase {
    func testMergeOfTheTwoOldSwitches() {
        // Nothing stored: keep the default.
        XCTAssertNil(VGCallRecordingMode.merged(audio: nil, video: nil))
        // Video on wins, also without audio (a video-only setting is not a choice any more).
        XCTAssertEqual(VGCallRecordingMode.merged(audio: true, video: true), .audioAndVideo)
        XCTAssertEqual(VGCallRecordingMode.merged(audio: false, video: true), .audioAndVideo)
        XCTAssertEqual(VGCallRecordingMode.merged(audio: nil, video: true), .audioAndVideo)
        // Audio only.
        XCTAssertEqual(VGCallRecordingMode.merged(audio: true, video: false), .audio)
        XCTAssertEqual(VGCallRecordingMode.merged(audio: true, video: nil), .audio)
        // Both stored off, or one stored off and the other never written.
        XCTAssertEqual(VGCallRecordingMode.merged(audio: false, video: false), .off)
        XCTAssertEqual(VGCallRecordingMode.merged(audio: false, video: nil), .off)
        XCTAssertEqual(VGCallRecordingMode.merged(audio: nil, video: false), .off)
    }

    func testWhatEachChoiceRecords() {
        XCTAssertFalse(VGCallRecordingMode.off.isOn)
        XCTAssertFalse(VGCallRecordingMode.off.recordsVideo)
        XCTAssertTrue(VGCallRecordingMode.audio.isOn)
        XCTAssertFalse(VGCallRecordingMode.audio.recordsVideo)
        XCTAssertTrue(VGCallRecordingMode.audioAndVideo.isOn)
        XCTAssertTrue(VGCallRecordingMode.audioAndVideo.recordsVideo)
    }

    func testStoredValues() {
        // The raw values are what `calls.record` stores: they must not change.
        XCTAssertEqual(VGCallRecordingMode.allCases.map(\.rawValue), ["off", "audio", "audioAndVideo"])
        for mode in VGCallRecordingMode.allCases {
            XCTAssertEqual(VGCallRecordingMode.resolved(mode.rawValue), mode)
        }
        XCTAssertEqual(VGCallRecordingMode.resolved(""), .off)
        XCTAssertEqual(VGCallRecordingMode.resolved("video"), .off)
    }
}
