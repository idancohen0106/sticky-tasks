import SwiftUI

struct RoutinesView: View {
    @EnvironmentObject var routines: RoutinesStore
    @EnvironmentObject var tasks: TaskStore
    @Environment(\.palette) private var p
    @State private var showPaused = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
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
