import SwiftUI

enum Tab: String { case lists, agents, routines }

struct ContentView: View {
    @EnvironmentObject var tasks: TaskStore
    @EnvironmentObject var agents: AgentsStore
    @EnvironmentObject var undo: UndoCenter
    @EnvironmentObject var routines: RoutinesStore
    @AppStorage("tab") private var tab: Tab = .lists

    var body: some View {
        let p = tasks.data.theme.palette
        VStack(spacing: 0) {
            header(p)
            Rectangle().fill(p.divider).frame(height: 1)
            Group {
                switch tab {
                case .lists: ListsView()
                case .agents: AgentsView()
                case .routines: RoutinesView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 280, minHeight: 240)
        .overlay(alignment: .bottom) {
            UndoBar().padding(.bottom, tab == .lists ? 44 : 10)
        }
        .onAppear {
            // Debug: STICKY_DEMO_UNDO shows the undo bar so snapshots can check it.
            if let text = ProcessInfo.processInfo.environment["STICKY_DEMO_UNDO"] { undo.push(text) {} }
        }
        .background(ThemeBackground(palette: p).ignoresSafeArea())
        .background(WindowConfigurator(pinned: tasks.data.pinned))
        .environment(\.palette, p)
        .preferredColorScheme(p.scheme)
        .tint(p.accent)
    }

    private func header(_ p: Palette) -> some View {
        HStack(spacing: 6) {
            tabButton(.lists, "Lists", badge: nil, key: "1", p)
            tabButton(.agents, "Agents", badge: agents.waitingCount, key: "2", p)
            tabButton(.routines, "Routines", badge: routines.attention.count, key: "3", p,
                      color: routines.attention.contains(where: \.needsYou) ? RunStyle.needs : RunStyle.look,
                      help: "routine run(s) that need you")
            Spacer(minLength: 4)

            Menu {
                Section("App style") {
                    ForEach(AppTheme.appStyles) { themeButton($0) }
                }
                Section("Sticky note") {
                    ForEach(AppTheme.notes) { themeButton($0) }
                }
            } label: {
                Image(systemName: "paintpalette")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(p.secondary)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Change the look")

            Button {
                tasks.data.pinned.toggle()
            } label: {
                Image(systemName: tasks.data.pinned ? "pin.fill" : "pin")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(tasks.data.pinned ? p.accent : p.tertiary)
            }
            .buttonStyle(.plain)
            .help(tasks.data.pinned ? "Always on top (click to unpin)" : "Keep on top of other windows")
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
    }

    private func themeButton(_ theme: AppTheme) -> some View {
        Button {
            tasks.data.theme = theme
        } label: {
            if tasks.data.theme == theme {
                Label(theme.label, systemImage: "checkmark")
            } else {
                Text(theme.label)
            }
        }
    }

    private func tabButton(_ value: Tab, _ title: String, badge: Int?, key: KeyEquivalent, _ p: Palette,
                           color: Color = AgentStatus.waiting.color, help: String = "chat(s) waiting for you") -> some View {
        let selected = tab == value
        return Button {
            tab = value
        } label: {
            HStack(spacing: 4) {
                Text(title).font(.system(size: 12, weight: selected ? .semibold : .regular))
                if let badge, badge > 0 {
                    Text("\(badge)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(Capsule().fill(color))
                        .help("\(badge) \(help)")
                }
            }
            .padding(.horizontal, 9).padding(.vertical, 3)
            .foregroundStyle(selected ? p.accent : p.secondary)
            .background(Capsule().fill(selected ? p.accent.opacity(0.15) : .clear))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(key, modifiers: .command)
        .help("\(title) (⌘\(String(key.character)))")
    }
}
