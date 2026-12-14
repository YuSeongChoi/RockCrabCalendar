//
//  QWERScheduleItem.swift
//  RockCrabCalendar
//
//  Created by YuSeongChoi on 7/23/25.
//

import Foundation
import RockCrabShared

public struct QWERScheduleItem: SchedulableItemProtocol, Identifiable, Codable {
    public enum TimeStatus: String, Codable, Equatable {
        case allDay
        case timed
        case unspecified
    }

    public var id: UUID
    public var remoteDocumentID: String?
    /// 스케줄명
    public var title: String
    /// 날짜
    public var date: Date
    /// 시간 (legacy, deprecated)
    private var legacyTime: String
    @available(*, deprecated, message: "Use isAllDay/startTime/endTime instead")
    public var time: String {
        get { legacyTime }
        set { legacyTime = newValue }
    }
    /// 하루종일 여부
    public var isAllDay: Bool { timeStatus == .allDay }
    /// 시작시간
    public var startTime: Date?
    /// 종료시간
    public var endTime: Date?
    /// 시간 상태(종일/시간있음/미정)
    public private(set) var timeStatus: TimeStatus
    /// 장소
    public var place: String
    /// 알람여부
    public var shouldNotify: Bool
    /// 일정별 알림 시각
    public var notificationLeadTime: NotificationLeadTime?
    /// 참석멤버
    public var members: [QWERMember]
    public var category: ScheduleCategory

    public init(
        id: UUID = UUID(),
        title: String,
        date: Date,
        time: String = "",
        isAllDay: Bool = true,
        startTime: Date? = nil,
        endTime: Date? = nil,
        timeStatus: TimeStatus? = nil,
        place: String,
        shouldNotify: Bool = false,
        notificationLeadTime: NotificationLeadTime? = nil,
        members: [QWERMember],
        category: ScheduleCategory,
        remoteDocumentID: String? = nil
    ) {
        self.id = id
        self.remoteDocumentID = remoteDocumentID
        self.title = title
        self.date = date
        self.legacyTime = time
        self.startTime = startTime
        self.endTime = endTime
        self.timeStatus = timeStatus ?? (isAllDay ? .allDay : .unspecified)
        self.place = place
        self.shouldNotify = shouldNotify
        self.notificationLeadTime = notificationLeadTime
        self.members = QWERMember.fixedSorted(members)
        self.category = category

        resolveTime(explicitStatus: timeStatus, legacyAllDay: isAllDay)
    }

    enum CodingKeys: String, CodingKey {
        case id
        case remoteDocumentID
        case title
        case date
        case time          // legacy keep
        case isAllDay
        case startTime
        case endTime
        case timeStatus
        case place
        case shouldNotify
        case notificationLeadTime
        case members
        case category
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // Local caches carry an ID. Remote readers resolve missing IDs from the document path.
        self.id = (try? container.decode(UUID.self, forKey: .id)) ?? UUID()
        self.remoteDocumentID = try? container.decode(String.self, forKey: .remoteDocumentID)
        self.title = try container.decode(String.self, forKey: .title)

        self.date = try container.decode(Date.self, forKey: .date)
        self.legacyTime = (try? container.decode(String.self, forKey: .time)) ?? ""

        self.startTime = try? container.decode(Date.self, forKey: .startTime)
        self.endTime = try? container.decode(Date.self, forKey: .endTime)
        let explicitStatus = try? container.decode(TimeStatus.self, forKey: .timeStatus)
        let legacyAllDay = (try? container.decode(Bool.self, forKey: .isAllDay)) ?? true
        self.timeStatus = explicitStatus ?? (legacyAllDay ? .allDay : .unspecified)

        self.place = (try? container.decode(String.self, forKey: .place)) ?? ""
        self.shouldNotify = (try? container.decode(Bool.self, forKey: .shouldNotify)) ?? false
        self.notificationLeadTime = try? container.decode(NotificationLeadTime.self, forKey: .notificationLeadTime)

        let rawMembers = (try? container.decode([String].self, forKey: .members)) ?? []
        self.members = QWERMember.fixedSorted(rawMembers.compactMap { QWERMember(rawValue: $0) })
        self.category = ScheduleCategory(rawValue: (try? container.decode(String.self, forKey: .category)) ?? "") ?? .other

