import SwiftUI
import AppKit

let groupSymbols = ["person.2.fill", "ticket.fill", "gearshape.2.fill", "wrench.and.screwdriver.fill",
                    "bubble.left.and.bubble.right.fill", "chart.bar.fill", "bolt.fill", "star.fill", "flag.fill", "folder.fill"]

struct AgentsView: View {
    @EnvironmentObject var agents: AgentsStore
    @EnvironmentObject var tasks: TaskStore
    @Environment(\.palette) private var p
    @AppStorage("agentGroup") private var filter = ""   // "" = all chats
    @State private var showDone = false
    @State private var showAddGroup = false
    @State private var editing: AgentGroup?
    @AppStorage("collapsedGroups") private var collapsedRaw = ""   // comma-separated section ids

    private var collapsed: Set<String> { Set(collapsedRaw.split(separator: ",").map(String.init)) }

    private func toggleCollapsed(_ id: String) {
        var c = collapsed
        if c.contains(id) { c.remove(id) } else { c.insert(id) }
        withAnimation(.easeOut(duration: 0.18)) { collapsedRaw = c.sorted().joined(separator: ",") }
    }

    /// The selected group, or nil for "All" (also when the saved group was deleted).
    private var selected: AgentGroup? { agents.groups.first { $0.id == filter } }

    private func inSelected(_ a: AgentRecord) -> Bool {
        guard let g = selected else { return true }
        return a.groupID == g.id
    }

