import Foundation
import XCTest

// Host tests of «Скругление углов» (one setting since 2026-10-27), compiled together with
// Sources/Settings/VGAvatarCorners.swift only.
// Run: ./build-input/bazel-9.2.0-darwin-arm64 test //Vengram/Features/Interface:VGAvatarCornersTests

final class VGAvatarCornersTests: XCTestCase {
    func testShape() {
        XCTAssertFalse(VGAvatarCorners.isSquare(VGAvatarCorners.round))
        XCTAssertEqual(VGAvatarCorners.squareness("0"), 0.0)
        XCTAssertEqual(VGAvatarCorners.squareness("50"), 0.5)
        XCTAssertEqual(VGAvatarCorners.squareness("100"), 1.0)
        XCTAssertTrue(VGAvatarCorners.isSquare("25"))
        // Garbage and out-of-range values never break the shape.
        XCTAssertEqual(VGAvatarCorners.squareness("square"), 0.0)
        XCTAssertEqual(VGAvatarCorners.squareness("250"), 1.0)
        XCTAssertEqual(VGAvatarCorners.squareness("-5"), 0.0)
    }

    func testOptionsStartWithTheCircleAndEndWithTheSquare() {
        XCTAssertEqual(VGAvatarCorners.options.first, VGAvatarCorners.round)
        XCTAssertEqual(VGAvatarCorners.options.last, "100")
    }

    func testMergeOfBuild185() {
        // Off or never touched: the circle (the default), nothing to write.
        XCTAssertNil(VGAvatarCorners.merged(square: nil, squareness: nil))
        XCTAssertNil(VGAvatarCorners.merged(square: false, squareness: "50"))
        XCTAssertNil(VGAvatarCorners.merged(square: nil, squareness: "25"))
        // On: the level, absent = the old default 100.
        XCTAssertEqual(VGAvatarCorners.merged(square: true, squareness: nil), "100")
        XCTAssertEqual(VGAvatarCorners.merged(square: true, squareness: "50"), "50")
        XCTAssertEqual(VGAvatarCorners.merged(square: true, squareness: "75"), "75")
        // An odd stored value goes to the nearest level, never to the circle.
        XCTAssertEqual(VGAvatarCorners.merged(square: true, squareness: "0"), "25")
        XCTAssertEqual(VGAvatarCorners.merged(square: true, squareness: "x"), "100")
    }

    func testOldVengram() {
        XCTAssertNil(VGAvatarCorners.fromLegacy(square: nil, level: 50))
        XCTAssertNil(VGAvatarCorners.fromLegacy(square: false, level: 100))
        XCTAssertEqual(VGAvatarCorners.fromLegacy(square: true, level: nil), "100")
        XCTAssertEqual(VGAvatarCorners.fromLegacy(square: true, level: 40), "50")
        XCTAssertEqual(VGAvatarCorners.fromLegacy(square: true, level: 10), "25")
        XCTAssertEqual(VGAvatarCorners.fromLegacy(square: true, level: 90), "100")
    }
}
