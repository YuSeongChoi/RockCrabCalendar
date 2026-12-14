import Foundation

public enum QWERScheduleNextEvent {
    public static func afterToday(
        _ schedules: [QWERScheduleItem],
        now: Date,
        calendar: Calendar
    ) -> QWERScheduleItem? {
        let today = calendar.startOfDay(for: now)
        return schedules.lazy.filter { calendar.startOfDay(for: $0.date) > today }.min { lhs, rhs in
            let leftDay = calendar.startOfDay(for: lhs.date)
            let rightDay = calendar.startOfDay(for: rhs.date)
            if leftDay != rightDay { return leftDay < rightDay }
            let leftStart = lhs.startTime ?? .distantFuture
            let rightStart = rhs.startTime ?? .distantFuture
            if leftStart != rightStart { return leftStart < rightStart }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }
}