    var body: some View {
        VStack(spacing: 0) {
            groupChips
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    let active = agents.active.filter(inSelected)
                    let finished = agents.finished.filter(inSelected)

                    if active.isEmpty { emptyState }

                    if selected == nil {
                        ForEach(sections(active), id: \.id) { section in
                            if section.title == nil {
                                ForEach(section.items) { AgentCard(agent: $0) }
                            } else {
                                sectionHeader(section)
                                if !collapsed.contains(section.id) {
                                    groupedCards(section)
                                }
                            }
                        }
                    } else {
                        ForEach(active) { AgentCard(agent: $0) }
                    }

                    if !finished.isEmpty {
                        HStack {
                            Button {
                                withAnimation { showDone.toggle() }
                            } label: {
                                Label("Done (\(finished.count))", systemImage: showDone ? "chevron.down" : "chevron.right")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(p.tertiary)
                            }
                            .buttonStyle(.plain)
                            Spacer()
                            if showDone && selected == nil {
                                Button("Clear") { agents.clearFinished() }
                                    .buttonStyle(.plain)
                                    .font(.system(size: 11))
                                    .foregroundStyle(p.accent)
                            }
                        }
                        .padding(.top, 6)

                        if showDone {
                            ForEach(finished) { AgentCard(agent: $0) }
                        }
                    }
                }
                .padding(.horizontal, 10).padding(.bottom, 10)
            }
        }
        .sheet(item: $editing) { g in
            GroupEditor(title: "Edit group", name: g.name, symbol: g.symbol,
                        keywords: g.autoKeywords.joined(separator: ", ")) { name, symbol, keywords in
                agents.updateGroup(g.id, name: name, symbol: symbol, keywords: keywords)
            }
        }
    }

    // MARK: Sections (All view)

    private struct Section {
        let id: String
        let title: String?
        let symbol: String
        let groupID: String?
        let items: [AgentRecord]
    }

    /// Chats split by group, in group order, then the ones with no group.
    /// Headers only appear once at least one chat has a group.
    private func sections(_ active: [AgentRecord]) -> [Section] {
        let known = Set(agents.groups.map(\.id))
        var result: [Section] = agents.groups.compactMap { g in
            let items = active.filter { $0.groupID == g.id }
            return items.isEmpty ? nil : Section(id: g.id, title: g.name, symbol: g.symbol, groupID: g.id, items: items)
        }
        let loose = active.filter { $0.groupID.map { !known.contains($0) } ?? true }
        if !loose.isEmpty {
            result.append(Section(id: "_none", title: result.isEmpty ? nil : "No group", symbol: "tray",
                                  groupID: nil, items: loose))
        }
        return result
    }

    private func sectionHeader(_ section: Section) -> some View {
        let isCollapsed = collapsed.contains(section.id)
        return Button {
            toggleCollapsed(section.id)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 8, weight: .bold))
                    .rotationEffect(.degrees(isCollapsed ? 0 : 90))
                    .frame(width: 9)
                Image(systemName: section.symbol).font(.system(size: 9, weight: .semibold))
                Text((section.title ?? "").uppercased()).font(.system(size: 10, weight: .semibold)).kerning(0.4)
                Text("\(section.items.count)").font(.system(size: 10)).opacity(0.7)
                Spacer()
            }
            .foregroundStyle(p.tertiary)
            .padding(.top, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(isCollapsed ? "Show \(section.title ?? "")" : "Hide \(section.title ?? "")")
    }

    /// A group's cards with a line down the left side tying them together.
    private func groupedCards(_ section: Section) -> some View {
        VStack(spacing: 8) {
            ForEach(section.items) { AgentCard(agent: $0) }
        }
        .padding(.leading, 11)
        .overlay(alignment: .leading) {
            Capsule()
                .fill(section.groupID == nil ? p.divider : p.accent.opacity(0.55))
                .frame(width: 3)
                .padding(.leading, 3)
        }
    }

    // MARK: Group chips

    private var groupChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                GroupChip(title: "All", symbol: "square.stack", count: agents.active.count,
                          selected: selected == nil) { filter = "" } onDrop: { _ in }
                ForEach(agents.groups) { g in
                    GroupChip(title: g.name, symbol: g.symbol,
                              count: agents.active.filter { $0.groupID == g.id }.count,
                              selected: selected?.id == g.id) {
                        filter = g.id
                    } onDrop: { ids in
                        ids.forEach { agents.setGroup($0, g.id) }
                    }
                    .contextMenu {
                        Button("Edit group…") { editing = g }
                        Button("Delete group", role: .destructive) {
                            if filter == g.id { filter = "" }
                            agents.deleteGroup(g.id)
                        }
                    }
                }
                Button { showAddGroup = true } label: {
                    if agents.groups.isEmpty {
                        Label("New group", systemImage: "plus")
                            .font(.system(size: 12))
                            .padding(.horizontal, 9).padding(.vertical, 4)
                            .background(Capsule().fill(p.faint))
                            .foregroundStyle(p.secondary)
                    } else {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .semibold))
                            .padding(6)
                            .background(Circle().fill(p.faint))
                            .foregroundStyle(p.secondary)
                    }
                }
                .buttonStyle(.plain)
                .help("New group")
                .popover(isPresented: $showAddGroup, arrowEdge: .bottom) {
                    GroupEditor(title: "New group", name: "", symbol: "folder.fill", keywords: "") { name, symbol, keywords in
                        filter = agents.addGroup(name: name, symbol: symbol, keywords: keywords).id
                    }
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 8)
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let g = selected {
                Text("No open chats in \(g.name)")
                    .font(.system(size: 13, weight: .medium))
                Text("Drag a chat onto this group, or use the group menu on its card.")
                    .font(.system(size: 12))
                    .foregroundStyle(p.secondary)
            } else {
                Text("No open Claude chats")
                    .font(.system(size: 13, weight: .medium))
                Text("Start a new chat in Claude and it shows up here with a one-line summary.")
                    .font(.system(size: 12))
                    .foregroundStyle(p.secondary)
            }
        }
        .foregroundStyle(p.secondary)
        .padding(.vertical, 12)
    }
}

