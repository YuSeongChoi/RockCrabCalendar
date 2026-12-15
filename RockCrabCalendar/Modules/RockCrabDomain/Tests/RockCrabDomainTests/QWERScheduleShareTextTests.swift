import Foundation
import RockCrabDomain
import XCTest

final class QWERScheduleShareTextTests: XCTestCase {
    func testShareUsesSingaporeDayNotKoreanNextDay() throws {
        let iso = ISO8601DateFormatter()
        let start = try XCTUnwrap(iso.date(from: "2027-01-08T15:30:00Z"))
        let day = try XCTUnwrap(iso.date(from: "2027-01-08T15:00:00Z"))
        let item = QWERScheduleItem(title: "QWER", date: day, isAllDay: false, startTime: start,
                                    place: "The Theatre at Mediacorp", members: [.Q], category: .concert)
        let store = try XCTUnwrap(URL(string: "https://apps.apple.com/app/id6752741744"))
        let text = QWERScheduleShareText.make(for: item, locale: Locale(identifier: "en_GB"), storeURL: store)
        XCTAssertTrue(text.contains("8 Jan 2027"))
        XCTAssertTrue(text.contains("23:30 SGT"))
        XCTAssertFalse(text.contains("KST"))
        XCTAssertEqual(text.split(separator: "\n").last.map(String.init), store.absoluteString)
    }

    func testShareUsesLocalizedUnspecifiedTimeWithoutMidnight() throws {
        let item = QWERScheduleItem(title: "QWER", date: Date(timeIntervalSince1970: 1_797_606_000),
                                    isAllDay: false, place: "", members: [.Q], category: .concert)
        let store = try XCTUnwrap(URL(string: "https://apps.apple.com/app/id6752741744"))
        for (locale, status) in [("ko_KR", "시간 미정"), ("en_US", "Time TBD"), ("ja_JP", "時間未定")] {
            let text = QWERScheduleShareText.make(for: item, locale: Locale(identifier: locale), storeURL: store)
            XCTAssertTrue(text.contains(status))
            XCTAssertFalse(text.contains("00:00"))
            XCTAssertFalse(text.contains("KST"))
        }
    }
}
