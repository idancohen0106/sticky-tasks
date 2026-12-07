import Foundation
import AppKit

/// One Claude desktop routine (scheduled task). Read-only: the app can only start runs.
struct Routine: Identifiable, Hashable {
    let id: String
    let title: String
    let description: String
    let schedule: String
    let enabled: Bool
    let lastRunAt: Date?
    let cwd: String?

    /// Opens the routine's page in Claude, which has the "Run now" button.
    var openURL: URL? {
        let safe = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
        return URL(string: "claude://scheduled-task/\(safe)")
    }
}

@MainActor
final class RoutinesStore: ObservableObject {
    @Published private(set) var routines: [Routine] = []
    /// Flagged runs from the last 14 days, handled or not.
    @Published private(set) var flaggedRuns: [RoutineRun] = []
    /// Runs you marked as handled ("Got it"), by session id.
    @Published private(set) var handled: [String: Date] = Storage.load([String: Date].self, from: "routine_handled.json") ?? [:]
    private var timer: Timer?
    private let runReader = RunReader()
    private var loadingRuns = false

    init() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    var active: [Routine] { routines.filter(\.enabled) }
    var paused: [Routine] { routines.filter { !$0.enabled } }

    func run(_ routine: Routine) {
        if let url = routine.openURL { NSWorkspace.shared.open(url) }
    }

    /// Runs that still need you: flagged and not marked as handled.
    var attention: [RoutineRun] { flaggedRuns.filter { handled[$0.id] == nil } }
    var handledRuns: [RoutineRun] { flaggedRuns.filter { handled[$0.id] != nil } }

    func open(_ run: RoutineRun) {
        if let url = run.openURL { NSWorkspace.shared.open(url) }
    }

    func markHandled(_ run: RoutineRun) {
        handled[run.id] = Date()
        saveHandled()
    }

    func markNotHandled(_ run: RoutineRun) {
        handled[run.id] = nil
        saveHandled()
    }

    private func saveHandled() {
        // Forget marks older than the 14-day window: those runs are no longer listed.
        let cutoff = Date().addingTimeInterval(-RunReader.window - 86400)
        handled = handled.filter { $0.value > cutoff }
        Storage.save(handled, to: "routine_handled.json")
    }

    func refresh() {
        Task.detached(priority: .utility) {
            let loaded = RoutineReader.load()
            await MainActor.run { if loaded != self.routines { self.routines = loaded } }
        }
        guard !loadingRuns else { return }
        loadingRuns = true
        let reader = runReader
        Task.detached(priority: .utility) {
            let runs = reader.load()
            await MainActor.run {
                if runs != self.flaggedRuns { self.flaggedRuns = runs }
                self.loadingRuns = false
            }
        }
    }
}

enum RoutineReader {
    private struct StoreFile: Decodable {
        let scheduledTasks: [Entry]
    }

    private struct Entry: Decodable {
        let id: String
        let displayName: String?
        let cronExpression: String?
        let fireAt: Double?   // epoch milliseconds
        let enabled: Bool?
        let filePath: String?
        let lastRunAt: String?
        let cwd: String?
    }

    /// Claude desktop keeps one scheduled-tasks.json per account/org; the most recently
    /// written one is the account in use.
    static func storeURL() -> URL? {
        let base = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Claude/claude-code-sessions")
        let fm = FileManager.default
        var best: (URL, Date)?
        for a in (try? fm.contentsOfDirectory(at: base, includingPropertiesForKeys: nil)) ?? [] {
            for b in (try? fm.contentsOfDirectory(at: a, includingPropertiesForKeys: nil)) ?? [] {
                let f = b.appendingPathComponent("scheduled-tasks.json")
                guard let m = (try? fm.attributesOfItem(atPath: f.path))?[.modificationDate] as? Date else { continue }
                if best == nil || m > best!.1 { best = (f, m) }
            }
        }
        return best?.0
    }

    static func load() -> [Routine] {
        guard let url = storeURL(), let data = try? Data(contentsOf: url),
              let store = try? JSONDecoder().decode(StoreFile.self, from: data) else { return [] }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        return store.scheduledTasks.map { e in
            let front = e.filePath.flatMap(frontMatter) ?? [:]
            let schedule: String
            if let cron = e.cronExpression {
                schedule = CronText.describe(cron)
            } else if let fire = e.fireAt {
                let d = Date(timeIntervalSince1970: fire / 1000)
                schedule = "Once, " + d.formatted(date: .abbreviated, time: .shortened)
            } else {
                schedule = "Manual only"
            }
            return Routine(
                id: e.id,
                title: e.displayName ?? front["name"] ?? e.id,
                description: front["description"] ?? "",
                schedule: schedule,
                enabled: e.enabled ?? false,
                lastRunAt: e.lastRunAt.flatMap { iso.date(from: $0) },
                cwd: e.cwd
            )
        }
        .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    /// Reads `key: value` lines from a SKILL.md YAML front matter block.
    private static func frontMatter(_ path: String) -> [String: String]? {
        guard let text = try? String(contentsOfFile: path, encoding: .utf8), text.hasPrefix("---") else { return nil }
        var result: [String: String] = [:]
        for line in text.split(separator: "\n").dropFirst() {
            if line.hasPrefix("---") { break }
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            result[key] = value.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
        }
        return result
    }
}

/// Turns the common cron shapes Claude routines use into short English.
enum CronText {
    private static let days = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    static func describe(_ cron: String) -> String {
        let f = cron.split(separator: " ").map(String.init)
        guard f.count == 5 else { return cron }
        let (minute, hour, dom, month, dow) = (f[0], f[1], f[2], f[3], f[4])
        guard month == "*" else { return cron }

        var when: String
        if minute.hasPrefix("*/"), let n = Int(minute.dropFirst(2)) {
            when = "Every \(n) min"
            if let range = hourRange(hour) { when += ", \(range)" }
        } else if let m = Int(minute), let h = Int(hour) {
            when = String(format: "%02d:%02d", h, m)
        } else if minute == "0", hour == "*" {
            when = "Every hour"
        } else {
            return cron
        }

        if dom != "*" {
            if let d = Int(dom) { return "\(when), day \(d) of the month" }
            return cron
        }
        if dow == "*" { return "\(when), daily" }
        guard let daysText = dayText(dow) else { return cron }
        return "\(when), \(daysText)"
    }

    private static func hourRange(_ hour: String) -> String? {
        if hour == "*" { return nil }
        let parts = hour.split(separator: "-").compactMap { Int($0) }
        if parts.count == 2 { return String(format: "%02d:00–%02d:59", parts[0], parts[1]) }
        return nil
    }

    private static func dayText(_ dow: String) -> String? {
        let parts = dow.split(separator: "-").compactMap { Int($0) }
        if parts.count == 2, dow.contains("-"), parts.allSatisfy({ (0...7).contains($0) }) {
            return "\(days[parts[0] % 7])–\(days[parts[1] % 7])"
        }
        let list = dow.split(separator: ",").compactMap { Int($0) }
        if !list.isEmpty, list.allSatisfy({ (0...7).contains($0) }) {
            return list.map { days[$0 % 7] }.joined(separator: ", ")
        }
        return nil
    }
}
