import XCTest
import WhoopStore
@testable import Strand

final class DaySummaryTests: XCTestCase {
    private func day(_ key: String, recovery: Double?, sleep: Double? = nil, rhr: Int? = nil) -> DailyMetric {
        DailyMetric(day: key, totalSleepMin: sleep, efficiency: nil, deepMin: nil, remMin: nil, lightMin: nil,
                    disturbances: nil, restingHr: rhr, avgHrv: nil, recovery: recovery, strain: nil, exerciseCount: nil)
    }

    func testNeedsBothScores() {
        let scored = day("2026-01-02", recovery: 70)
        XCTAssertNil(DaySummary(today: scored, yesterday: nil))
        XCTAssertNil(DaySummary(today: nil, yesterday: scored))
        XCTAssertNil(DaySummary(today: scored, yesterday: day("2026-01-01", recovery: nil)))
    }

    func testStatesEachDifference() {
        let low = day("a", recovery: 60, sleep: 400, rhr: 58), high = day("b", recovery: 69, sleep: 448, rhr: 56)
        let better = DaySummary(today: high, yesterday: low), worse = DaySummary(today: low, yesterday: high)
        XCTAssertNotEqual(better?.title, worse?.title)
        XCTAssertTrue(better?.detail.contains("48") == true && better?.detail.contains("2") == true)
        XCTAssertNotEqual(better?.detail, worse?.detail)
    }

    /// The title compares the rounded scores on screen, so it cannot claim a rise the numbers do not show.
    func testRoundedTieAndMissingInputsStayQuiet() {
        let tie = DaySummary(today: day("b", recovery: 70.4), yesterday: day("a", recovery: 69.6))
        XCTAssertEqual(tie, DaySummary(today: day("b", recovery: 70), yesterday: day("a", recovery: 70)))
        XCTAssertEqual(tie?.detail, "")
    }
}
