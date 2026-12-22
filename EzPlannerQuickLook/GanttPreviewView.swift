//
//  GanttPreviewView.swift
//  EzPlannerQuickLook
//
//  Read-only rendering of a .ezgantt file: task names on the left, bars on a date axis.
//

import EzPlannerKit
import SwiftUI

struct GanttPreviewView: View {
    let data: GanttData

    private let labelWidth: CGFloat = 190
    private let rowHeight: CGFloat = 34
    private let headerHeight: CGFloat = 40
    private let margin: CGFloat = 20
    private var calendar: Calendar { .current }

    private var firstDay: Date {
        let earliest = data.tasks.map(\.start).min() ?? .now
        return calendar.startOfDay(for: earliest)
    }

    /// Whole days covered by the chart, including the last task's end day.
    private var dayCount: Int {
        let latest = data.tasks.map(\.end).max() ?? firstDay
        let span = calendar.dateComponents([.day], from: firstDay, to: calendar.startOfDay(for: latest)).day ?? 0
        return max(span + 1, 7)
    }

    private func dayIndex(_ date: Date) -> Int {
        calendar.dateComponents([.day], from: firstDay, to: calendar.startOfDay(for: date)).day ?? 0
    }

    var body: some View {
        if data.tasks.isEmpty {
            ContentUnavailableView("No Tasks", systemImage: "chart.bar.xaxis")
        } else {
            GeometryReader { proxy in
                let timelineWidth = max(proxy.size.width - labelWidth - margin * 2, 120)
                let dayWidth = timelineWidth / CGFloat(dayCount)
                // Label roughly every ~48 pt so the axis never gets crowded.
                let labelEvery = max(1, Int((48 / dayWidth).rounded(.up)))

                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 0) {
                        axis(dayWidth: dayWidth, labelEvery: labelEvery)
                        ForEach(data.tasks) { task in
                            row(task, dayWidth: dayWidth)
                        }
                    }
                    .padding(margin)
                    .overlay(alignment: .topLeading) { todayMarker(dayWidth: dayWidth) }
                }
            }
            .background(Color(nsColor: .textBackgroundColor))
        }
    }

    private func axis(dayWidth: CGFloat, labelEvery: Int) -> some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: labelWidth, height: headerHeight)
            ZStack(alignment: .topLeading) {
                ForEach(Array(stride(from: 0, to: dayCount, by: labelEvery)), id: \.self) { day in
                    let date = calendar.date(byAdding: .day, value: day, to: firstDay) ?? firstDay
                    VStack(alignment: .leading, spacing: 2) {
                        Text(date.formatted(.dateTime.month(.abbreviated).day()))
                            .font(.caption)
                        Rectangle().fill(Color.secondary.opacity(0.35)).frame(width: 0.5, height: 8)
                    }
                    .fixedSize()
                    .offset(x: CGFloat(day) * dayWidth)
                }
            }
            .frame(width: CGFloat(dayCount) * dayWidth, height: headerHeight, alignment: .topLeading)
        }
    }

    private func row(_ task: GanttTask, dayWidth: CGFloat) -> some View {
        let color = PlannerPalette.color(task.colorIndex)
        let span = max(1, dayIndex(task.end) - dayIndex(task.start) + 1)
        let fontName = task.fontName ?? data.style.fontName

        return HStack(spacing: 0) {
            Text(task.title)
                .font(plannerFont(fontName, size: 13))
                .lineLimit(1)
                .frame(width: labelWidth, alignment: .leading)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: PlannerMetrics.cornerRadius)
                    .fill(color.opacity(0.35))
                    .frame(width: CGFloat(span) * dayWidth, height: rowHeight - 12)
                    .overlay(alignment: .leading) {
                        RoundedRectangle(cornerRadius: PlannerMetrics.cornerRadius)
                            .fill(color)
                            .frame(width: CGFloat(span) * dayWidth * task.progress)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: PlannerMetrics.cornerRadius))
                    .offset(x: CGFloat(dayIndex(task.start)) * dayWidth, y: 6)
            }
            .frame(width: CGFloat(dayCount) * dayWidth, height: rowHeight, alignment: .topLeading)
        }
        .frame(height: rowHeight)
    }

    @ViewBuilder
    private func todayMarker(dayWidth: CGFloat) -> some View {
        let today = dayIndex(.now)
        if today >= 0 && today < dayCount {
            Rectangle()
                .fill(Color.red.opacity(0.7))
                .frame(width: 1.5, height: CGFloat(data.tasks.count) * rowHeight)
                .offset(x: margin + labelWidth + (CGFloat(today) + 0.5) * dayWidth, y: margin + headerHeight)
                .allowsHitTesting(false)
        }
    }
}
