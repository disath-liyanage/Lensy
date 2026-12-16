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
                            .frame(width: 32, height: 32)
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
                            .frame(width: 32, height: 32)
                    }
                    .buttonStyle(.borderless)
                    .disabled(iv?.contains(.now) ?? true)
                }
            }
        }
        .onChange(of: period) { anchor = .now }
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
            VStack(spacing: 12) {
                VStack(spacing: 12) {
                    IOSPeriodControls(period: $period, anchor: $anchor, options: Period.allCases)

                    HStack(spacing: 10) {
                        StatTile(title: "Total worn", target: total, icon: "clock") { hm($0) }
                        StatTile(title: "Sessions", target: Double(visible.count), icon: "number") {
                            "\(Int($0.rounded()))"
                        }
                        StatTile(title: "Avg/day", target: avg, icon: "chart.bar") { hm($0) }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)

                if visible.isEmpty {
                    ContentUnavailableView {
                        Label("No sessions", systemImage: "eye")
                    } description: {
                        Text("Nothing recorded in this period.")
                    } actions: {
                        Button("Add a session") { adding = true }
                            .buttonStyle(.borderedProminent)
                    }
                    .frame(maxHeight: .infinity)
                } else {
                    List {
                        ForEach(groups) { g in
                            Section {
                                ForEach(g.items) { s in
                                    IOSHistoryRow(session: s, limit: limit)
                                        .contentShape(Rectangle())
                                        .onTapGesture { editing = s }
                                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                            Button(role: .destructive) {
                                                sync.delete(s)
                                            } label: {
                                                Label("Delete", systemImage: "trash")
                                            }
                                            Button {
                                                editing = s
                                            } label: {
                                                Label("Edit", systemImage: "pencil")
                                            }
                                            .tint(.blue)
                                        }
                                }
                            } header: {
                                HStack {
                                    Text(g.day.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)))
                                    Spacer()
                                    Text(hm(g.total)).monospacedDigit()
                                }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .refreshable {
                        await sync.sync(force: true)
                    }
                }
            }
            .navigationTitle("History")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        adding = true
                    } label: {
                        Image(systemName: "plus")
                    }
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
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(timeRange(s))
                    .font(.body.monospacedDigit())
                if !s.note.isEmpty {
                    Text(s.note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 8)

            if s.endedAt == nil {
                Text("Running")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.green)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.green.opacity(0.18), in: Capsule())
            } else {
                if s.duration > Double(limit) * 3600 {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                DurationBar(fraction: s.duration / (Double(limit) * 3600))
            }

            Text(hm(s.duration / 3600))
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(minWidth: 56, alignment: .trailing)
        }
        .padding(.vertical, 2)
    }
}
