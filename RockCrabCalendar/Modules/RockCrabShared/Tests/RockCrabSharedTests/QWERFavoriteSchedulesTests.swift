import Foundation
import RockCrabShared
import XCTest

final class QWERFavoriteSchedulesTests: XCTestCase {
    func testFavoritesPersistByOccurrenceIDAndCanBeRemoved() throws {
        let suite = "QWERFavoriteSchedulesTests-\(UUID().uuidString)"
        let store = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { store.removePersistentDomain(forName: suite) }
        let first = UUID()
        let second = UUID()
        let saved = QWERFavoriteSchedules.toggle(first, in: [], store: store)
        _ = QWERFavoriteSchedules.toggle(second, in: saved, store: store)
        let reopened = try XCTUnwrap(UserDefaults(suiteName: suite))
        XCTAssertEqual(QWERFavoriteSchedules.load(from: reopened), [first, second])
        _ = QWERFavoriteSchedules.toggle(first, in: QWERFavoriteSchedules.load(from: reopened), store: reopened)
        XCTAssertEqual(QWERFavoriteSchedules.load(from: store), [second])
    }
}
