//
//  QWERScheduleCard.swift
//  RockCrabCalendar
//
//  Created by YuSeongChoi on 2025/01/14.
//

import SwiftUI
import RockCrabDomain
import RockCrabShared

struct QWERScheduleCard: View {
    let item: QWERScheduleItem
    let memberColor: (QWERMember) -> Color
    let onTap: () -> Void
    let onRecord: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: onTap) {
                tappableContent
            }
            .buttonStyle(.plain)
            recordButton
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.cardBackground)
        )
        .padding(.horizontal, 10)
    }

    private var tappableContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(item.title)
                .pretendSemiBold(size: 16)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    datedTime
                    Label(item.displayPlace, systemImage: "mappin")
                }
                .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 4) {
                    datedTime
                    Label(item.displayPlace, systemImage: "mappin")
                }
            }
            .pretendReg(size: 13)
            .foregroundColor(.gray)

            if !item.members.isEmpty {
                HStack(spacing: 4) {
                    Image(systemName: item.members.count == 1 ? "person.fill" : "person.3.fill")
                        .foregroundColor(.gray)
                    HStack(spacing: 8) {
                        ForEach(item.members, id: \.self) { member in
                            Text(member.name)
                                .pretendReg(size: 13)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule().fill(memberColor(member))
                                )
                                .foregroundColor(.black)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var datedTime: some View {
        let calendar = Calendar.current
        let day = QWERScheduleClock.calendarDay(for: item, in: calendar)
        let formatter = AppDateFormatterFactory.dayLabelFormatter()
        formatter.timeZone = calendar.timeZone
        return Label("\(formatter.string(from: day)) · \(item.displayTime)", systemImage: "clock")
    }

    private var recordButton: some View {
        Button(action: onRecord) {
            Label("기록", systemImage: "square.and.pencil")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
    }
}
