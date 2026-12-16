import SwiftUI

struct IOSPeriodControls: View {
    @Binding var period: Period
    @Binding var anchor: Date
    let options: [Period]

    var body: some View {
        let iv = interval(period, anchor: anchor)
        VStack(spacing: 10) {
            Picker("Period", selection: $period) {
                ForEach(options, id: \.self) { p in
                    Text(p.rawValue).tag(p)
                }
            }
            .pickerStyle(.segmented)

            if period != .all {
                HStack {
                    Button {
                        anchor = shifted(period, anchor: anchor, by: -1)
                    } label: {
                        Image(systemName: "chevron.left")
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)

                    Spacer()

                    Text(periodTitle(period, iv))
                        .font(.callout.weight(.medium))

                    Spacer()

                    Button {
                        anchor = shifted(period, anchor: anchor, by: 1)
                    } label: {
                        Image(systemName: "chevron.right")
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .disabled(iv?.contains(.now) ?? true)
                }
            }
        }
        .onChange(of: period) { anchor = .now }
        .sensoryFeedback(.selection, trigger: anchor)
    }
}

struct IOSHistoryTab: View {
    @Environment(SyncService.self) private var sync
    let sessions: [WearSession]
    let limit: Int
    let onRequestSignOut: () -> Void

    @State private var period: Period = .week
    @State private var anchor = Date.now
    @State private var editing: WearSession?
    @State private var adding = false

    private func dayTitle(_ d: Date) -> String {
        let cal = mondayCalendar
        if cal.isDateInToday(d) { return "Today" }
        if cal.isDateInYesterday(d) { return "Yesterday" }
        return d.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
    }

    var body: some View {
        let iv = interval(period, anchor: anchor)
        let visible = sessions.filter { iv?.contains($0.startedAt) ?? true }
        let cal = mondayCalendar
        let groups = Dictionary(grouping: visible) { cal.startOfDay(for: $0.startedAt) }
            .map { DayGroup(day: $0.key, items: $0.value.sorted { $0.startedAt > $1.startedAt }) }
            .sorted { $0.day > $1.day }
        let total = visible.reduce(0) { $0 + $1.duration } / 3600
        let avg = groups.isEmpty ? 0 : total / Double(groups.count)

        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 18) {
                        IOSPeriodControls(period: $period, anchor: $anchor, options: Period.allCases)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(hm(total))
                                .font(.system(size: 44, weight: .bold, design: .rounded).monospacedDigit())
                            Text("\(visible.count) \(visible.count == 1 ? "session" : "sessions") · \(hm(avg)) avg per day worn")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 20, bottom: 12, trailing: 20))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)

                if visible.isEmpty {
                    ContentUnavailableView {
                        Label("No sessions", systemImage: "eye")
                    } description: {
                        Text("Nothing recorded in this period.")
                    } actions: {
                        Button("Add a session") { adding = true }
                            .buttonStyle(.borderedProminent)
                    }
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                } else {
                    ForEach(groups) { g in
                        Section {
                            ForEach(g.items) { s in
                                Button { editing = s } label: {
                                    IOSHistoryRow(session: s, limit: limit)
                                }
                                .buttonStyle(.plain)
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) {
                                        sync.delete(s)
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                    Button { editing = s } label: {
                                        Label("Edit", systemImage: "pencil")
                                    }
                                    .tint(.blue)
                                }
                            }
                        } header: {
                            HStack {
                                Text(dayTitle(g.day))
                                Spacer()
                                Text(hm(g.total)).monospacedDigit()
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .textCase(nil)
                        }
                    }
                }
            }
            .listStyle(.plain)
            .refreshable { await sync.sync(force: true) }
            .navigationTitle("History")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { adding = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Add session")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    IOSAccountMenu(onRequestSignOut: onRequestSignOut)
                }
            }
            .sheet(item: $editing) { IOSSessionEditor(session: $0) }
            .sheet(isPresented: $adding) { IOSSessionEditor(session: nil) }
        }
    }
}

struct IOSHistoryRow: View {
    let session: WearSession
    let limit: Int

    var body: some View {
        let s = session
        let cap = Double(limit) * 3600
        let over = s.duration > cap
        let running = s.endedAt == nil

        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(hm(s.duration / 3600))
                    .font(.title3.weight(.semibold).monospacedDigit())

                if running {
                    Text("Running")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.green)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Color.green.opacity(0.18), in: Capsule())
                } else if over {
                    Text("+\(hm((s.duration - cap) / 3600))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                }

                Spacer(minLength: 8)

                Text(timeRange(s))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            ProgressView(value: min(s.duration / cap, 1))
                .tint(over ? Color.orange : (running ? Color.green : Color.accentColor))

            if !s.note.isEmpty {
                Text(s.note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 4)
    }
}
