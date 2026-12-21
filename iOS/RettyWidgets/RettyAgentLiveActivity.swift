import SwiftUI
import WidgetKit
#if canImport(ActivityKit)
import ActivityKit

@main
struct RettyWidgetsBundle: WidgetBundle {
    var body: some Widget {
        if #available(iOS 16.2, *) {
            RettyAgentLiveActivity()
        }
    }
}

@available(iOS 16.2, *)
struct RettyAgentLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RettyAgentActivityAttributes.self) { context in
            // Lock Screen / Notification Center Live Activity banner
            let st = context.state
            HStack(spacing: 12) {
                statusBadge(state: st.headlineState, size: 34)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(st.headlineAgent)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        Text(statusLabel(st.headlineState))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(statusColor(st.headlineState))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(
                                Capsule().fill(statusColor(st.headlineState).opacity(0.16))
                            )
                    }

                    Text(st.headlineTitle)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary.opacity(0.88))
                        .lineLimit(1)

                    if !st.headlineSubtitle.isEmpty {
                        Text(st.headlineSubtitle)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 4)

                VStack(alignment: .trailing, spacing: 4) {
                    if st.blockedCount > 0 {
                        countPill(
                            icon: "exclamationmark.triangle.fill",
                            count: st.blockedCount,
                            color: .orange
                        )
                    }
                    if st.workingCount > 0 {
                        countPill(
                            icon: "sparkles",
                            count: st.workingCount,
                            color: .blue
                        )
                    }
                    if st.blockedCount == 0 && st.workingCount == 0 && st.doneCount > 0 {
                        countPill(
                            icon: "checkmark.circle.fill",
                            count: st.doneCount,
                            color: .green
                        )
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .widgetURL(URL(string: st.deepLinkURL))
            .activityBackgroundTint(Color(.secondarySystemBackground).opacity(0.92))
            .activitySystemActionForegroundColor(.primary)
        } dynamicIsland: { context in
            let st = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        statusBadge(state: st.headlineState, size: 24)
                        Text(st.headlineAgent)
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    HStack(spacing: 5) {
                        if st.blockedCount > 0 {
                            countPill(icon: "exclamationmark.triangle.fill", count: st.blockedCount, color: .orange)
                        }
                        if st.workingCount > 0 {
                            countPill(icon: "sparkles", count: st.workingCount, color: .blue)
                        }
                        if st.blockedCount == 0 && st.workingCount == 0 && st.doneCount > 0 {
                            countPill(icon: "checkmark.circle.fill", count: st.doneCount, color: .green)
                        }
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(st.headlineTitle)
                            .font(.system(size: 13, weight: .medium))
                            .lineLimit(1)
                        if !st.headlineSubtitle.isEmpty {
                            Text(st.headlineSubtitle)
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 2)
                }
            } compactLeading: {
                Image(systemName: statusIcon(st.headlineState))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(statusColor(st.headlineState))
            } compactTrailing: {
                if st.blockedCount > 0 {
                    Text("!\(st.blockedCount)")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.orange)
                } else if st.workingCount > 0 {
                    Text("\(st.workingCount)")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.blue)
                } else {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.green)
                }
            } minimal: {
                Image(systemName: statusIcon(st.headlineState))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(statusColor(st.headlineState))
            }
            .widgetURL(URL(string: st.deepLinkURL))
        }
    }

    private func statusColor(_ state: String) -> Color {
        switch state {
        case "blocked": return .orange
        case "error": return .red
        case "done": return .green
        default: return .blue
        }
    }

    private func statusIcon(_ state: String) -> String {
        switch state {
        case "blocked": return "exclamationmark.triangle.fill"
        case "error": return "xmark.octagon.fill"
        case "done": return "checkmark.circle.fill"
        default: return "sparkles"
        }
    }

    private func statusLabel(_ state: String) -> String {
        switch state {
        case "blocked": return "Approval"
        case "error": return "Error"
        case "done": return "Done"
        default: return "Running"
        }
    }

    private func statusBadge(state: String, size: CGFloat) -> some View {
        ZStack {
            Circle()
                .fill(statusColor(state).opacity(0.18))
                .frame(width: size, height: size)
            Image(systemName: statusIcon(state))
                .font(.system(size: size * 0.48, weight: .semibold))
                .foregroundStyle(statusColor(state))
        }
    }

    private func countPill(icon: String, count: Int, color: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
            Text("\(count)")
                .font(.system(size: 11.5, weight: .bold, design: .rounded))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(color.opacity(0.16)))
    }
}
#endif
