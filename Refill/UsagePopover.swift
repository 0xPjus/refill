import SwiftUI

struct UsagePopover: View {
    @ObservedObject var store: UsageStore
    let onSignIn: () -> Void
    let onAbout: () -> Void
    let onQuit: () -> Void
    /// The time to show instead of now, for the README pictures.
    var fixedDate: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            content
            Divider()
            footer
        }
        .padding(16)
        .frame(width: 300)
    }

    private var header: some View {
        HStack {
            Text("Claude usage")
                .font(.headline)
            Spacer()
            if store.isLoading {
                ProgressView()
                    .controlSize(.small)
            } else {
                Button {
                    store.refresh()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .help("Refresh now")
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if store.needsLogin {
            VStack(alignment: .leading, spacing: 10) {
                Text("Sign in to Claude to see your 5-hour and weekly usage. You sign in on claude.ai itself, and the login stays on this Mac.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Sign in…", action: onSignIn)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
            }
        } else if let snapshot = store.snapshot {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                let now = fixedDate ?? context.date
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(snapshot.planLimits) { limit in
                        LimitRow(limit: limit, now: now)
                    }
                    if !snapshot.extras.isEmpty {
                        Text("EXTRAS")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.top, 2)
                        ForEach(snapshot.extras) { limit in
                            LimitRow(limit: limit, now: now)
                        }
                    }
                    Text("Updated \(UsageFormat.ago(snapshot.fetchedAt, now: now))")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        } else {
            Text("Loading…")
                .font(.callout)
                .foregroundStyle(.secondary)
        }

        if let message = store.errorMessage {
            Label(message, systemImage: "exclamationmark.triangle")
                .font(.caption)
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle("Open at login", isOn: Binding(
                get: { store.launchAtLogin },
                set: { store.setLaunchAtLogin($0) }
            ))
            .toggleStyle(.switch)
            .controlSize(.small)

            HStack(spacing: 14) {
                Button("Usage page") { store.openUsagePage() }
                if !store.needsLogin && store.snapshot != nil {
                    Button("Sign out") { store.signOut() }
                }
                Button("About", action: onAbout)
                Spacer()
                Button("Quit", action: onQuit)
            }
            .buttonStyle(.link)
            .font(.callout)
        }
    }
}

struct LimitRow: View {
    let limit: UsageLimit
    let now: Date
    var isChild = false

    var body: some View {
        let level = UsageLevel(percent: limit.percent)
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(limit.title)
                    .font((isChild ? Font.caption : Font.subheadline).weight(.medium))
                Spacer()
                Text(valueText)
                    .font((isChild ? Font.caption : Font.subheadline).monospacedDigit().weight(.semibold))
                    .foregroundStyle(level == .normal ? Color.primary : level.barColor)
            }
            UsageBar(fraction: limit.percent / 100, color: level.barColor)
            if let resets = limit.resetsAt {
                Text("Resets in \(UsageFormat.countdown(to: resets, now: now)) · \(UsageFormat.clock(resets, now: now))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ForEach(limit.children) { child in
                LimitRow(limit: child, now: now, isChild: true)
                    .padding(.leading, 12)
                    .padding(.top, 2)
            }
        }
    }

    /// Dollars when claude.ai reports them, otherwise the percent.
    private var valueText: String {
        if let used = limit.amountUsed, let cap = limit.amountLimit {
            return UsageFormat.dollars(used: used, limit: cap)
        }
        return UsageFormat.percent(limit.percent)
    }
}

struct UsageBar: View {
    let fraction: Double
    let color: Color

    var body: some View {
        GeometryReader { geometry in
            let clamped = min(max(fraction, 0), 1)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.secondary.opacity(0.2))
                Capsule()
                    .fill(color)
                    .frame(width: clamped > 0 ? max(geometry.size.width * clamped, 6) : 0)
            }
        }
        .frame(height: 6)
    }
}
