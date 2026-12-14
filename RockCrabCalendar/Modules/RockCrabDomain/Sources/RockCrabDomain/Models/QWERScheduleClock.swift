import Foundation

public enum QWERScheduleClock {
    private static let korea = TimeZone(identifier: "Asia/Seoul") ?? TimeZone(secondsFromGMT: 32_400)!

    // Exact venue names only. Unknown venues keep the legacy KST representation.
    private static let venueZones = [
        "the theatre at mediacorp": "Asia/Singapore",
        "asiaworld-expo hall 10": "Asia/Hong_Kong",
        "zepp divercity": "Asia/Tokyo",
        "spotify o-east": "Asia/Tokyo",
        "타이베이돔": "Asia/Taipei",
        "대만 타이베이 아레나": "Asia/Taipei",
        "대만 가오슝 내셔널 스타디움": "Asia/Taipei"
    ]

    public static func venueTimeZone(for place: String) -> TimeZone? {
        let key = place.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return venueZones[key].flatMap(TimeZone.init(identifier:))
    }

    public static func timeZone(for place: String) -> TimeZone {
        venueTimeZone(for: place) ?? korea
    }

    public static func calendarDay(for item: QWERScheduleItem, in calendar: Calendar) -> Date {
        var source = Calendar(identifier: .gregorian)
        let instant: Date
        if let venue = venueTimeZone(for: item.place), let start = item.startTime {
            source.timeZone = venue
            instant = start
        } else if item.remoteDocumentID != nil || venueTimeZone(for: item.place) != nil {
            source.timeZone = korea
            instant = item.date
        } else {
            return calendar.startOfDay(for: item.date)
        }
        var target = Calendar(identifier: .gregorian)
        target.timeZone = calendar.timeZone
        let components = source.dateComponents([.year, .month, .day], from: instant)
        return target.date(from: components) ?? calendar.startOfDay(for: item.date)
    }

    public static func label(for zone: TimeZone, at date: Date) -> String {
        if zone.identifier == "Asia/Seoul" { return "KST" }
        if zone.identifier == "Asia/Singapore" { return "SGT" }
        if zone.identifier == "Asia/Tokyo" { return "JST" }
        if zone.identifier == "Asia/Hong_Kong" { return "HKT" }
        return zone.abbreviation(for: date) ?? zone.identifier
    }
}
