import SwiftUI
import AppKit

@main
struct StickyTasksApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var tasks = TaskStore()
    @StateObject private var agents = AgentsStore()
    @StateObject private var routines = RoutinesStore()
    @StateObject private var undo = UndoCenter()

    var body: some Scene {
        WindowGroup("Sticky Tasks", id: "main") {
            ContentView()
                .environmentObject(tasks)
                .environmentObject(agents)
                .environmentObject(routines)
                .environmentObject(undo)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 320, height: 460)
        .windowResizability(.contentMinSize)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Debug: STICKY_SNAPSHOT=/path/prefix renders both tabs to PNGs, then quits.
        guard let prefix = ProcessInfo.processInfo.environment["STICKY_SNAPSHOT"] else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            Self.snapshot(to: "\(prefix)_\(UserDefaults.standard.string(forKey: "tab") ?? "lists").png")
            NSApp.terminate(nil)
        }
    }

    static func snapshot(to path: String) {
        guard let view = NSApp.windows.first(where: { $0.isVisible })?.contentView?.superview,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}

/// Reaches the hosting NSWindow to make it behave like a sticky note.
struct WindowConfigurator: NSViewRepresentable {
    let pinned: Bool

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            window.level = pinned ? .floating : .normal
            window.isMovableByWindowBackground = true
            window.titlebarAppearsTransparent = true
            window.collectionBehavior.insert(.fullScreenAuxiliary)
            if pinned {
                window.collectionBehavior.insert(.canJoinAllSpaces)
            } else {
                window.collectionBehavior.remove(.canJoinAllSpaces)
            }
        }
    }
}