/// Name, icon and auto-file keywords for a chat group.
struct GroupEditor: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    @State var name: String
    @State var symbol: String
    @State var keywords: String
    let onSave: (String, String, [String]) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            TextField("Name, e.g. Customers", text: $name)
                .textFieldStyle(.roundedBorder)
                .onSubmit(save)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(26)), count: 5), spacing: 6) {
                ForEach(groupSymbols, id: \.self) { s in
                    Button { symbol = s } label: {
                        Image(systemName: s)
                            .frame(width: 24, height: 24)
                            .background(RoundedRectangle(cornerRadius: 5)
                                .fill(symbol == s ? Color.accentColor.opacity(0.2) : .clear))
                    }
                    .buttonStyle(.plain)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Auto-file keywords").font(.system(size: 11, weight: .semibold))
                TextField("e.g. OS-, SA ticket", text: $keywords, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(1...3)
                Text("Comma separated. A new chat is filed here when its title or first message contains one of these, and no other group matches.")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save", action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(14)
        .frame(width: 250)
    }

    private func save() {
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        let list = keywords.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        onSave(name, symbol, list)
        dismiss()
    }
}

/// A filter chip that is also a drop target: drag a chat card onto it to file the chat there.
struct GroupChip: View {
    let title: String
    let symbol: String
    let count: Int
    let selected: Bool
    let onTap: () -> Void
    let onDrop: ([String]) -> Void
    @Environment(\.palette) private var p
    @State private var targeted = false

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 10))
                Text(title).font(.system(size: 12, weight: selected ? .semibold : .regular))
                if count > 0 {
                    Text("\(count)").font(.system(size: 10)).opacity(0.6)
                }
            }
            .padding(.horizontal, 9).padding(.vertical, 4)
            .foregroundStyle(selected ? p.onAccent : p.secondary)
            .background(Capsule().fill(selected ? p.accent : p.faint))
            .overlay(Capsule().strokeBorder(p.accent, lineWidth: targeted ? 2 : 0))
            .scaleEffect(targeted ? 1.08 : 1)
            .animation(.easeOut(duration: 0.12), value: targeted)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .lineLimit(1)
        .fixedSize()
        .dropDestination(for: String.self) { ids, _ in
            onDrop(ids)
            return true
        } isTargeted: { targeted = $0 }
    }
}

struct AgentCard: View {
    @EnvironmentObject var agents: AgentsStore
    @EnvironmentObject var undo: UndoCenter
    let agent: AgentRecord
    @Environment(\.palette) private var p
    @State private var hovering = false

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    statusControl
                    Text("· \(agent.projectName)")
                        .font(.system(size: 10))
                        .foregroundStyle(p.tertiary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    groupMenu
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        Text(timeAgo(agent.lastActive, now: context.date))
                            .font(.system(size: 10))
                            .foregroundStyle(p.tertiary)
                            .lineLimit(1)
                    }
                }
                Text(agent.name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(agent.done ? p.tertiary : p.text)
                    .strikethrough(agent.done, color: p.tertiary)
                    .lineLimit(1)
                Text(agent.summary)
                    .font(.system(size: 12))
                    .foregroundStyle(agent.done ? p.tertiary : p.secondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let url = agent.openURL {
                Button {
                    NSWorkspace.shared.open(url)
                } label: {
                    Image(systemName: "arrow.up.forward.app")
                        .font(.system(size: 17))
                        .foregroundStyle(p.accent)
                }
                .buttonStyle(.plain)
                .help("Open this chat in Claude")
            }

            Button {
                toggleDone()
            } label: {
                Image(systemName: agent.done ? "arrow.uturn.backward.circle" : "checkmark.circle")
                    .font(.system(size: 18))
                    .foregroundStyle(agent.done ? p.tertiary : p.accent)
            }
            .buttonStyle(.plain)
            .help(agent.done ? "Move back to open" : "Mark as done")
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(hovering ? p.cardHover : p.card)
        )
        .onHover { hovering = $0 }
        .draggable(agent.id) {
            Label(agent.name, systemImage: "bubble.left.fill")
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Capsule().fill(p.card))
        }
        .contextMenu {
            if let url = agent.openURL {
                Button("Open in Claude") { NSWorkspace.shared.open(url) }
            }
            Button(agent.done ? "Move back to open" : "Mark as done") { toggleDone() }
            if canChangeStatus {
                Menu("Status") { statusItems }
            }
            Menu("Move to group") { groupItems }
            Button("Copy session ID") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(agent.id, forType: .string)
            }
            if let path = agent.transcriptPath {
                Button("Show transcript in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                }
            }
            Divider()
            Button("Remove from list", role: .destructive) { agents.remove(agent.id) }
        }
    }
}

extension AgentCard {
    /// Marks the chat done (with an undo bar) or moves it back to open.
    func toggleDone() {
        let id = agent.id
        let marking = !agent.done
        withAnimation(.easeOut(duration: 0.2)) { agents.setDone(id, marking) }
        if marking {
            undo.push("Done: \(agent.name)") { [agents] in agents.setDone(id, false) }
        }
    }

