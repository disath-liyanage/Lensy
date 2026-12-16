import Foundation

func clock(_ t: TimeInterval) -> String {
    let s = Int(max(t, 0))
    return String(format: "%02d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
}

func hm(_ hours: Double) -> String {
    let m = Int((hours * 60).rounded())
    return m >= 60 ? "\(m / 60)h \(m % 60)m" : "\(m)m"
}

func whenText(_ d: Date) -> String {
    let cal = Calendar.current
    let t = d.formatted(date: .omitted, time: .shortened)
    if cal.isDateInToday(d) { return t }
    if cal.isDateInYesterday(d) { return "Yesterday " + t }
    if cal.isDateInTomorrow(d) { return "Tomorrow " + t }
    return d.formatted(.dateTime.weekday(.abbreviated)) + " " + t
}

enum Period: String, CaseIterable, Hashable {
    case week = "Week"
    case month = "Month"
    case year = "Year"
    case all = "All"
}

func interval(_ p: Period, anchor: Date) -> DateInterval? {
    let cal = mondayCalendar
    switch p {
    case .week: return cal.dateInterval(of: .weekOfYear, for: anchor)
    case .month: return cal.dateInterval(of: .month, for: anchor)
    case .year: return cal.dateInterval(of: .year, for: anchor)
    case .all: return nil
    }
}

func shifted(_ p: Period, anchor: Date, by n: Int) -> Date {
    let cal = mondayCalendar
    switch p {
    case .week: return cal.date(byAdding: .weekOfYear, value: n, to: anchor) ?? anchor
    case .month: return cal.date(byAdding: .month, value: n, to: anchor) ?? anchor
    case .year: return cal.date(byAdding: .year, value: n, to: anchor) ?? anchor
    case .all: return anchor
    }
}

func periodTitle(_ p: Period, _ iv: DateInterval?) -> String {
    guard let iv else { return "All time" }
    switch p {
    case .week:
        let last = iv.end.addingTimeInterval(-1)
        return iv.start.formatted(.dateTime.day().month(.abbreviated))
            + " - "
            + last.formatted(.dateTime.day().month(.abbreviated).year())
    case .month: return iv.start.formatted(.dateTime.month(.wide).year())
    case .year: return iv.start.formatted(.dateTime.year())
    case .all: return "All time"
    }
}

struct DayTotal: Identifiable {
    let day: Date
    let hours: Double
    var id: Date { day }
}

func dayTotals(_ sessions: [WearSession], in iv: DateInterval) -> [DayTotal] {
    let cal = mondayCalendar
    var result: [DayTotal] = []
    var day = cal.startOfDay(for: iv.start)
    while day < iv.end {
        let next = cal.date(byAdding: .day, value: 1, to: day)!
        let secs = sessions.reduce(0.0) { acc, s in
            let a = max(s.startedAt, day)
            let b = min(s.endedAt ?? .now, next)
            return acc + max(0, b.timeIntervalSince(a))
        }
        result.append(DayTotal(day: day, hours: secs / 3600))
        day = next
    }
    return result
}

func timeRange(_ s: WearSession) -> String {
    let start = s.startedAt.formatted(date: .omitted, time: .shortened)
    guard let end = s.endedAt else { return start + " - now" }
    let cal = mondayCalendar
    let days = cal.dateComponents(
        [.day],
        from: cal.startOfDay(for: s.startedAt),
        to: cal.startOfDay(for: end)
    ).day ?? 0
    return start + " - " + end.formatted(date: .omitted, time: .shortened)
        + (days > 0 ? " (+\(days)d)" : "")
}

struct DayGroup: Identifiable {
    let day: Date
    let items: [WearSession]
    var id: Date { day }
    var total: Double { items.reduce(0) { $0 + $1.duration } / 3600 }
}

enum MainTab: String, CaseIterable, Hashable {
    case timer = "Timer"
    case history = "History"
    case reports = "Reports"

    var icon: String {
        switch self {
        case .timer: "timer"
        case .history: "clock.arrow.circlepath"
        case .reports: "chart.bar.xaxis"
        }
    }
}
