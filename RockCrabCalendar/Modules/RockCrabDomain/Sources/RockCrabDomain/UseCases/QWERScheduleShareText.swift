import Foundation

public enum QWERScheduleShareText {
    public static func make(for item: QWERScheduleItem, locale: Locale, storeURL: URL) -> String {
        let zone = QWERScheduleClock.timeZone(for: item.place)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = zone
        formatter.dateStyle = .medium
        formatter.timeStyle = item.startTime == nil ? .none : .short

        let date = item.startTime ?? QWERScheduleClock.calendarDay(for: item, in: calendar)
        let timing: String
        if item.startTime != nil {
            timing = "\(formatter.string(from: date)) \(QWERScheduleClock.label(for: zone, at: date))"
        } else {
            let isAllDay = item.isAllDay
            let status: String
            switch locale.languageCode {
            case "ja": status = isAllDay ? "終日" : "時間未定"
            case "ko": status = isAllDay ? "하루종일" : "시간 미정"
            default: status = isAllDay ? "All day" : "Time TBD"
            }
            timing = "\(formatter.string(from: date)) · \(status)"
        }
        return [item.title, [item.place, timing].filter { !$0.isEmpty }.joined(separator: " · "), storeURL.absoluteString]
            .joined(separator: "\n")
    }
}