        resolveTime(explicitStatus: explicitStatus, legacyAllDay: legacyAllDay)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encodeIfPresent(remoteDocumentID, forKey: .remoteDocumentID)
        try container.encode(title, forKey: .title)
        try container.encode(date, forKey: .date)
        try container.encode(legacyTime, forKey: .time)
        try container.encode(isAllDay, forKey: .isAllDay)
        try container.encodeIfPresent(startTime, forKey: .startTime)
        try container.encodeIfPresent(endTime, forKey: .endTime)
        try container.encode(timeStatus, forKey: .timeStatus)
        try container.encode(place, forKey: .place)
        try container.encode(shouldNotify, forKey: .shouldNotify)
        try container.encodeIfPresent(notificationLeadTime, forKey: .notificationLeadTime)
        try container.encode(members.map { $0.rawValue }, forKey: .members)
        try container.encode(category.rawValue, forKey: .category)
    }
}

public enum ScheduleCategory: String, Codable, Equatable, CaseIterable {
    case fanSign = "팬사인회"
    case concert = "공연"
    case award = "시상식"
    case birthday = "생일"
    case other = "기타"

    public var displayName: String {
        AppLocalization.string(rawValue, value: rawValue)
    }
}

extension QWERScheduleItem {
    public var displayTime: String {
        if timeStatus == .allDay { return AppLocalization.string("하루종일", value: "하루종일") }
        if timeStatus == .unspecified { return AppLocalization.string("시간 미정", value: "시간 미정") }
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        f.locale = AppLocalization.locale
        f.timeZone = QWERScheduleClock.timeZone(for: place)
        if let s = startTime, let e = endTime {
            return withTimeZoneSuffix("\(f.string(from: s)) ~ \(f.string(from: e))")
        } else if let s = startTime {
            return withTimeZoneSuffix(f.string(from: s))
        }
        return legacyTime.isEmpty ? AppLocalization.string("시간 미정", value: "시간 미정") : withTimeZoneSuffix(legacyTime)
    }
    public var displayPlace: String {
        place.isEmpty ? AppLocalization.string("장소 미정", value: "장소 미정") : place
    }

    private func withTimeZoneSuffix(_ value: String) -> String {
        guard startTime != nil else { return value }
        let zone = QWERScheduleClock.timeZone(for: place)
        return "\(value) \(QWERScheduleClock.label(for: zone, at: startTime ?? date))"
    }
}

private extension QWERScheduleItem {
    mutating func resolveTime(explicitStatus: TimeStatus?, legacyAllDay: Bool) {
        if let explicitStatus, explicitStatus != .timed {
            timeStatus = explicitStatus
            legacyTime = ""
            startTime = nil
            endTime = nil
            return
        }
        if startTime == nil {
            let parts = legacyTime.split(separator: ":", omittingEmptySubsequences: false)
            if parts.count == 2, parts.allSatisfy({ $0.utf8.count == 2 && $0.utf8.allSatisfy { (48...57).contains($0) } }),
               let hour = Int(parts[0]), let minute = Int(parts[1]),
               (0...23).contains(hour), (0...59).contains(minute),
               let korea = TimeZone(identifier: "Asia/Seoul") {
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = korea
                startTime = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: date)
            }
        }
        if startTime != nil {
            timeStatus = .timed
        } else {
            timeStatus = explicitStatus == nil && legacyAllDay && legacyTime.isEmpty && endTime == nil
                ? .allDay : .unspecified
            endTime = nil
            legacyTime = ""
        }
    }
}

// MARK: - QWER 스케줄 모음
extension QWERScheduleItem {
    public static var simpleDateFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.isLenient = false
        formatter.timeZone = TimeZone(identifier: "Asia/Seoul")
        return formatter
    }

    public static var simpleTimeFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        formatter.locale = .autoupdatingCurrent
        formatter.timeZone = TimeZone(identifier: "Asia/Seoul")
        return formatter
    }
    
    public static let schedules: [QWERScheduleItem] = BundledQWERSchedules.load()
}
