//
//  HomeCalendarOptionView.swift
//  RockCrabCalendar
//
//  Created by YuSeongChoi on 2025/01/14.
//

import SwiftUI

struct HomeCalendarOptionView: View {
    let viewType: HomeMainView.ViewType
    let onShowFilter: () -> Void
    let onToday: () -> Void
    let onSearch: () -> Void
    let onToggleView: () -> Void
    let isRefreshing: Bool
    let onRefresh: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            HStack {
                Button(action: onShowFilter) {
                    Label("필터", systemImage: "line.3.horizontal.decrease.circle")
                        .labelStyle(.titleAndIcon)
                        .pretendSemiBold(size: 14)
                        .padding(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
                        .background(Capsule().fill(Color.pillBackground))
                        .foregroundColor(.primary)
                }
                Spacer()
            }
            .frame(maxWidth: .infinity)

            Button(action: onToday) {
                Text("오늘")
                    .pretendSemiBold(size: 14)
                    .padding(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
                    .background(Capsule().fill(Color.pillBackground))
                    .foregroundColor(.primary)
            }

            HStack {
                Spacer()
                Button(action: onRefresh) {
                    Group {
                        if isRefreshing {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .frame(width: 18, height: 18)
                }
                .pretendSemiBold(size: 14)
                .padding(6)
                .background(Capsule().fill(Color.pillBackground))
                .foregroundColor(.primary)
                .disabled(isRefreshing)
                .accessibilityLabel(Text("서버 일정 동기화"))

                Button(action: onSearch) {
                    Image(systemName: "magnifyingglass")
                }
                .pretendSemiBold(size: 14)
                .padding(6)
                .background(Capsule().fill(Color.pillBackground))
                .foregroundColor(.primary)

                Button(action: onToggleView) {
                    Image(systemName: viewType == .calendar ? "list.bullet" : "calendar")
                }
                .pretendSemiBold(size: 14)
                .padding(6)
                .animation(.easeInOut(duration: 0.25), value: viewType)
                .background(Capsule().fill(Color.pillBackground))
                .foregroundColor(.primary)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 12)
    }
}