    /// Only idle chats (waiting, parked, or waiting on someone else) can change status by hand.
    var canChangeStatus: Bool {
        !agent.done && [.waiting, .parked, .others].contains(agent.shownStatus)
    }

    /// The status label; on idle chats it is a menu to park the chat or mark it as waiting on someone else.
    @ViewBuilder var statusControl: some View {
        let st = agent.shownStatus
        if canChangeStatus {
            Button {
                showStatusMenu()
            } label: {
                HStack(spacing: 4) {
                    StatusDot(status: st)
                    Text(st.label).font(.system(size: 10, weight: .semibold))
                    Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold)).opacity(0.7)
                }
                .foregroundStyle(st.color)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Change status")
        } else {
            HStack(spacing: 5) {
                StatusDot(status: st)
                Text(st.label)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(st.color)
            }
        }
    }

    /// Native pop-up menu at the mouse (SwiftUI's Menu would repaint the label in the accent color).
    func showStatusMenu() {
        let current = agent.currentHold
        let id = agent.id
        let store = agents
        let options: [(String, AgentHold?)] = [("Waiting for you", nil), ("Waiting for someone else", .others), ("Parked", .parked)]
        let menu = NSMenu()
        for (title, hold) in options {
            let target = MenuAction { withAnimation(.easeOut(duration: 0.2)) { store.setHold(id, hold) } }
            let item = NSMenuItem(title: title, action: #selector(MenuAction.run), keyEquivalent: "")
            item.target = target
            item.representedObject = target   // keeps the target alive while the menu is open
            item.state = current == hold ? .on : .off
            item.image = NSImage(systemSymbolName: "circle.fill", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 8, weight: .regular)
                    .applying(.init(paletteColors: [NSColor(hold?.status.color ?? AgentStatus.waiting.color)])))
            menu.addItem(item)
        }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    @ViewBuilder var statusItems: some View {
        let current = agent.currentHold
        statusItem("Waiting for you", selected: current == nil) { agents.setHold(agent.id, nil) }
        statusItem("Waiting for someone else", selected: current == .others) { agents.setHold(agent.id, .others) }
        statusItem("Parked", selected: current == .parked) { agents.setHold(agent.id, .parked) }
    }

    private func statusItem(_ title: String, selected: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: { withAnimation(.easeOut(duration: 0.2)) { action() } }) {
            if selected { Label(title, systemImage: "checkmark") } else { Text(title) }
        }
    }

    /// Small menu showing the chat's group; pick another to move it.
    var groupMenu: some View {
        let g = agents.group(of: agent)
        return Menu {
            groupItems
        } label: {
            Image(systemName: g?.symbol ?? "tray")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(g == nil ? p.tertiary : p.accent)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(g.map { g in
            agent.autoMatch.map { "Group: \(g.name) (auto-filed: matched “\($0)”)" } ?? "Group: \(g.name)"
        } ?? "Add to a group")
    }

    @ViewBuilder var groupItems: some View {
        ForEach(agents.groups) { g in
            Button {
                agents.setGroup(agent.id, g.id)
            } label: {
                if agent.groupID == g.id { Label(g.name, systemImage: "checkmark") } else { Text(g.name) }
            }
        }
        Divider()
        Button("No group") { agents.setGroup(agent.id, nil) }
            .disabled(agents.group(of: agent) == nil)
    }
}

final class MenuAction: NSObject {
    let action: () -> Void
    init(_ action: @escaping () -> Void) { self.action = action }
    @objc func run() { action() }
}

func timeAgo(_ date: Date, now: Date) -> String {
    let secs = Int(now.timeIntervalSince(date))
    switch secs {
    case ..<60: return "now"
    case ..<3600: return "\(secs / 60)m ago"
    case ..<86400: return "\(secs / 3600)h ago"
    default: return "\(secs / 86400)d ago"
    }
}

struct StatusDot: View {
    let status: AgentStatus
    @State private var pulse = false

    var body: some View {
        Circle()
            .fill(status.color)
            .frame(width: 7, height: 7)
            .opacity(status == .working && pulse ? 0.35 : 1)
            .onAppear {
                guard status == .working else { return }
                withAnimation(.easeInOut(duration: 0.9).repeatForever()) { pulse = true }
            }
    }
}
