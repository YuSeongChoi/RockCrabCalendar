import Foundation
import RockCrabDomain
import XCTest

final class QWERScheduleCityAliasesTests: XCTestCase {
    func testTokyoAliasesWorkWithOneVenueAndNormalizeFullWidthQuery() {
        let event = makeEvent(title: "QWER 공연", venue: "Zepp DiverCity")
        let terms = QWERScheduleCityAliases.searchTerms(for: event).map(QWERScheduleCityAliases.normalize)
        for query in ["도쿄", "Tokyo", "東京", "ＴＯＫＹＯ"] {
            XCTAssertTrue(terms.contains(QWERScheduleCityAliases.normalize(query)), query)
        }
    }

    func testCityAliasDoesNotMatchAnUnrelatedWord() {
        XCTAssertTrue(QWERScheduleCityAliases.searchTerms(for: makeEvent(title: "Metokyo", venue: "Unknown")).isEmpty)
    }

    private func makeEvent(title: String, venue: String) -> QWERScheduleItem {
        QWERScheduleItem(title: title, date: Date(timeIntervalSince1970: 0), place: venue,
                         members: [.Q], category: .concert)
    }
}
