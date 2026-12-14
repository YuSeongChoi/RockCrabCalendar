import Foundation
import XCTest
@testable import RockCrabDomain

final class QWERScheduleIdentityTests: XCTestCase {
    func testDocumentIdentitySurvivesEditsAndDistinguishesOtherDocuments() {
        let original = remote("candidate-1")
        var edited = remote("candidate-1")
        edited.title = "Corrected title"
        edited.date = edited.date.addingTimeInterval(3_600)

        XCTAssertEqual(edited.id, original.id)
        XCTAssertNotEqual(remote("candidate-2").id, original.id)
    }

    func testExplicitUUIDAndUUIDDocumentNameArePreserved() {
        let id = UUID()
        XCTAssertEqual(QWERScheduleIdentity.remoteID(documentID: "candidate", storedID: id), id)
        XCTAssertEqual(QWERScheduleIdentity.remoteID(documentID: id.uuidString, storedID: nil), id)
    }

    func testLegacyCacheIdentitySurvivesUniqueMatchAndFutureCorrections() throws {
        let legacy = schedule()
        let incoming = remote("candidate-1")
        let first = try XCTUnwrap(reconcile([incoming], previous: [legacy]).first)
        XCTAssertEqual(first.id, legacy.id)
        XCTAssertEqual(first.remoteDocumentID, incoming.remoteDocumentID)

        let cached = try JSONDecoder().decode(QWERScheduleItem.self, from: JSONEncoder().encode(first))
        var corrected = incoming
        corrected.title = "Corrected title"
        corrected.startTime = corrected.date.addingTimeInterval(3600)
        corrected.timeStatus = .timed
        XCTAssertEqual(reconcile([corrected], previous: [cached]).first?.id, legacy.id)
    }

    func testAmbiguousOrChangedLegacyContentIsNotAutomaticallyLinked() {
        let legacy = schedule()
        let duplicates = [remote("candidate-1"), remote("candidate-2")]
        XCTAssertEqual(reconcile(duplicates, previous: [legacy]).map(\.id), duplicates.map(\.id))
        XCTAssertEqual(reconcile([duplicates[0]], previous: [legacy, schedule()]).first?.id, duplicates[0].id)

        var changed = duplicates[0]
        changed.date = changed.date.addingTimeInterval(86_400)
        XCTAssertEqual(reconcile([changed], previous: [legacy]).first?.id, changed.id)
    }

    func testCachedIDIsNotReusedWhenPresentInAnotherIncomingSchedule() {
        let legacy = schedule()
        var different = legacy
        different.title = "Local event"
        let fetched = [remote("candidate-1"), different]
        XCTAssertEqual(reconcile(fetched, previous: [legacy]).map(\.id), fetched.map(\.id))
    }

    private func reconcile(_ fetched: [QWERScheduleItem], previous: [QWERScheduleItem]) -> [QWERScheduleItem] {
        QWERScheduleIdentity.preserveCachedIDs(in: fetched, previous: previous)
    }

    private func remote(_ documentID: String) -> QWERScheduleItem {
        var item = schedule()
        item.id = QWERScheduleIdentity.remoteID(documentID: documentID, storedID: nil)
        item.remoteDocumentID = documentID
        return item
    }

    private func schedule() -> QWERScheduleItem {
        QWERScheduleItem(
            title: "Singapore show",
            date: Date(timeIntervalSince1970: 1_797_606_000),
            isAllDay: false,
            place: "Singapore",
            members: [.Q],
            category: .concert
        )
    }
}
