import Foundation

public enum QWERScheduleNextEvent {
    public static func afterToday(
        _ schedules: [QWERScheduleItem],
        now: Date,
        calendar: Calendar
    ) -> QWERScheduleItem? {
        let today = calendar.startOfDay(for: now)
        return schedules.lazy.filter { QWERScheduleClock.calendarDay(for: $0, in: calendar) > today }.min { lhs, rhs in
            let leftDay = QWERScheduleClock.calendarDay(for: lhs, in: calendar)
            let rightDay = QWERScheduleClock.calendarDay(for: rhs, in: calendar)
            if leftDay != rightDay { return leftDay < rightDay }
            let leftStart = lhs.startTime ?? .distantFuture
            let rightStart = rhs.startTime ?? .distantFuture
            if leftStart != rightStart { return leftStart < rightStart }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }
}
