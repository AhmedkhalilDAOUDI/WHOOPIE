import XCTest
@testable import StrandDesign

final class ScoreOrbTests: XCTestCase {
    /// A missing image draws nothing and raises nothing, so the orbs would vanish silently.
    func testEveryOrbImageLoads() {
        for kind in ScoreOrbKind.allCases { XCTAssertNotNil(OrbArt.image(kind), kind.rawValue) }
        XCTAssertNotNil(OrbArt.ice)
    }
}
