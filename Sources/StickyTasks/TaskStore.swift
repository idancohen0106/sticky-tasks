import SwiftUI

struct TaskItem: Identifiable, Codable, Hashable {
    var id = UUID()
    var text: String
    var done = false
    var createdAt = Date()
}

struct TaskList: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var symbol: String
    var items: [TaskItem] = []

    var openCount: Int { items.filter { !$0.done }.count }
}

struct AppData: Codable {
    var lists: [TaskList]
    var selectedListID: UUID?
    var theme: AppTheme = .yellow
    var pinned: Bool = true

    // "noteColor" is the key older versions saved the color under.
    enum CodingKeys: String, CodingKey {
        case lists, selectedListID, pinned
        case theme = "noteColor"
    }

    static let starter: AppData = {
        let todo = TaskList(name: "To do", symbol: "checklist")
        let projects = TaskList(name: "Projects", symbol: "folder")
        return AppData(lists: [todo, projects], selectedListID: todo.id)
    }()
}

@MainActor
final class TaskStore: ObservableObject {
    private static let file = "lists.json"

    @Published var data: AppData {
        didSet { Storage.save(data, to: Self.file) }
    }

    init() {
        data = Storage.load(AppData.self, from: Self.file) ?? AppData.starter
    }

    // MARK: Lists

    var selectedIndex: Int? {
        if let id = data.selectedListID, let idx = data.lists.firstIndex(where: { $0.id == id }) {
            return idx
        }
        return data.lists.isEmpty ? nil : 0
    }

    func select(_ list: TaskList) { data.selectedListID = list.id }

    func addList(name: String, symbol: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let list = TaskList(name: trimmed, symbol: symbol)
        data.lists.append(list)
        data.selectedListID = list.id
    }

    func renameList(_ id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let idx = data.lists.firstIndex(where: { $0.id == id }) else { return }
        data.lists[idx].name = trimmed
    }

    func deleteList(_ id: UUID) {
        data.lists.removeAll { $0.id == id }
        if data.selectedListID == id { data.selectedListID = data.lists.first?.id }
    }

    // MARK: Items

    func addItem(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let idx = selectedIndex else { return }
        data.lists[idx].items.append(TaskItem(text: trimmed))
    }

    func toggle(_ itemID: UUID) {
        mutateItem(itemID) { $0.done.toggle() }
    }

    /// Sets done on an item in any list (undo may run after you switched lists).
    func setDone(_ itemID: UUID, _ done: Bool) {
        for l in data.lists.indices {
            if let i = data.lists[l].items.firstIndex(where: { $0.id == itemID }) {
                data.lists[l].items[i].done = done
                return
            }
        }
    }

    func deleteItem(_ itemID: UUID) {
        guard let l = selectedIndex else { return }
        data.lists[l].items.removeAll { $0.id == itemID }
    }

    func clearCompleted() {
        guard let l = selectedIndex else { return }
        data.lists[l].items.removeAll { $0.done }
    }

    /// Reorders within the open (not done) items of the selected list.
    func moveOpenItems(from source: IndexSet, to destination: Int) {
        guard let l = selectedIndex else { return }
        var open = data.lists[l].items.filter { !$0.done }
        let done = data.lists[l].items.filter { $0.done }
        open.move(fromOffsets: source, toOffset: destination)
        data.lists[l].items = open + done
    }

    func textBinding(for itemID: UUID) -> Binding<String> {
        Binding(
            get: { [weak self] in
                guard let self, let l = self.selectedIndex else { return "" }
                return self.data.lists[l].items.first { $0.id == itemID }?.text ?? ""
            },
            set: { [weak self] newValue in
                self?.mutateItem(itemID) { $0.text = newValue }
            }
        )
    }

    private func mutateItem(_ itemID: UUID, _ change: (inout TaskItem) -> Void) {
        guard let l = selectedIndex,
              let i = data.lists[l].items.firstIndex(where: { $0.id == itemID }) else { return }
        change(&data.lists[l].items[i])
    }
}
