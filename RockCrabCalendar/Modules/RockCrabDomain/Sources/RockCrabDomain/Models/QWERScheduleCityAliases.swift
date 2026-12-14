import Foundation

public enum QWERScheduleCityAliases {
    private struct City {
        let names: [String]
        let venues: [String]
    }

    private static let cities = [
        City(names: ["도쿄", "Tokyo", "東京"], venues: ["Zepp DiverCity", "Spotify O-EAST"]),
        City(names: ["싱가포르", "Singapore", "シンガポール"], venues: ["The Theatre at Mediacorp"]),
        City(names: ["홍콩", "Hong Kong", "Hongkong", "香港"], venues: ["ASIAWORLD-EXPO HALL 10"]),
        City(names: ["타이베이", "Taipei", "台北", "臺北"], venues: ["타이베이돔", "대만 타이베이 아레나"])
    ]

    public static func searchTerms(for schedule: QWERScheduleItem) -> [String] {
        let place = normalize(schedule.place)
        let title = normalize(schedule.title)
        return cities.flatMap { city -> [String] in
            let isKnownVenue = city.venues.contains { normalize($0) == place }
            let namesCity = city.names.contains {
                let token = normalize($0)
                return place == token || title == token || title.hasSuffix(" " + token)
            }
            return isKnownVenue || namesCity ? city.names : []
        }
    }

    public static func normalize(_ value: String) -> String {
        value.precomposedStringWithCompatibilityMapping
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }
}
