import Foundation
import XCTest

// Host tests of the choices that replaced switch pairs and the nine screen-edge rows (2026-10-27),
// compiled together with Settings/Sources/VGAppearanceChoices.swift only.
// Run: ./build-input/bazel-9.2.0-darwin-arm64 test //Vengram/Features/Appearance:VGAppearanceChoicesTests

final class VGAppearanceChoicesTests: XCTestCase {
    // MARK: Hidden reactions and formatting

    func testHiddenReactionsFromTwoSwitches() {
        XCTAssertNil(VGHiddenReactions.merged(inChats: nil, inChannels: nil))
        XCTAssertNil(VGHiddenReactions.merged(inChats: false, inChannels: false))
        XCTAssertEqual(VGHiddenReactions.merged(inChats: true, inChannels: nil), .chats)
        XCTAssertEqual(VGHiddenReactions.merged(inChats: false, inChannels: true), .channels)
        XCTAssertEqual(VGHiddenReactions.merged(inChats: true, inChannels: true), .all)
    }

    func testHiddenReactionsPlaces() {
        for value in VGHiddenReactions.allCases {
            XCTAssertEqual(VGHiddenReactions(inChats: value.inChats, inChannels: value.inChannels), value)
        }
        XCTAssertFalse(VGHiddenReactions.off.inChats || VGHiddenReactions.off.inChannels)
        XCTAssertTrue(VGHiddenReactions.chats.inChats && !VGHiddenReactions.chats.inChannels)
        XCTAssertTrue(!VGHiddenReactions.channels.inChats && VGHiddenReactions.channels.inChannels)
        XCTAssertTrue(VGHiddenReactions.all.inChats && VGHiddenReactions.all.inChannels)
    }

    func testHiddenFormattingFromTwoSwitches() {
        XCTAssertNil(VGHiddenFormatting.merged(inIncoming: nil, inOutgoing: false))
        XCTAssertEqual(VGHiddenFormatting.merged(inIncoming: true, inOutgoing: nil), .incoming)
        XCTAssertEqual(VGHiddenFormatting.merged(inIncoming: nil, inOutgoing: true), .outgoing)
        XCTAssertEqual(VGHiddenFormatting.merged(inIncoming: true, inOutgoing: true), .all)
        for value in VGHiddenFormatting.allCases {
            XCTAssertEqual(VGHiddenFormatting(inIncoming: value.inIncoming, inOutgoing: value.inOutgoing), value)
        }
    }

    func testRawValuesAreStable() {
        // Stored in the settings file: never rename.
        XCTAssertEqual(VGHiddenReactions.allCases.map { $0.rawValue }, ["off", "chats", "channels", "all"])
        XCTAssertEqual(VGHiddenFormatting.allCases.map { $0.rawValue }, ["off", "incoming", "outgoing", "all"])
        XCTAssertEqual(VGEdgeStyle.allCases.map { $0.rawValue }, ["off", "blur", "gradient"])
    }

    // MARK: Screen edges

    func testNothingStoredWritesNothing() {
        XCTAssertNil(VGEdgeMerge.merged(VGEdgeMerge.Old()))
        XCTAssertNil(VGEdgeMerge.merged(VGEdgeMerge.Old(blur: false, blurColor: "", gradient: false)))
    }

    func testBlurKeepsItsValues() {
        let merge = VGEdgeMerge.merged(VGEdgeMerge.Old(blur: true, blurColor: "112233", blurSize: 120.0, blurIntensity: 60.0, gradientColor: "445566", gradientSize: 30.0))
        XCTAssertEqual(merge, VGEdgeMerge(style: .blur, color: "112233", size: 120.0, intensity: 60.0))
    }

    func testBlurWithDefaultsKeepsTheOldBlurHeight() {
        XCTAssertEqual(VGEdgeMerge.merged(VGEdgeMerge.Old(blur: true)), VGEdgeMerge(style: .blur, size: 80.0))
    }

    func testGradientKeepsItsOldDefaultHeight() {
        // The gradient was 40 pt by default; the group's default is 80, so 40 is written.
        let merge = VGEdgeMerge.merged(VGEdgeMerge.Old(blurSize: 100.0, gradient: true, gradientHideInChatList: true))
        XCTAssertEqual(merge, VGEdgeMerge(style: .gradient, size: 40.0, hideInChatList: true))
    }

    func testBothOnPicksTheBlur() {
        let merge = VGEdgeMerge.merged(VGEdgeMerge.Old(blur: true, blurIntensity: 70.0, gradient: true, gradientColor: "AABBCC", gradientSize: 20.0, gradientIntensity: 30.0))
        XCTAssertEqual(merge?.style, .blur)
        XCTAssertNil(merge?.color)
        XCTAssertEqual(merge?.size, 80.0)
        XCTAssertEqual(merge?.intensity, 70.0)
    }

    func testBothOffKeepsTunedValuesBlurFirst() {
        let merge = VGEdgeMerge.merged(VGEdgeMerge.Old(blur: false, blurSize: 64.0, gradient: false, gradientColor: "AABBCC", gradientSize: 20.0, gradientIntensity: 30.0))
        XCTAssertEqual(merge, VGEdgeMerge(style: .off, color: "AABBCC", size: 64.0, intensity: 30.0))
    }

    func testValuesAreClamped() {
        let merge = VGEdgeMerge.merged(VGEdgeMerge.Old(blur: true, blurSize: 500.0, blurIntensity: -5.0))
        XCTAssertEqual(merge?.size, VGEdgeStyle.sizeRange.upperBound)
        XCTAssertEqual(merge?.intensity, 0.0)
        XCTAssertEqual(VGEdgeMerge.merged(VGEdgeMerge.Old(gradient: true, gradientSize: 1.0))?.size, VGEdgeStyle.sizeRange.lowerBound)
    }
}
