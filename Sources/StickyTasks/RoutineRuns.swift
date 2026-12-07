import Foundation

/// A routine run that asked for you: Claude marked it as needing action, blocked, or worth a look.
struct RoutineRun: Identifiable, Hashable {
    let id: String          // the run's Claude session id (local_…)
    let routineId: String
    let title: String       // the routine's name, as the run's session shows it
    let started: Date
    let needsYou: Bool      // false = only worth a look
    let headline: String    // what Claude says you need to do, else its status line
    let detail: String
    let links: [URL]

    /// Opens the run's chat in Claude.
    var openURL: URL? {
        guard id.range(of: #"^local_[A-Za-z0-9-]{1,64}$"#, options: .regularExpression) != nil else { return nil }
        return URL(string: "claude://code/continue?session=\(id)")
    }
}

/// Finds flagged routine runs in the session files Claude desktop keeps for every Code chat.
/// A file is parsed again only when it changes, so the 15-second refresh stays cheap.
/// Used from one background task at a time (RoutinesStore makes sure of that).
final class RunReader: @unchecked Sendable {
    static let window: TimeInterval = 14 * 86400

    private struct File: Decodable {
        let sessionId: String?
        let scheduledTaskId: String?
        let createdAt: Double?          // epoch milliseconds
        let title: String?
        let postTurnSummary: Summary?
        let turnWrapUp: WrapUp?
        let prs: [PR]?

        struct Summary: Decodable {
            let status_category: String?
            let status_detail: String?
            let needs_action: String?
        }
        struct WrapUp: Decodable { let description: String? }
        struct PR: Decodable { let url: String? }
    }

    private var cache: [String: (modified: Date, run: RoutineRun?)] = [:]
    private let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    func load(now: Date = Date()) -> [RoutineRun] {
        let fm = FileManager.default
        let base = fm.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Claude/claude-code-sessions")
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        var seen = Set<String>()
        var runs: [RoutineRun] = []

        for account in (try? fm.contentsOfDirectory(at: base, includingPropertiesForKeys: nil)) ?? [] {
            for org in (try? fm.contentsOfDirectory(at: account, includingPropertiesForKeys: nil)) ?? [] {
                let files = (try? fm.contentsOfDirectory(at: org, includingPropertiesForKeys: keys)) ?? []
                for file in files where file.pathExtension == "json" && file.lastPathComponent.hasPrefix("local_") {
                    guard let modified = try? file.resourceValues(forKeys: Set(keys)).contentModificationDate,
                          now.timeIntervalSince(modified) < Self.window else { continue }
                    seen.insert(file.path)
                    let run: RoutineRun?
                    if let hit = cache[file.path], hit.modified == modified {
                        run = hit.run
                    } else {
                        run = parse(file)
                        cache[file.path] = (modified, run)
                    }
                    if let run, now.timeIntervalSince(run.started) < Self.window { runs.append(run) }
                }
            }
        }
        cache = cache.filter { seen.contains($0.key) }
        return runs.sorted {
            $0.needsYou != $1.needsYou ? $0.needsYou : $0.started > $1.started
        }
    }

    private func parse(_ url: URL) -> RoutineRun? {
        guard let data = try? Data(contentsOf: url),
              let f = try? JSONDecoder().decode(File.self, from: data),
              let id = f.sessionId, let task = f.scheduledTaskId, !task.isEmpty else { return nil }

        let summary = f.postTurnSummary
        let needs = clean(summary?.needs_action)
        let status = clean(summary?.status_detail)
        let wrap = clean(f.turnWrapUp?.description)
        let category = summary?.status_category ?? ""
        let needsYou = !needs.isEmpty || category == "blocked"
        guard needsYou || category == "review_ready" else { return nil }

        let headline = [needs, status, wrap].first { !$0.isEmpty } ?? "Finished and flagged for a look"
        let detail = [status, wrap].first { !$0.isEmpty && $0 != headline } ?? ""

        var links: [URL] = []
        for pr in f.prs ?? [] {
            if let s = pr.url, let u = URL(string: s), u.scheme == "https" { links.append(u) }
        }
        for text in [needs, status, wrap] { links += urls(in: text) }
        var unique = Set<URL>()
        links = links.filter { unique.insert($0).inserted }

        return RoutineRun(
            id: id,
            routineId: task,
            title: clean(f.title).isEmpty ? task : clean(f.title),
            started: Date(timeIntervalSince1970: (f.createdAt ?? 0) / 1000),
            needsYou: needsYou,
            headline: headline,
            detail: detail,
            links: Array(links.prefix(4))
        )
    }

    private func clean(_ s: String?) -> String {
        (s ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func urls(in text: String) -> [URL] {
        guard let detector, !text.isEmpty else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return detector.matches(in: text, range: range).compactMap { $0.url }.filter { $0.scheme == "https" }
    }
}
