import SwiftUI

struct ListsView: View {
    @EnvironmentObject var tasks: TaskStore
    @Environment(\.palette) private var p
    @State private var newItem = ""
    @State private var showAddList = false
    @State private var renaming: TaskList?
    @State private var showCompleted = false
    @FocusState private var addFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            chips
            if let idx = tasks.selectedIndex {
                items(tasks.data.lists[idx])
                addField
            } else {
                emptyLists
            }
        }
        .sheet(item: $renaming) { list in
            ListEditor(title: "Rename list", name: list.name, symbol: list.symbol, showSymbols: false) { name, _ in
                tasks.renameList(list.id, to: name)
            }
        }
    }

    // MARK: List chips

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(tasks.data.lists) { list in
                    let selected = list.id == tasks.data.lists[tasks.selectedIndex ?? 0].id
                    Button { tasks.select(list) } label: {
                        HStack(spacing: 4) {
                            Image(systemName: list.symbol).font(.system(size: 10))
                            Text(list.name).font(.system(size: 12, weight: selected ? .semibold : .regular))
                            if list.openCount > 0 {
                                Text("\(list.openCount)").font(.system(size: 10)).opacity(0.6)
                            }
                        }
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .foregroundStyle(selected ? p.onAccent : p.secondary)
                        .background(Capsule().fill(selected ? p.accent : p.faint))
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Rename…") { renaming = list }
                        Button("Delete list", role: .destructive) { tasks.deleteList(list.id) }
                    }
                }
                Button { showAddList = true } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(6)
                        .background(Circle().fill(p.faint))
                        .foregroundStyle(p.secondary)
                }
                .buttonStyle(.plain)
                .help("New list")
                .popover(isPresented: $showAddList, arrowEdge: .bottom) {
                    ListEditor(title: "New list", name: "", symbol: "checklist", showSymbols: true) { name, symbol in
                        tasks.addList(name: name, symbol: symbol)
                    }
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 8)
        }
    }

    // MARK: Items

    private func items(_ list: TaskList) -> some View {
        let open = list.items.filter { !$0.done }
        let done = list.items.filter { $0.done }
        return List {
            ForEach(open) { item in
                ItemRow(item: item)
            }
            .onMove { tasks.moveOpenItems(from: $0, to: $1) }

            if open.isEmpty && done.isEmpty {
                Text("Nothing here yet. Type below to add one.")
                    .font(.system(size: 12))
                    .foregroundStyle(p.tertiary)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .padding(.top, 8)
            }

            if !done.isEmpty {
                HStack {
                    Button {
                        withAnimation { showCompleted.toggle() }
                    } label: {
                        Label("Completed (\(done.count))", systemImage: showCompleted ? "chevron.down" : "chevron.right")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(p.tertiary)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    if showCompleted {
                        Button("Clear") { tasks.clearCompleted() }
                            .buttonStyle(.plain)
                            .font(.system(size: 11))
                            .foregroundStyle(p.accent)
                    }
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .padding(.top, 6)

                if showCompleted {
                    ForEach(done) { item in
                        ItemRow(item: item)
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, 26)
    }

    private var addField: some View {
        HStack(spacing: 6) {
            Image(systemName: "plus.circle.fill")
                .foregroundStyle(p.accent.opacity(0.85))
            TextField("Add a task or paste a link…", text: $newItem)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(p.text)
                .focused($addFocused)
                .onSubmit {
                    tasks.addItem(newItem)
                    newItem = ""
                    addFocused = true
                }
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(p.input)
    }

    private var emptyLists: some View {
        VStack(spacing: 8) {
            Spacer()
            Text("No lists yet").font(.system(size: 13, weight: .medium))
            Button("Create a list") { showAddList = true }
            Spacer()
        }
        .foregroundStyle(p.secondary)
    }
}

struct ItemRow: View {
    @EnvironmentObject var tasks: TaskStore
    @Environment(\.palette) private var p
    @EnvironmentObject var undo: UndoCenter
    let item: TaskItem
    @State private var hovering = false
    @State private var editing = false
    @FocusState private var focused: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Button {
                toggleDone()
            } label: {
                Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 14))
                    .foregroundStyle(item.done ? p.accent : p.tertiary)
            }
            .buttonStyle(.plain)
            .padding(.top, 1)

            Group {
                if editing {
                    TextField("", text: tasks.textBinding(for: item.id), axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .foregroundStyle(p.text)
                        .focused($focused)
                        .onSubmit { finishEditing() }
                        .onChange(of: focused) { _, isFocused in
                            if !isFocused { finishEditing() }
                        }
                        .onAppear { focused = true }
                } else {
                    LinkifiedText(text: item.text, done: item.done)
                        .contentShape(Rectangle())
                        .onTapGesture { editing = true }
                        .help("Click to edit")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if hovering && !editing {
                Button {
                    tasks.deleteItem(item.id)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(p.tertiary)
                }
                .buttonStyle(.plain)
                .padding(.top, 3)
                .help("Delete")
            }
        }
        .padding(.vertical, 2)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .onHover { hovering = $0 }
        .contextMenu {
            Button("Edit") { editing = true }
            Button(item.done ? "Mark as not done" : "Mark as done") { toggleDone() }
            Button("Delete", role: .destructive) { tasks.deleteItem(item.id) }
        }
    }

    /// Checks the task off (with an undo bar) or back on.
    private func toggleDone() {
        let id = item.id
        let marking = !item.done
        withAnimation(.easeOut(duration: 0.15)) { tasks.setDone(id, marking) }
        if marking {
            undo.push("Done: \(item.text)") { [tasks] in tasks.setDone(id, false) }
        }
    }

    private func finishEditing() {
        guard editing else { return }
        editing = false
        if item.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            tasks.deleteItem(item.id)
        }
    }
}

struct ListEditor: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    @State var name: String
    @State var symbol: String
    let showSymbols: Bool
    var symbols = ["checklist", "folder", "lightbulb", "star", "cart", "book", "briefcase", "house", "heart", "flag"]
    var placeholder = "Name, e.g. Ideas"
    let onSave: (String, String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            TextField(placeholder, text: $name)
                .textFieldStyle(.roundedBorder)
                .onSubmit(save)
            if showSymbols {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(26)), count: 5), spacing: 6) {
                    ForEach(symbols, id: \.self) { s in
                        Button { symbol = s } label: {
                            Image(systemName: s)
                                .frame(width: 24, height: 24)
                                .background(RoundedRectangle(cornerRadius: 5)
                                    .fill(symbol == s ? Color.accentColor.opacity(0.2) : .clear))
                        }
                        .buttonStyle(.plain)
                    }
                }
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
        .frame(width: 230)
    }

    private func save() {
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        onSave(name, symbol)
        dismiss()
    }
}
