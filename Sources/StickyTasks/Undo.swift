import SwiftUI

/// Remembers the last "done" action so it can be taken back from the undo bar or with ⌘Z.
@MainActor
final class UndoCenter: ObservableObject {
    struct Entry: Identifiable {
        let id = UUID()
        let message: String
        let undo: () -> Void
    }

    /// How long the undo bar stays up.
    static let visibleFor: Duration = .seconds(8)

    @Published private(set) var current: Entry?
    private var hideTask: Task<Void, Never>?

    func push(_ message: String, undo: @escaping () -> Void) {
        let entry = Entry(message: message, undo: undo)
        withAnimation(.easeOut(duration: 0.2)) { current = entry }
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: Self.visibleFor)
            guard !Task.isCancelled, let self, self.current?.id == entry.id else { return }
            withAnimation(.easeIn(duration: 0.2)) { self.current = nil }
        }
    }

    func undoLast() {
        guard let entry = current else { return }
        hideTask?.cancel()
        withAnimation(.easeOut(duration: 0.2)) {
            entry.undo()
            current = nil
        }
    }

    func dismiss() {
        hideTask?.cancel()
        withAnimation(.easeIn(duration: 0.2)) { current = nil }
    }
}

/// "Done: … · Undo" bar shown at the bottom of the window after marking something done.
struct UndoBar: View {
    @EnvironmentObject var undo: UndoCenter
    @Environment(\.palette) private var p

    var body: some View {
        if let entry = undo.current {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(Color(nsColor: .systemGreen))
                Text(entry.message)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                Button("Undo") { undo.undoLast() }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color(red: 0.42, green: 0.70, blue: 1.0))
                    .keyboardShortcut("z", modifiers: .command)
                    .help("Undo (⌘Z)")
                Button {
                    undo.dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .buttonStyle(.plain)
                .help("Dismiss")
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(white: 0.16).opacity(0.94))
                    .shadow(color: .black.opacity(0.25), radius: 8, y: 3)
            )
            .padding(.horizontal, 10)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .id(entry.id)
        }
    }
}
