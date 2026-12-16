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

    private var statTiles: some View {
        let cal = mondayCalendar
        let weekIV = interval(.week, anchor: .now) ?? DateInterval(start: .now, duration: 86400)
        let days = dayTotals(sessions, in: weekIV)
        let week = days.reduce(0) { $0 + $1.hours }
        let worn = days.filter { $0.hours >= 1.0 / 60 }
        let avg = worn.isEmpty ? 0 : week / Double(worn.count)
        let today = days.first { cal.isDateInToday($0.day) }?.hours ?? 0

        return HStack(spacing: 10) {
            StatTile(title: "Today", target: today, icon: "sun.max") { hm($0) }
            StatTile(title: "Week", target: week, icon: "calendar") { hm($0) }
            StatTile(title: "Avg/day", target: avg, icon: "chart.bar") { hm($0) }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    if let start = sync.activeStartedAt {
                        LiveRing(start: start, limit: limit, size: 230, showRemoveAt: false)
                            .padding(.top, 8)

                        HStack(spacing: 0) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Put on")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Text(whenText(start))
                                    .font(.callout.weight(.medium))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Divider()
                                .frame(height: 28)
                                .padding(.horizontal, 14)

                            VStack(alignment: .leading, spacing: 2) {
                                Text("Remove at")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Text(whenText(start.addingTimeInterval(Double(limit) * 3600)))
                                    .font(.callout.weight(.medium))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Button {
                                adjusting = true
                            } label: {
                                Image(systemName: "pencil")
                                    .font(.callout)
                                    .foregroundStyle(.primary)
                                    .frame(width: 36, height: 36)
                                    .background(Color.primary.opacity(0.08), in: Circle())
                            }
                            .buttonStyle(.plain)
                            .padding(.leading, 8)
                            .accessibilityLabel("Adjust start time")
                        }
                        .padding(.leading, 20)
                        .padding(.trailing, 12)
                        .padding(.vertical, 12)
                        .background(.quaternary.opacity(0.5), in: Capsule())
                    } else {
                        RingView(
                            progress: 0,
                            color: .secondary,
                            title: "Lenses out",
                            subtitle: "Tap Start when you put them in",
                            size: 230
                        )
                        .padding(.top, 8)
                    }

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
                            .frame(height: 36)
                        }
                        .buttonStyle(.borderedProminent)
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

                    TimelineView(.periodic(from: .now, by: 30)) { _ in
                        VStack(spacing: 16) {
                            WeekLine(sessions: sessions, maxDays: maxDays, stacked: true)
                            statTiles
                        }
                    }

                    SyncStatusView()
                        .padding(.top, 4)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .refreshable {
                await sync.sync(force: true)
            }
            .animation(.snappy, value: running)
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
            .sensoryFeedback(.impact(weight: .medium), trigger: running)
            .confirmationDialog("Stop timer?", isPresented: $confirmStop, titleVisibility: .visible) {
                Button("Stop", role: .destructive) { sync.stop() }
                Button("Keep going", role: .cancel) {}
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
