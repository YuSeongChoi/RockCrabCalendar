import Foundation
import XCTest
import RockCrabDomain

final class QWERScheduleClockTests: XCTestCase {
    func testSingaporeLocalDateDoesNotShiftToTheKoreanNextDay() throws {
        let iso = ISO8601DateFormatter()
        let date = try XCTUnwrap(iso.date(from: "2027-01-08T15:00:00Z"))
        let start = try XCTUnwrap(iso.date(from: "2027-01-08T15:30:00Z"))
        let item = QWERScheduleItem(
            title: "QWER", date: date, isAllDay: false, startTime: start,
            place: "THE THEATRE AT MEDIACORP", members: [.Q], category: .concert,
            remoteDocumentID: "singapore-8"
        )
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))

        XCTAssertEqual(iso.string(from: QWERScheduleClock.calendarDay(for: item, in: calendar)),
                       "2027-01-08T08:00:00Z")
        XCTAssertEqual(item.displayTime, "23:30 SGT")
        let snapshot = CalendarWidgetSnapshotUseCase().makeSnapshot(
            period: .today, baseDate: start, qwerSchedules: [item], userSchedules: [], calendar: calendar
        )
        XCTAssertEqual(snapshot.map(\.startTime), [start])
    }

    func testUnknownVenueDoesNotInferAZoneFromCityText() {
        XCTAssertNil(QWERScheduleClock.venueTimeZone(for: "Tokyo unknown venue"))
        XCTAssertEqual(QWERScheduleClock.timeZone(for: "Tokyo unknown venue").identifier, "Asia/Seoul")
    }
}
