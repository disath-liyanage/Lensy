import SwiftUI
import Charts
import UIKit

struct IOSMetricCard: View {
    let title: String
    let value: String
    let icon: String
    var tint: Color = .primary

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.caption2.weight(.medium))
                Text(title)
                    .font(.caption)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .foregroundStyle(.secondary)

            Text(value)
                .font(.title3.weight(.semibold).monospacedDigit())
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            Color(uiColor: .secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
    }
}

struct IOSReportsTab: View {
    @Environment(SyncService.self) private var sync
    @AppStorage("maxDaysPerWeek") private var maxDays = 6

    let sessions: [WearSession]
    let limit: Int
    let onRequestSignOut: () -> Void

    @State private var period: Period = .week
    @State private var anchor = Date.now
    @State private var selectedDay: Date?

    private var oldestDate: Date? {
        sessions.map(\.startedAt).min()
    }

    private func handlePeriodSwipe(_ value: DragGesture.Value, currentInterval: DateInterval) {
        let dx = value.translation.width
        let dy = value.translation.height
        guard abs(dx) > 45, abs(dx) > abs(dy) * 1.3 else { return }
        if dx > 0 {
            if let oldest = oldestDate, currentInterval.start > oldest {
                withAnimation(.snappy) {
                    anchor = shifted(period, anchor: anchor, by: -1)
                }
            }
        } else if !currentInterval.contains(.now) {
            withAnimation(.snappy) {
                anchor = shifted(period, anchor: anchor, by: 1)
            }
        }
    }

    var body: some View {
        let cal = mondayCalendar
        let iv = interval(period, anchor: anchor) ?? DateInterval(start: .now, duration: 86400)
        let days = dayTotals(sessions, in: iv)
        let total = days.reduce(0) { $0 + $1.hours }
        let worn = days.filter { $0.hours >= 1.0 / 60 }
        let inRange = sessions.filter { $0.endedAt != nil && iv.contains($0.startedAt) }
        let longest = inRange.map(\.duration).max() ?? 0
        let over = inRange.filter { $0.duration > Double(limit) * 3600 }.count
        let avg = worn.isEmpty ? 0 : total / Double(worn.count)
        let peak = (days.map(\.hours).max() ?? 0) + 1
        let tooManyDays = period == .week && worn.count >= maxDays
        let selected = selectedDay.flatMap { sel in
            days.first { cal.isDate($0.day, inSameDayAs: sel) }
        }

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    IOSPeriodControls(
                        period: $period,
                        anchor: $anchor,
                        options: [.week, .month],
                        oldestDate: oldestDate
                    )

                    VStack(spacing: 12) {
                        HStack(alignment: .center, spacing: 16) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 5) {
                                    Image(systemName: "clock")
                                        .font(.caption.weight(.medium))
                                    Text("Total worn")
                                        .font(.caption.weight(.medium))
                                }
                                .foregroundStyle(.secondary)

                                Text(hm(total))
                                    .font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Divider()
                                .frame(height: 44)

                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 5) {
                                    Image(systemName: "calendar")
                                        .font(.caption.weight(.medium))
                                    Text("Days worn")
                                        .font(.caption.weight(.medium))
                                }
                                .foregroundStyle(.secondary)

                                Text("\(worn.count) of \(days.count)")
                                    .font(.title2.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(tooManyDays ? Color.orange : Color.primary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(16)
                        .background(
                            Color(uiColor: .secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
                        )

                        LazyVGrid(
                            columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 2),
                            spacing: 12
                        ) {
                            IOSMetricCard(title: "Avg per day", value: hm(avg), icon: "chart.bar")
                            IOSMetricCard(title: "Longest", value: hm(longest / 3600), icon: "hourglass")
                            IOSMetricCard(title: "Sessions", value: "\(inRange.count)", icon: "number")
                            IOSMetricCard(
                                title: "Over \(limit)h",
                                value: "\(over)",
                                icon: "exclamationmark.triangle",
                                tint: over > 0 ? .orange : .primary
                            )
                        }
                    }
                    .contentShape(Rectangle())
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 30)
                            .onEnded { handlePeriodSwipe($0, currentInterval: iv) }
                    )

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Hours worn per day")
                            .font(.headline)

                        Chart {
                            ForEach(days) { t in
                                BarMark(
                                    x: .value("Day", t.day, unit: .day),
                                    y: .value("Hours", t.hours)
                                )
                                .cornerRadius(4)
                                .foregroundStyle(t.hours > Double(limit) ? Color.red : Color.accentColor)
                                .opacity(selected == nil || selected?.day == t.day ? 1 : 0.45)
                            }
                            RuleMark(y: .value("Limit", limit))
                                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4]))
                                .foregroundStyle(.secondary)
                                .annotation(position: .top, alignment: .trailing) {
                                    Text("limit \(limit)h")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            if let s = selected {
                                RuleMark(x: .value("Selected", s.day, unit: .day))
                                    .foregroundStyle(.secondary.opacity(0.35))
                                    .annotation(
                                        position: .top,
                                        spacing: 4,
                                        overflowResolution: .init(x: .fit(to: .chart), y: .disabled)
                                    ) {
                                        VStack(spacing: 2) {
                                            Text(s.day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                            Text(hm(s.hours))
                                                .font(.caption.weight(.semibold))
                                        }
                                        .padding(6)
                                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                                    }
                            }
                        }
                        .chartXSelection(value: $selectedDay)
                        .sensoryFeedback(.selection, trigger: selected?.day)
                        .chartXScale(domain: iv.start...iv.end)
                        .chartYScale(domain: 0...max(Double(limit) + 2, peak))
                        .chartXAxis {
                            AxisMarks(values: .stride(by: .day, count: period == .week ? 1 : 5)) { _ in
                                AxisGridLine()
                                AxisValueLabel(
                                    format: period == .week
                                        ? .dateTime.weekday(.abbreviated)
                                        : .dateTime.day()
                                )
                            }
                        }
                        .frame(height: 240)
                        .overlay {
                            if total == 0 {
                                Text("No wear recorded in this period")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(16)
                    .background(
                        Color(uiColor: .secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 20, style: .continuous)
                    )
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .refreshable {
                await sync.sync(force: true)
            }
            .navigationTitle("Reports")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    IOSAccountMenu(onRequestSignOut: onRequestSignOut)
                }
            }
        }
    }
}
