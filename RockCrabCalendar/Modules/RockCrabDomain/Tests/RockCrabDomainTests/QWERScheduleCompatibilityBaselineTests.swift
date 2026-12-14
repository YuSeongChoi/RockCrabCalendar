import Foundation
import XCTest
import RockCrabShared
@testable import RockCrabDomain

final class QWERScheduleCompatibilityBaselineTests: XCTestCase {
    private struct Fixture: Encodable {
        let id: UUID?
        let title = "Singapore show"
        let date: Date
        let time: String
        let isAllDay: Bool
        let startTime: Date?
        let timeStatus: QWERScheduleItem.TimeStatus?
        let place = "Singapore"
        let shouldNotify: Bool
        let notificationLeadTime: NotificationLeadTime?
        let members = ["Q"]
        let category = "공연"
    }

    // 2026-12-19 00:00 KST and 19:00 SGT; fixed to avoid device timezone.
    private let eventDay = Date(timeIntervalSince1970: 1_797_606_000)
    private let start = Date(timeIntervalSince1970: 1_797_678_000)
    private let existingID = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1))

    func testLocalRoundTripPreservesRecordAndNotificationIdentity() throws {
        let schedule = try decode(fixture(id: existingID, start: start, shouldNotify: true))
        let restored = try JSONDecoder().decode(QWERScheduleItem.self, from: JSONEncoder().encode(schedule))

        XCTAssertEqual(restored.id, existingID)
        XCTAssertEqual(restored.date, eventDay)
        XCTAssertEqual(restored.startTime, start)
        XCTAssertNil(restored.endTime)
        XCTAssertEqual(restored.timeStatus, .timed)
        XCTAssertEqual(restored.category, .concert)
        XCTAssertTrue(restored.shouldNotify)
        XCTAssertEqual(restored.notificationLeadTime, .tenMinutes)
    }

    func testLegacyTimeOnlyDoesNotAcquireAnEndTime() throws {
        let schedule = try decode(fixture(time: "19:00"))

        XCTAssertEqual(schedule.date, eventDay)
        XCTAssertEqual(schedule.timeStatus, .timed)
        XCTAssertEqual(schedule.startTime, Date(timeIntervalSince1970: 1_797_674_400))
        XCTAssertNil(schedule.endTime)
    }

    func testMissingTimeAndAllDayAreNotInterchangeable() throws {
        let unspecified = try decode(fixture(status: .unspecified))
        let allDay = try decode(fixture(isAllDay: true, status: .allDay))

        XCTAssertEqual(unspecified.timeStatus, .unspecified)
        XCTAssertEqual(allDay.timeStatus, .allDay)
        XCTAssertNil(unspecified.startTime)
        XCTAssertNil(allDay.startTime)
    }

    func testExplicitUnspecifiedIgnoresStaleLegacyAndAbsoluteTimes() throws {
        let schedule = try decode(fixture(time: "19:00", start: start, status: .unspecified))

        XCTAssertEqual(schedule.timeStatus, .unspecified)
        XCTAssertFalse(schedule.isAllDay)
        XCTAssertNil(schedule.startTime)
    }

    func testInvalidLegacyTimeDoesNotCreateAnInstant() throws {
        let schedule = try decode(fixture(time: "25:00"))

        XCTAssertEqual(schedule.timeStatus, .unspecified)
        XCTAssertNil(schedule.startTime)
    }

    func testMissingPayloadIDStillDecodesAndRemainsStableOnceCached() throws {
        // This covers the Codable payload, not the Firestore document-ID mapper.
        let schedule = try decode(fixture(start: start))
        let cached = try JSONDecoder().decode(QWERScheduleItem.self, from: JSONEncoder().encode(schedule))

        XCTAssertEqual(cached.id, schedule.id)
        XCTAssertEqual(cached.startTime, start)
    }

    func testConsecutiveSameTitleAndPlaceRemainDistinctOnLocalRoundTrip() throws {
        let secondID = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2))
        let first = try decode(fixture(id: existingID, start: start))
        let second = try decode(Fixture(
            id: secondID,
            date: eventDay.addingTimeInterval(86_400),
            time: "",
            isAllDay: false,
            startTime: start.addingTimeInterval(86_400),
            timeStatus: .timed,
            shouldNotify: false,
            notificationLeadTime: nil
        ))
        let cached = try JSONDecoder().decode([QWERScheduleItem].self, from: JSONEncoder().encode([first, second]))

        XCTAssertEqual(cached.map(\.id), [existingID, secondID])
        XCTAssertEqual(cached.map(\.date), [eventDay, eventDay.addingTimeInterval(86_400)])
        XCTAssertEqual(Set(cached.map(\.title)).count, 1)
        XCTAssertEqual(Set(cached.map(\.place)).count, 1)
    }

    private func fixture(
        id: UUID? = nil,
        time: String = "",
        isAllDay: Bool = false,
        start: Date? = nil,
        status: QWERScheduleItem.TimeStatus? = nil,
        shouldNotify: Bool = false
    ) -> Fixture {
        Fixture(
            id: id,
            date: eventDay,
            time: time,
            isAllDay: isAllDay,
            startTime: start,
            timeStatus: status,
            shouldNotify: shouldNotify,
            notificationLeadTime: shouldNotify ? .tenMinutes : nil
        )
    }

    private func decode(_ fixture: Fixture) throws -> QWERScheduleItem {
        try JSONDecoder().decode(QWERScheduleItem.self, from: JSONEncoder().encode(fixture))
    }
}
