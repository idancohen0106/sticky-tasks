import SwiftUI

struct RoutinesView: View {
    @EnvironmentObject var routines: RoutinesStore
    @EnvironmentObject var tasks: TaskStore
    @Environment(\.palette) private var p
    @State private var showPaused = false
    @State private var showHandled = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                if !routines.flaggedRuns.isEmpty {
                    attentionSection
                }

                if routines.routines.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("No routines found").font(.system(size: 13, weight: .medium))
                        Text("Routines you create in Claude show up here.")
                            .font(.system(size: 12))
                            .foregroundStyle(p.secondary)
                    }
                    .foregroundStyle(p.secondary)
                    .padding(.vertical, 12)
                }

                if !routines.flaggedRuns.isEmpty && !routines.routines.isEmpty {
                    SectionLabel(text: "Routines").padding(.top, 6)
                }

                ForEach(routines.active) { r in
                    RoutineRow(routine: r)
                }

                if !routines.paused.isEmpty {
                    Button {
                        withAnimation { showPaused.toggle() }
                    } label: {
                        Label("Paused (\(routines.paused.count))", systemImage: showPaused ? "chevron.down" : "chevron.right")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(p.tertiary)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 6)

                    if showPaused {
                        ForEach(routines.paused) { r in
                            RoutineRow(routine: r)
                        }
                    }
                }
            }
            .padding(10)
        }
    }
}

extension RoutinesView {
    @ViewBuilder var attentionSection: some View {
        let open = routines.attention
        let done = routines.handledRuns
        SectionLabel(text: open.isEmpty ? "Runs that need you" : "\(open.count) run\(open.count == 1 ? "" : "s") need\(open.count == 1 ? "s" : "") you")

        if open.isEmpty {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color(nsColor: .systemGreen))
                Text("All caught up").font(.system(size: 12, weight: .medium)).foregroundStyle(p.secondary)
            }
            .padding(.vertical, 4)
        }

        ForEach(open) { run in
            RunCard(run: run)
        }

        if !done.isEmpty {
            Button {
                withAnimation { showHandled.toggle() }
            } label: {
                Label("Handled (\(done.count))", systemImage: showHandled ? "chevron.down" : "chevron.right")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(p.tertiary)
            }
            .buttonStyle(.plain)

            if showHandled {
                ForEach(done) { run in
                    RunCard(run: run, isHandled: true)
                }
            }
        }
    }
}

/// Colors for flagged runs: red when a run needs you, orange when it is only worth a look.
enum RunStyle {
    static let needs = Color(nsColor: .systemRed)
    static let look = Color(nsColor: .systemOrange)
}

struct SectionLabel: View {
    let text: String
    @Environment(\.palette) private var p

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(p.secondary)
    }
}

/// One flagged run: what Claude asks of you, its links, and buttons to open it or mark it handled.
struct RunCard: View {
    @EnvironmentObject var routines: RoutinesStore
    @EnvironmentObject var undo: UndoCenter
    let run: RoutineRun
    var isHandled = false
    @Environment(\.palette) private var p
    @State private var hovering = false

    var body: some View {
        let tone = run.needsYou ? RunStyle.needs : RunStyle.look
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Circle().fill(isHandled ? p.tertiary : tone).frame(width: 7, height: 7)
                Text(run.title)
                    .font(.system(size: 10, weight: .medium))
                    .lineLimit(1)
                Text(run.needsYou ? "needs you" : "worth a look")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(isHandled ? p.tertiary : tone)
                Spacer(minLength: 0)
                TimelineView(.periodic(from: .now, by: 30)) { ctx in
                    Text(timeAgo(run.started, now: ctx.date))
                        .font(.system(size: 10))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(p.tertiary)

            Text(run.headline)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(isHandled ? p.secondary : p.text)
                .lineLimit(5)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)

            if !run.detail.isEmpty && !isHandled {
                Text(run.detail)
                    .font(.system(size: 11.5))
                    .foregroundStyle(p.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !run.links.isEmpty {
                FlowLayout(spacing: 4, lineSpacing: 3) {
                    ForEach(run.links, id: \.self) { LinkChip(url: $0, dimmed: isHandled) }
                }
            }

            HStack(spacing: 8) {
                if isHandled {
                    Button("Not handled") { routines.markNotHandled(run) }
                        .buttonStyle(.plain)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(p.accent)
                } else {
                    Button {
                        withAnimation { routines.markHandled(run) }
                        undo.push("Handled: \(run.headline)") { [routines, run] in routines.markNotHandled(run) }
                    } label: {
                        Text("Got it")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(p.onAccent)
                            .padding(.horizontal, 10).padding(.vertical, 3)
                            .background(Capsule().fill(p.accent))
                    }
                    .buttonStyle(.plain)
                    .help("Mark as handled: hides it from this list")
                }
                if run.openURL != nil {
                    Button {
                        routines.open(run)
                    } label: {
                        Label("Open in Claude", systemImage: "arrow.up.right")
                            .labelStyle(TrailingIconLabel())
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(p.accent)
                    }
                    .buttonStyle(.plain)
                    .help("Open this run's chat in Claude")
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 1)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(hovering ? p.cardHover : p.card))
        .overlay(alignment: .leading) {
            if !isHandled {
                UnevenRoundedRectangle(topLeadingRadius: 8, bottomLeadingRadius: 8)
                    .fill(tone)
                    .frame(width: 3)
            }
        }
        .onHover { hovering = $0 }
    }
}

/// "Open in Claude ↗": text first, small icon after it.
struct TrailingIconLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.title
            configuration.icon.font(.system(size: 9, weight: .bold))
        }
    }
}

struct RoutineRow: View {
    @EnvironmentObject var routines: RoutinesStore
    let routine: Routine
    @Environment(\.palette) private var p
    @State private var hovering = false

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Image(systemName: routine.enabled ? "clock" : "pause.circle")
                        .font(.system(size: 9, weight: .semibold))
                    Text(routine.schedule)
                        .font(.system(size: 10, weight: .medium))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if let last = routine.lastRunAt {
                        TimelineView(.periodic(from: .now, by: 30)) { ctx in
                            Text("ran \(timeAgo(last, now: ctx.date))")
                                .font(.system(size: 10))
                                .foregroundStyle(p.tertiary)
                                .lineLimit(1)
                        }
                    }
                }
                .foregroundStyle(p.tertiary)

                Text(routine.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(routine.enabled ? p.text : p.secondary)
                    .lineLimit(1)
                if !routine.description.isEmpty {
                    Text(routine.description)
                        .font(.system(size: 12))
                        .foregroundStyle(p.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Button {
                routines.run(routine)
            } label: {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(p.accent)
            }
            .buttonStyle(.plain)
            .help("Run: opens this routine in Claude, then press Run now")
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(hovering ? p.cardHover : p.card))
        .onHover { hovering = $0 }
    }
}
