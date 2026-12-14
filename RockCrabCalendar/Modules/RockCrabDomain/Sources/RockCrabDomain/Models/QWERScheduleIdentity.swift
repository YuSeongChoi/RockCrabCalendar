import CryptoKit
import Foundation

public enum QWERScheduleIdentity {
    public static func remoteID(documentID: String, storedID: UUID?) -> UUID {
        if let id = storedID ?? UUID(uuidString: documentID) { return id }

        return hashedID("qwer:schedules:" + documentID)
    }

    static func bundledID(key: String) -> UUID {
        hashedID("qwer:bundle:" + key)
    }

    private static func hashedID(_ key: String) -> UUID {
        var bytes = Array(SHA256.hash(data: Data(key.utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0f) | 0x80
        bytes[8] = (bytes[8] & 0x3f) | 0x80
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }

    static func preserveCachedIDs(
        in fetched: [QWERScheduleItem],
        previous: [QWERScheduleItem]
    ) -> [QWERScheduleItem] {
        let previousByDocument = Dictionary(grouping: previous.compactMap { item in
            item.remoteDocumentID.map { ($0, item) }
        }, by: { $0.0 })
        let incomingIDs = Set(fetched.map(\.id))
        let previousIDCounts = Dictionary(grouping: previous, by: \.id)
        let previousByContent = Dictionary(grouping: previous, by: LegacyKey.init)
        let fetchedByContent = Dictionary(grouping: fetched, by: LegacyKey.init)

        return fetched.map { item in
            guard let documentID = item.remoteDocumentID else { return item }
            var old: QWERScheduleItem?
            if let matches = previousByDocument[documentID], matches.count == 1 {
                old = matches.first?.1
            } else if previousByDocument[documentID] == nil,
                      item.id == remoteID(documentID: documentID, storedID: nil),
                      UUID(uuidString: documentID) == nil {
                // Upgrade legacy caches only if the exact occurrence is unambiguous on both sides.
                let key = LegacyKey(item)
                if let matches = previousByContent[key], matches.count == 1,
                   fetchedByContent[key]?.count == 1, matches[0].remoteDocumentID == nil {
                    old = matches[0]
                }
            }
            guard let old, previousIDCounts[old.id]?.count == 1,
                  old.id != item.id, !incomingIDs.contains(old.id) else { return item }
            var result = item
            result.id = old.id
            return result
        }
    }

    private struct LegacyKey: Hashable {
        let title: String
        let date: Date
        let place: String
        let category: String
        let timeStatus: String
        let start: Date?
        let end: Date?

        init(_ item: QWERScheduleItem) {
            title = item.title
            date = item.date
            place = item.place
            category = item.category.rawValue
            timeStatus = item.timeStatus.rawValue
            start = item.startTime
            end = item.endTime
        }
    }
}
