import SwiftUI

extension View {
    func card(padding: CGFloat = 12) -> some View {
        self
            .padding(padding)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
    }

    func hoverLift(_ scale: CGFloat = 1.04) -> some View {
        #if os(macOS)
        modifier(HoverLift(scale: scale))
        #else
        self
        #endif
    }
}

#if os(macOS)
struct HoverLift: ViewModifier {
    var scale: CGFloat = 1.04
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(hovering ? scale : 1)
            .animation(.snappy(duration: 0.18), value: hovering)
            .onHover { hovering = $0 }
    }
}
#endif

struct CountingText: View, Animatable {
    var value: Double
    let format: (Double) -> String

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(format(value))
    }
}

struct StatTile: View {
    let title: String
    let target: Double
    var icon: String? = nil
    var tint: Color = .primary
    let format: (Double) -> String

    @State private var shown: Double
    @State private var hovering = false

    init(
        title: String,
        target: Double,
        icon: String? = nil,
        tint: Color = .primary,
        format: @escaping (Double) -> String
    ) {
        self.title = title
        self.target = target
        self.icon = icon
        self.tint = tint
        self.format = format
        _shown = State(initialValue: target)
    }

    private func replay() {
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) { shown = 0 }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(30))
            withAnimation(.easeOut(duration: 0.9)) { shown = target }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                if let icon {
                    Image(systemName: icon)
                        .font(.caption2)
                }
                Text(title)
                    .font(.caption)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .foregroundStyle(.secondary)

            CountingText(value: shown, format: format)
                .font(.title3.weight(.semibold).monospacedDigit())
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        #if os(macOS)
        .scaleEffect(hovering ? 1.03 : 1)
        .shadow(color: .black.opacity(hovering ? 0.12 : 0), radius: 8, y: 4)
        .animation(.snappy(duration: 0.2), value: hovering)
        .onHover { inside in
            hovering = inside
            if inside { replay() }
        }
        #endif
        .onChange(of: target) { _, new in
            withAnimation(.easeOut(duration: 0.5)) { shown = new }
        }
    }
}

struct PreviewStat: View {
    let title: String
    let main: String
    let sub: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(main).font(.callout.weight(.medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
            Text(sub).font(.caption2).foregroundStyle(sub == "Over limit" ? .red : .secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PreviewStatCard<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        HStack(spacing: 0) {
            content
        }
        .padding(18)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 12))
    }
}

struct DayDot: View {
    let worn: Bool
    let today: Bool
    let future: Bool
    let label: String

    @Environment(\.colorScheme) private var colorScheme
    @State private var hovering = false

    var body: some View {
        let isDark = colorScheme == .dark
        ZStack {
            if today {
                Circle()
                    .fill(Color.accentColor.opacity(isDark ? 0.32 : 0.18))
                Circle()
                    .strokeBorder(
                        isDark ? Color.white.opacity(0.9) : Color.accentColor,
                        lineWidth: isDark ? 2.5 : 2
                    )
                    .shadow(color: Color.accentColor.opacity(isDark ? 0.6 : 0.2), radius: isDark ? 4 : 1)
            }
            Circle()
                .fill(worn ? Color.green : (today ? (isDark ? Color.white : Color.accentColor) : Color.clear))
                .overlay(
                    Circle().strokeBorder(
                        Color.primary.opacity(future ? 0.16 : 0.34),
                        lineWidth: (worn || today) ? 0 : 1
                    )
                )
                .frame(width: 14, height: 14)
        }
        .frame(width: 28, height: 28)
        #if os(macOS)
        .scaleEffect(hovering ? 1.25 : 1)
        .animation(.snappy(duration: 0.18), value: hovering)
        .onHover { hovering = $0 }
        .help(label)
        #endif
        .accessibilityLabel(label)
    }
}

struct WeekLine: View {
    let sessions: [WearSession]
    let maxDays: Int
    var stacked = false

    var body: some View {
        let cal = mondayCalendar
        let week = cal.dateInterval(of: .weekOfYear, for: .now)
            ?? DateInterval(start: .now, duration: 7 * 86400)
        let worn = wornDays(sessions, in: week)
        let days = (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: week.start) }
        let todayStart = cal.startOfDay(for: .now)

