import Foundation
import XCTest
import RockCrabDomain

final class QWERScheduleRetentionTests: XCTestCase {
    func testLowerBoundRollsOverAtKoreanMidnight() throws {
        let clock = ISO8601DateFormatter()
        let before = try XCTUnwrap(clock.date(from: "2026-12-31T14:59:59Z"))
        let after = try XCTUnwrap(clock.date(from: "2026-12-31T15:00:00Z"))

        XCTAssertEqual(clock.string(from: QWERScheduleRetention.earliestPublicDate(now: before)),
                       "2024-12-31T15:00:00Z")
        XCTAssertEqual(clock.string(from: QWERScheduleRetention.earliestPublicDate(now: after)),
                       "2025-12-31T15:00:00Z")
    }
}
