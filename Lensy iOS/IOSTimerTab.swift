import SwiftUI

struct IOSTimerTab: View {
    @Environment(SyncService.self) private var sync
    @Environment(NotificationService.self) private var notifier
    @AppStorage("maxDaysPerWeek") private var maxDays = 6

    let sessions: [WearSession]
    let limit: Int
    let onRequestSignOut: () -> Void

    @State private var restWarning: Int?
    @State private var adjusting = false
    @State private var confirmStop = false

    private var running: Bool { sync.activeStartedAt != nil }

    private func weeklyWarning() -> Int? {
        let cal = mondayCalendar
        guard let week = cal.dateInterval(of: .weekOfYear, for: .now) else { return nil }
        let days = wornDays(sessions, in: week)
        if days.contains(cal.startOfDay(for: .now)) { return nil }
        return days.count >= maxDays ? days.count : nil
    }

    private func ringSize(_ geo: GeometryProxy) -> CGFloat {
        max(min(geo.size.width - 40, geo.size.height * 0.46, 360), 120)
    }

    private func timesCapsule(_ start: Date) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Put on")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(whenText(start))
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }

            Spacer(minLength: 10)

            Divider()
                .frame(height: 28)

            Spacer(minLength: 10)

            VStack(alignment: .leading, spacing: 2) {
                Text("Remove at")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(whenText(start.addingTimeInterval(Double(limit) * 3600)))
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }

            Spacer(minLength: 10)

            Button {
                adjusting = true
            } label: {
                Image(systemName: "pencil")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .frame(width: 34, height: 34)
                    .background(Color.primary.opacity(0.08), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Adjust start time")
        }
        .padding(.leading, 22)
        .padding(.trailing, 10)
        .padding(.vertical, 10)
        .background(.quaternary.opacity(0.5), in: Capsule())
    }

    private var actionButtons: some View {
        VStack(spacing: 12) {
            Button {
                if running {
                    confirmStop = true
                } else if let worn = weeklyWarning() {
                    restWarning = worn
                } else {
                    sync.start()
                }
            } label: {
                Label(
                    running ? "Stop" : "Start",
                    systemImage: running ? "stop.fill" : "play.fill"
                )
                .font(.headline)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .tint(running ? Color.red : Color.accentColor)

            if !running {
                Button {
                    notifier.askWornTime = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "clock.arrow.circlepath")
                        Text("Already wearing them?")
                    }
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 10)
                    .padding(.horizontal, 18)
                    .background(.quaternary.opacity(0.5), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                ScrollView {
                    VStack(spacing: 0) {
                        TimelineView(.periodic(from: .now, by: 30)) { ctx in
                            IOSWeekStrip(sessions: sessions, maxDays: maxDays, now: ctx.date)
                        }

                        Spacer(minLength: 16)

                        if let start = sync.activeStartedAt {
                            LiveRing(start: start, limit: limit, size: ringSize(geo), showRemoveAt: false)
                            Spacer(minLength: 16)
                            timesCapsule(start)
                        } else {
                            RingView(
                                progress: 0,
                                color: .secondary,
                                title: "Lenses out",
                                subtitle: "Tap Start when you put them in",
                                size: ringSize(geo)
                            )
                        }

                        Spacer(minLength: 16)

                        actionButtons

                        if running {
                            Spacer(minLength: 16)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 16)
                    .padding(.bottom, running ? 0 : 16)
                    .frame(minHeight: geo.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
                .refreshable { await sync.sync(force: true) }
            }
            .animation(.snappy, value: running)
            .sensoryFeedback(.impact(weight: .medium), trigger: running)
            .navigationTitle("Lensy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    IOSAccountMenu(onRequestSignOut: onRequestSignOut)
                }
            }
            .sheet(isPresented: $adjusting) {
                IOSAdjustStartSheet(initial: sync.activeStartedAt ?? .now)
            }
            .alert("Stop timer?", isPresented: $confirmStop) {
                Button("Stop", role: .destructive) { sync.stop() }
                Button("Keep going", role: .cancel) {}
            } message: {
                Text("This will end your current wear session.")
            }
            .alert(
                "Take a rest day?",
                isPresented: Binding(
                    get: { restWarning != nil },
                    set: { if !$0 { restWarning = nil } }
                )
            ) {
                Button("Start anyway", role: .destructive) { sync.start() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("You've already worn your lenses on \(restWarning ?? maxDays) of 7 days this week, and your limit is \(maxDays). A rest day helps keep your eyes healthy.")
            }
        }
    }
}

struct IOSWeekStrip: View {
    @Environment(\.colorScheme) private var colorScheme
    let sessions: [WearSession]
    let maxDays: Int
    let now: Date

    var body: some View {
        let cal = mondayCalendar
        let week = interval(.week, anchor: now) ?? DateInterval(start: now, duration: 7 * 86400)
        let worn = wornDays(sessions, in: week)
        let today = cal.startOfDay(for: now)
        let first = cal.startOfDay(for: week.start)
        let days = (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: first) }
        let count = worn.count
        let atLimit = count >= maxDays

        VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(count) of \(maxDays) days")
                    .font(.headline)
                    .foregroundStyle(atLimit ? Color.orange : Color.primary)
                Text("This Week")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                if atLimit {
                    Label("Rest day due", systemImage: "moon.zzz.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                }
            }
            .padding(.horizontal, 4)

            HStack(spacing: 0) {
                ForEach(days, id: \.self) { d in
                    let isToday = d == today
                    let isFuture = d > today
                    let isWorn = worn.contains(d)

                    VStack(spacing: 8) {
                        Text(d.formatted(.dateTime.weekday(.abbreviated)))
                            .font(.caption2.weight(isToday ? .bold : .medium))
                            .foregroundStyle(isToday ? Color.primary : Color.secondary)

                        ZStack {
                            Circle()
                                .fill(isWorn ? Color.accentColor : Color.primary.opacity(isFuture ? (colorScheme == .dark ? 0.08 : 0.04) : (colorScheme == .dark ? 0.16 : 0.1)))
                            if isWorn {
                                Image(systemName: "checkmark")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                            }
                        }
                        .frame(width: 30, height: 30)
                    }
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background {
                        if isToday {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color.accentColor.opacity(colorScheme == .dark ? 0.24 : 0.12))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(
                                            Color.accentColor.opacity(colorScheme == .dark ? 0.7 : 0.35),
                                            lineWidth: colorScheme == .dark ? 1.5 : 1
                                        )
                                )
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
