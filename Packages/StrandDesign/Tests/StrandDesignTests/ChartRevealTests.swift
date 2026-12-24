import XCTest
@testable import StrandDesign

final class ChartRevealTests: XCTestCase {
    func testEveryBarStartsEmptyAndLandsFull() {
        for bars in [1, 2, 7, 30, 365] {
            let end = ChartRevealMath.duration(bars: bars)
            for position in [0, 0.5, 1.0] {
                XCTAssertEqual(ChartRevealMath.growth(position: position, bars: bars, time: 0), 0, "\(bars)")
                XCTAssertEqual(ChartRevealMath.growth(position: position, bars: bars, time: end), 1, accuracy: 1e-9)
            }
        }
    }

    func testBarsArriveInOrderAndLongRangesDoNotTakeLonger() {
        XCTAssertGreaterThan(ChartRevealMath.growth(position: 0, bars: 7, time: 0.3),
                             ChartRevealMath.growth(position: 1, bars: 7, time: 0.3))
        XCTAssertEqual(ChartRevealMath.duration(bars: 1), 0.5, accuracy: 1e-9)
        XCTAssertEqual(ChartRevealMath.duration(bars: 365), ChartRevealMath.duration(bars: 7), accuracy: 1e-9)
    }

    func testScaledAxisLabelsAreRoundOnTheDisplayedScale() {
        let labels = TrendChart.scaledTicks(in: 0...100, factor: 0.21).map { ($0 * 0.21 * 1000).rounded() / 1000 }
        XCTAssertEqual(labels, [0, 5, 10, 15, 20])
        let narrow = TrendChart.scaledTicks(in: 40...52, factor: 0.21).map { ($0 * 0.21 * 1000).rounded() / 1000 }
        XCTAssertEqual(narrow, [9, 10])
    }
}