        let dots = HStack(spacing: 6) {
            ForEach(days, id: \.self) { day in
                let isWorn = worn.contains(day)
                DayDot(
                    worn: isWorn,
                    today: cal.isDateInToday(day),
                    future: day > todayStart,
                    label: day.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
                        + (isWorn ? " - worn" : "")
                )
            }
        }

        let summary = Text("\(worn.count) of \(maxDays) days this week")
            .font(.callout)
            .foregroundStyle(worn.count >= maxDays ? Color.orange : Color.secondary)

        if stacked {
            VStack(spacing: 8) {
                dots
                summary
            }
        } else {
            HStack(spacing: 16) {
                dots
                summary
            }
        }
    }
}

struct LiveRing: View {
    let start: Date
    let limit: Int
    var size: CGFloat = 260
    var showRemoveAt = true

    private func subtitle(elapsed: TimeInterval, cap: Double) -> String {
        let remaining = cap - elapsed
        let removeAt = start.addingTimeInterval(cap)
        if remaining <= 0 {
            let over = "Over by " + hm(-remaining / 3600)
            return showRemoveAt ? "Remove lenses now\n" + over : over
        }
        let left = hm(remaining / 3600) + " left"
        return showRemoveAt ? "Remove at " + whenText(removeAt) + "\n" + left : left
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let elapsed = ctx.date.timeIntervalSince(start)
            let cap = Double(limit) * 3600
            let remaining = cap - elapsed
            RingView(
                progress: elapsed / cap,
                color: remaining <= 0 ? .red : (remaining < cap * 0.15 ? .orange : .green),
                title: clock(elapsed),
                subtitle: subtitle(elapsed: elapsed, cap: cap),
                size: size
            )
        }
    }
}

struct RingView: View {
    let progress: Double
    let color: Color
    let title: String
    var subtitle: String = ""
    var size: CGFloat = 260

    var body: some View {
        let s = max(size.isFinite ? size : 0, 1)
        ZStack {
            Circle().stroke(.quaternary, lineWidth: s * 0.06)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(color, style: StrokeStyle(lineWidth: s * 0.06, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.snappy, value: progress)
            VStack(spacing: 4) {
                Text(title)
                    .font(.system(size: s * 0.146, weight: .semibold, design: .rounded).monospacedDigit())
                    .contentTransition(.numericText())
                    .animation(.snappy, value: title)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(s < 200 ? .caption2 : .caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                }
            }
            .padding(.horizontal, s * 0.14)
        }
        .frame(width: s, height: s)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            subtitle.isEmpty
                ? title
                : title + ", " + subtitle.replacingOccurrences(of: "\n", with: ", ")
        )
    }
}

struct DurationBar: View {
    let fraction: Double

    var body: some View {
        let f = min(max(fraction, 0), 1)
        Capsule()
            .fill(.quaternary)
            .frame(width: 56, height: 5)
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(fraction > 1 ? Color.red : (fraction > 0.85 ? Color.orange : Color.green))
                    .frame(width: 56 * f)
            }
    }
}

struct SyncStatusView: View {
    @Environment(SyncService.self) private var sync

    var body: some View {
        HStack(spacing: 6) {
            switch sync.state {
            case .idle:
                Image(systemName: "icloud")
                Text("Not synced yet")
            case .syncing:
                ProgressView().controlSize(.mini)
                Text("Syncing...")
            case .synced(let date):
                Image(systemName: "checkmark.icloud").foregroundStyle(.green)
                Text("Synced " + date.formatted(date: .omitted, time: .shortened))
            case .failed(let message):
                Image(systemName: "exclamationmark.icloud").foregroundStyle(.orange)
                Text(message)
                Button("Retry") { Task { await sync.sync(force: true) } }
                    .buttonStyle(.borderless)
                    .foregroundStyle(Color.accentColor)
            }
            if sync.pending > 0 {
                Text("- \(sync.pending) waiting")
            }
            Spacer()
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}
