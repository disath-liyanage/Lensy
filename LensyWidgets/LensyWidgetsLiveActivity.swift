import ActivityKit
import WidgetKit
import SwiftUI

struct LensyLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LensyActivityAttributes.self) { context in
            LensyLockScreenView(state: context.state, isStale: context.isStale)
                .activityBackgroundTint(.clear)
                .activitySystemActionForegroundColor(.primary)
        } dynamicIsland: { context in
            let s = context.state
            let tint = statusColor(for: s, isStale: context.isStale)
            let over = context.isStale || Date.now >= s.removeAt

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 8) {
                        Image("LensyLogoTemplate")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 30, height: 30)
                            .foregroundStyle(tint)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(over ? "Over limit" : "Worn")
                                .font(.caption2)
                                .foregroundStyle(over ? Color.red : Color.secondary)
                                .lineLimit(1)
                            Text(s.startedAt, style: .timer)
                                .font(.system(.title3, design: .rounded).weight(.bold))
                                .monospacedDigit()
                                .foregroundStyle(over ? Color.red : Color.primary)
                                .lineLimit(1)
                        }
                    }
                    .padding(.leading, 8)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("Remove at")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                        Text(s.removeAt, style: .time)
                            .font(.callout.weight(.semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .padding(.trailing, 8)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    ThickTimerBar(
                        startedAt: s.startedAt,
                        removeAt: s.removeAt,
                        tint: tint,
                        height: 10
                    )
                    .padding(.horizontal, 12)
                    .padding(.top, 4)
                    .padding(.bottom, 4)
                }
            } compactLeading: {
                Image("LensyLogoTemplate")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 24, height: 24)
                    .foregroundStyle(tint)
            } compactTrailing: {
                CompactTrailingTimerView(startedAt: s.startedAt, over: over)
            } minimal: {
                Image("LensyLogoTemplate")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 22, height: 22)
                    .foregroundStyle(tint)
            }
            .keylineTint(tint)
        }
    }
}

private struct CompactTrailingTimerView: View {
    let startedAt: Date
    let over: Bool

    var body: some View {
        if #available(iOS 27.0, *) {
            AdaptiveCompactTrailingTimer(startedAt: startedAt, over: over)
        } else {
            CompactTimerLabel(startedAt: startedAt, over: over)
        }
    }
}

@available(iOS 27.0, *)
private struct AdaptiveCompactTrailingTimer: View {
    @Environment(\.isDynamicIslandLimitedInWidth) private var isLimitedInWidth
    let startedAt: Date
    let over: Bool

    var body: some View {
        if !isLimitedInWidth {
            CompactTimerLabel(startedAt: startedAt, over: over)
        }
    }
}

private struct CompactTimerLabel: View {
    let startedAt: Date
    let over: Bool

    var body: some View {
        Text(startedAt, style: .timer)
            .font(.caption.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(over ? Color.red : Color.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .multilineTextAlignment(.trailing)
            .frame(maxWidth: 56, alignment: .trailing)
    }
}

private func statusColor(
    for state: LensyActivityAttributes.ContentState,
    isStale: Bool,
    now: Date = .now
) -> Color {
    if isStale || now >= state.removeAt {
        return .red
    }
    let cap = max(state.removeAt.timeIntervalSince(state.startedAt), 1)
    let remaining = state.removeAt.timeIntervalSince(now)
    return remaining < cap * 0.15 ? .orange : .green
}

private struct ThickTimerBar: View {
    let startedAt: Date
    let removeAt: Date
    let tint: Color
    var height: CGFloat = 12

    var body: some View {
        let end = max(removeAt, startedAt.addingTimeInterval(1))
        let scale = height / 4.0

        GeometryReader { geo in
            let w = max(geo.size.width, 1)
            ProgressView(
                timerInterval: startedAt...end,
                countsDown: false,
                label: { EmptyView() },
                currentValueLabel: { EmptyView() }
            )
            .progressViewStyle(.linear)
            .tint(tint)
            .frame(width: w / scale)
            .scaleEffect(scale, anchor: .center)
            .frame(width: w, height: height)
        }
        .frame(height: height)
        .clipShape(Capsule())
    }
}

private struct LensyLockScreenView: View {
    let state: LensyActivityAttributes.ContentState
    let isStale: Bool

    var body: some View {
        let tint = statusColor(for: state, isStale: isStale)
        let isOver = isStale || Date.now >= state.removeAt

        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image("LensyLogo")
                    .resizable()
                    .scaledToFit()
                    .padding(3)
                    .frame(width: 24, height: 24)
                    .background(Color.white.opacity(0.92), in: RoundedRectangle(cornerRadius: 6, style: .continuous))

                Text("Lensy")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Spacer()

                if isOver {
                    Text("Take them out")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.red)
                }
            }

            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(isOver ? "Over limit" : "Worn")
                        .font(.caption2)
                        .foregroundStyle(isOver ? Color.red : Color.secondary)
                    Text(state.startedAt, style: .timer)
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(isOver ? Color.red : Color.primary)
                        .multilineTextAlignment(.leading)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text("Remove at")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(state.removeAt, style: .time)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.primary)
                }
            }

            ThickTimerBar(
                startedAt: state.startedAt,
                removeAt: state.removeAt,
                tint: tint,
                height: 12
            )
        }
        .padding(16)
    }
}
