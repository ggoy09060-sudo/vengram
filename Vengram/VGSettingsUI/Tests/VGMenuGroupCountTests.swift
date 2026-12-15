import Foundation
import XCTest

// Host tests of the summary on an expandable row without a master switch (2026-10-27), compiled
// together with Sources/Model/VGMenuGroupCount.swift only.
// Run: ./build-input/bazel-9.2.0-darwin-arm64 test //Vengram/VGSettingsUI:VGSettingsUIModelTests

final class VGMenuGroupCountTests: XCTestCase {
    private func hidden(_ count: VGMenuGroupCount) -> String {
        return "скрыто: \(count.selected) из \(count.total)"
    }

    func testCountsTheVisibleChildren() {
        XCTAssertEqual(VGMenuGroupCount(values: [true, false, true, false]), VGMenuGroupCount(selected: 2, total: 4))
        XCTAssertEqual(VGMenuGroupCount(values: [false, false, false, false]), VGMenuGroupCount(selected: 0, total: 4))
        XCTAssertEqual(VGMenuGroupCount(values: [true, true, true, true]), VGMenuGroupCount(selected: 4, total: 4))
        XCTAssertEqual(VGMenuGroupCount(values: []), VGMenuGroupCount(selected: 0, total: 0))
    }

    func testNothingOnShowsNothing() {
        var calls = 0
        let summary = VGMenuGroupCount(values: [false, false, false, false]).summary { count in
            calls += 1
            return self.hidden(count)
        }
        XCTAssertNil(summary)
        // The feature's text is not even built.
        XCTAssertEqual(calls, 0)
        XCTAssertNil(VGMenuGroupCount(values: []).summary(self.hidden))
    }

    func testSummaryOfWhatIsOn() {
        XCTAssertEqual(VGMenuGroupCount(values: [true, false, true, false]).summary(self.hidden), "скрыто: 2 из 4")
        XCTAssertEqual(VGMenuGroupCount(values: [false, false, false, true]).summary(self.hidden), "скрыто: 1 из 4")
        XCTAssertEqual(VGMenuGroupCount(values: [true, true, true, true]).summary(self.hidden), "скрыто: 4 из 4")
    }
}
