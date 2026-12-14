import Foundation
import RockCrabDomain
import XCTest

final class QWERScheduleNextEventTests: XCTestCase {
    func testOnlyLaterDaysAreEligibleAndEarliestTimedRoundWins() {
        let now = Date(timeIntervalSince1970: 1_797_606_000)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 9 * 3600)!
        let today = item(day: now)
        let tomorrow = now.addingTimeInterval(86_400)
        let unspecified = item(day: tomorrow)
        let first = item(day: tomorrow, start: tomorrow.addingTimeInterval(36_000))
        let second = item(day: tomorrow, start: tomorrow.addingTimeInterval(72_000))
        let later = item(day: tomorrow.addingTimeInterval(86_400))

        XCTAssertEqual(QWERScheduleNextEvent.afterToday(
            [later, second, today, unspecified, first], now: now, calendar: calendar
        )?.id, first.id)
        XCTAssertNil(QWERScheduleNextEvent.afterToday([today], now: now, calendar: calendar))
    }

    private func item(day: Date, start: Date? = nil) -> QWERScheduleItem {
        QWERScheduleItem(
            title: "QWER 공연", date: day, isAllDay: false, startTime: start,
            place: "서울", members: [.Q], category: .concert
        )
    }
}
