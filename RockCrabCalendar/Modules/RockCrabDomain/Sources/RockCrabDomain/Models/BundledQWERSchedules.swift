import Foundation
import RockCrabShared

enum BundledQWERSchedules {
    private struct Entry: Decodable {
        let title: String
        let day: String
        let time: String
        let place: String
        let members: [QWERMember]
        let category: ScheduleCategory
        let isAllDay: Bool
    }

    static func load() -> [QWERScheduleItem] {
        do {
            guard let file = Bundle.module.url(forResource: "qwer-schedules", withExtension: "json") else {
                throw CocoaError(.fileNoSuchFile)
            }
            let entries = try JSONDecoder().decode([Entry].self, from: Data(contentsOf: file))
            let formatter = QWERScheduleItem.simpleDateFormatter
            return try entries.map { entry in
                guard let day = formatter.date(from: entry.day), formatter.string(from: day) == entry.day else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                let key = [entry.day, entry.title, entry.place, entry.category.rawValue].joined(separator: "|")
                return QWERScheduleItem(
                    id: QWERScheduleIdentity.bundledID(key: key),
                    title: entry.title,
                    date: day,
                    time: entry.time,
                    isAllDay: entry.isAllDay,
                    place: entry.place,
                    members: entry.members,
                    category: entry.category
                )
            }
        } catch {
            AppLogger.error("번들 QWER 일정 로드 실패: \(error.localizedDescription)", category: .qwerService)
            return []
        }
    }
}
