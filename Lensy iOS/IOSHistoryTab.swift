import SwiftUI

struct IOSPeriodControls: View {
    @Binding var period: Period
    @Binding var anchor: Date
    let options: [Period]
    var oldestDate: Date? = nil
    @Namespace private var pillNS

    private func canGoBack(_ iv: DateInterval?) -> Bool {
        guard let iv, let oldest = oldestDate else { return false }
        return iv.start > oldest
    }

    var body: some View {
        let iv = interval(period, anchor: anchor)
        VStack(spacing: 10) {
            HStack(spacing: 2) {
                ForEach(options, id: \.self) { p in
                    let selected = p == period
                    Button {
                        withAnimation(.snappy(duration: 0.25)) { period = p }
                    } label: {
                        Text(p.rawValue)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(selected ? Color.primary : Color.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background {
                                if selected {
                                    Capsule()
                                        .fill(Color.primary.opacity(0.14))
                                        .matchedGeometryEffect(id: "periodPill", in: pillNS)
                                }
                            }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .glassEffect(.regular, in: .capsule)

            if period != .all {
                HStack {
                    Button {
                        withAnimation(.snappy) {
                            anchor = shifted(period, anchor: anchor, by: -1)
                        }
                    } label: {
                        Image(systemName: "chevron.left")
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .disabled(!canGoBack(iv))

                    Spacer()

                    Text(periodTitle(period, iv))
                        .font(.callout.weight(.medium))

                    Spacer()

                    Button {
                        withAnimation(.snappy) {
                            anchor = shifted(period, anchor: anchor, by: 1)
                        }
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
    @State private var deleting: WearSession?
    @State private var adding = false
    @State private var lastSwipeAt = Date.distantPast

    private var oldestDate: Date? {
        sessions.map(\.startedAt).min()
    }

    private enum SwipeDirection {
        case backward
        case forward
    }

    private func handlePeriodSwipe(_ value: DragGesture.Value, direction: SwipeDirection) {
        guard period != .all, let iv = interval(period, anchor: anchor) else { return }
        let dx = value.translation.width
        let dy = value.translation.height
        guard abs(dx) > 45, abs(dx) > abs(dy) * 1.3 else { return }
        guard Date.now.timeIntervalSince(lastSwipeAt) > 0.25 else { return }

        switch direction {
        case .backward:
            guard dx > 0, let oldest = oldestDate, iv.start > oldest else { return }
            lastSwipeAt = .now
            withAnimation(.snappy) {
                anchor = shifted(period, anchor: anchor, by: -1)
            }
        case .forward:
            guard dx < 0, !iv.contains(.now) else { return }
            lastSwipeAt = .now
            withAnimation(.snappy) {
                anchor = shifted(period, anchor: anchor, by: 1)
            }
        }
    }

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
                    VStack(spacing: 18) {
                        IOSPeriodControls(
                            period: $period,
                            anchor: $anchor,
                            options: Period.allCases,
                            oldestDate: oldestDate
                        )

                        VStack(spacing: 4) {
                            Text(hm(total))
                                .font(.system(size: 44, weight: .bold, design: .rounded).monospacedDigit())
                            Text("\(Text("\(visible.count)").fontWeight(.bold).foregroundStyle(.primary)) \(visible.count == 1 ? "Session" : "Sessions") · \(Text(hm(avg)).fontWeight(.bold).foregroundStyle(.primary)) Avg per Day worn")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .contentShape(Rectangle())
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 25)
                            .onEnded { handlePeriodSwipe($0, direction: .forward) }
                    )
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 20, bottom: 12, trailing: 20))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)

                if visible.isEmpty {
                    VStack(spacing: 10) {
                        HStack(spacing: 6) {
                            Image(systemName: "eye.slash")
                            Text("No sessions")
                        }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)

                        Button {
                            adding = true
                        } label: {
                            Label("Add session", systemImage: "plus")
                                .font(.footnote.weight(.medium))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .clipShape(Capsule())
                    }
                    .frame(maxWidth: .infinity, minHeight: 360)
                    .contentShape(Rectangle())
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 25)
                            .onEnded { handlePeriodSwipe($0, direction: .forward) }
                    )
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
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) {
                                        deleting = s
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
                            .contentShape(Rectangle())
                            .simultaneousGesture(
                                DragGesture(minimumDistance: 25)
                                    .onEnded { handlePeriodSwipe($0, direction: .forward) }
                            )
                        }
                    }

                    if period != .all {
                        Color.clear
                            .frame(maxWidth: .infinity, minHeight: 360)
                            .contentShape(Rectangle())
                            .simultaneousGesture(
                                DragGesture(minimumDistance: 25)
                                    .onEnded { handlePeriodSwipe($0, direction: .forward) }
                            )
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                    }
                }
            }
            .listStyle(.plain)
            .simultaneousGesture(
                DragGesture(minimumDistance: 35)
                    .onEnded { handlePeriodSwipe($0, direction: .backward) }
            )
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
            .alert(
                "Delete session?",
                isPresented: Binding(
                    get: { deleting != nil },
                    set: { if !$0 { deleting = nil } }
                ),
                presenting: deleting
            ) { session in
                Button("Delete", role: .destructive) {
                    sync.delete(session)
                    deleting = nil
                }
                Button("Cancel", role: .cancel) {
                    deleting = nil
                }
            } message: { session in
                Text("Remove the \(hm(session.duration / 3600)) session from \(timeRange(session))?")
            }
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
