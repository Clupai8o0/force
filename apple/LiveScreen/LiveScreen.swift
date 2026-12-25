import ActivityKit
import SwiftUI
import WidgetKit

@main
struct LiveScreen: WidgetBundle
{
    var body: some Widget {
        TodayActivity()
    }
}

struct TodayActivity: Widget
{
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ListActivity.self) { context in
            LockScreen(state: context.state, isOld: context.isStale)
                .activityBackgroundTint(Ash.bg)
                .activitySystemActionForegroundColor(Ash.ink)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    if context.isStale {
                        OldList()
                    } else {
                        Rows(state: context.state, most: 2)
                    }
                }
            } compactLeading: {
                Image(systemName: "circle").foregroundStyle(Ash.ink2)
            } compactTrailing: {
                Count(open: context.state.open, isOld: context.isStale)
            } minimal: {
                Count(open: context.state.open, isOld: context.isStale)
            }
        }
    }
}

/// iOS allows this 160 points of height, so the text stops growing before the rows are cut off.
private struct LockScreen: View
{
    let state: ListActivity.ContentState
    /// A new day has started and Force has not been opened yet, so these are yesterday's.
    let isOld: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if isOld {
                OldList()
            } else {
                Text("\(state.open) left today")
                    .font(Face.small)
                    .foregroundStyle(Ash.ink2)
                Rows(state: state, most: 3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

private struct OldList: View
{
    var body: some View {
        Text("Open Force for today's list")
            .font(Face.body)
            .foregroundStyle(Ash.ink)
    }
}

private struct Count: View
{
    let open: Int
    let isOld: Bool

    var body: some View {
        if isOld {
            Image(systemName: "circle").foregroundStyle(Ash.ink2)
        } else {
            Text("\(open)").monospacedDigit().foregroundStyle(Ash.ink)
        }
    }
}

private struct Rows: View
{
    let state: ListActivity.ContentState
    let most: Int

    var body: some View {
        VStack(spacing: 0) {
            ForEach(state.rows.prefix(most)) { row in
                Button(intent: TickIntent(habit: row.id, day: state.day)) {
                    HStack(spacing: 12) {
                        Circle()
                            .strokeBorder(Ash.ink3, lineWidth: 1.5)
                            .frame(width: 20, height: 20)
                        Text(row.name)
                            .font(Face.body)
                            .foregroundStyle(Ash.ink)
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        if let time = row.time {
                            Text(time)
                                .font(Face.small.monospacedDigit())
                                .foregroundStyle(Ash.ink2)
                        }
                    }
                    .frame(height: 36)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Tick \(row.name)")
            }
        }
    }
}
