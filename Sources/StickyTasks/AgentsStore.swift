import Foundation
import SwiftUI

enum AgentStatus: String, Codable {
    case working, waiting, others, parked, closed

    var label: String {
        switch self {
        case .working: return "Working"
        case .waiting: return "Waiting for you"
        case .others: return "Waiting for someone else"
        case .parked: return "Parked"
        case .closed: return "Closed"
        }
    }

    var color: Color {
        switch self {
        case .working: return Color(red: 0.13, green: 0.60, blue: 0.30)
        case .waiting: return Color(red: 0.90, green: 0.45, blue: 0.05)
        case .others: return Color(nsColor: .systemPurple)
        case .parked: return Color(nsColor: .systemBlue)
        case .closed: return Color.gray
        }
    }
}

/// A user-defined bucket for chats, e.g. "SA tickets" or "Processes".
struct AgentGroup: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var symbol: String
    /// Words that file a new chat here automatically.
    var keywords: [String]? = nil

    /// New installs start with no groups; add your own with "+" on the Agents tab.
    static let defaults: [AgentGroup] = []

    var autoKeywords: [String] { keywords ?? [] }

    /// The first keyword found at the start of a word in `text` (case-insensitive), if any.
    /// "OS-" matches "OS-92199"; "process" matches "processes" but not "subprocess".
    func firstMatch(in text: String) -> String? {
        for raw in autoKeywords {
            let k = raw.trimmingCharacters(in: .whitespaces)
            guard !k.isEmpty else { continue }
            let pattern = "(?<![A-Za-z0-9])" + NSRegularExpression.escapedPattern(for: k)
            if text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil { return k }
        }
        return nil
    }
}

/// Why an idle chat is not waiting on you.
enum AgentHold: String, Codable, CaseIterable {
    case others, parked

    var status: AgentStatus { self == .parked ? .parked : .others }
}

struct AgentRecord: Identifiable, Codable, Hashable {
    var id: String            // Claude sessionId
    var name: String
    var summary: String
    var cwd: String
    var transcriptPath: String?
    var firstSeen: Date
    var lastActive: Date
    var status: AgentStatus
    var done: Bool = false
    var doneAt: Date?
    var hostSessionId: String?   // Claude desktop's "local_..." id, used to open the chat
    var groupID: String?
    var groupLocked: Bool?       // you picked the group (or "No group") yourself: never auto-file
    var autoMatch: String?       // keyword that auto-filed this chat
    var parkedAt: Date?          // when you put it on hold (parked or waiting for someone else)
    var hold: AgentHold?         // nil with parkedAt set = parked (older saves)

    var currentHold: AgentHold? { parkedAt == nil ? nil : (hold ?? .parked) }

    /// What the card shows: an idle chat on hold reads "Parked" or "Waiting for someone else".
    var shownStatus: AgentStatus {
        guard status == .waiting, let h = currentHold else { return status }
        return h.status
    }

    var projectName: String { (cwd as NSString).lastPathComponent }

    /// Deep link that opens this chat in the Claude desktop app.
    var openURL: URL? {
        if let host = hostSessionId, host.hasPrefix("local_") {
            return URL(string: "claude://code/continue?session=\(host)")
        }
        // Terminal (CLI) sessions: Claude desktop imports and opens them.
        return URL(string: "claude://resume?session=\(id)")
    }
}

/// What one scan of ~/.claude learns about a live session.
struct LiveSession {
    let sessionId: String
    let name: String
    let summary: String
    let cwd: String
    let transcriptPath: String
    let status: AgentStatus
    let lastActive: Date
    let hostSessionId: String?
    let firstPrompt: String?
}

@MainActor
final class AgentsStore: ObservableObject {
    private static let file = "agents.json"

    @Published private(set) var agents: [AgentRecord] {
        didSet { Storage.save(agents, to: Self.file) }
    }

    private static let groupsFile = "agent_groups.json"

    @Published private(set) var groups: [AgentGroup] {
        didSet { Storage.save(groups, to: Self.groupsFile) }
    }

    private var timer: Timer?
    private var scanning = false
    private let scanner = SessionScanner()

    init() {
        agents = Storage.load([AgentRecord].self, from: Self.file) ?? []
        groups = Storage.load([AgentGroup].self, from: Self.groupsFile) ?? AgentGroup.defaults
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    var active: [AgentRecord] {
        agents.filter { !$0.done }.sorted { lhs, rhs in
            if lhs.shownStatus != rhs.shownStatus { return rank(lhs.shownStatus) < rank(rhs.shownStatus) }
            return lhs.lastActive > rhs.lastActive
        }
    }

    var finished: [AgentRecord] {
        agents.filter { $0.done }.sorted { ($0.doneAt ?? .distantPast) > ($1.doneAt ?? .distantPast) }
    }

    var waitingCount: Int { agents.filter { !$0.done && $0.shownStatus == .waiting }.count }

    private func rank(_ s: AgentStatus) -> Int {
        switch s {
        case .waiting: return 0
        case .working: return 1
        case .others: return 2
        case .parked: return 3
        case .closed: return 4
        }
    }

    func setDone(_ id: String, _ done: Bool) {
        guard let i = agents.firstIndex(where: { $0.id == id }) else { return }
        agents[i].done = done
        agents[i].doneAt = done ? Date() : nil
    }

    /// nil = back to "Waiting for you".
    func setHold(_ id: String, _ hold: AgentHold?) {
        guard let i = agents.firstIndex(where: { $0.id == id }) else { return }
        agents[i].hold = hold
        agents[i].parkedAt = hold == nil ? nil : Date()
    }

    func remove(_ id: String) { agents.removeAll { $0.id == id } }

    // MARK: Groups

    /// The chat's group, or nil when it has none (or its group was deleted).
    func group(of agent: AgentRecord) -> AgentGroup? {
        guard let gid = agent.groupID else { return nil }
        return groups.first { $0.id == gid }
    }

    func setGroup(_ agentID: String, _ groupID: String?) {
        guard let i = agents.firstIndex(where: { $0.id == agentID }) else { return }
        agents[i].groupID = groupID
        agents[i].groupLocked = true
        agents[i].autoMatch = nil
    }

    @discardableResult
    func addGroup(name: String, symbol: String, keywords: [String]) -> AgentGroup {
        let g = AgentGroup(id: UUID().uuidString, name: name.trimmingCharacters(in: .whitespaces),
                           symbol: symbol, keywords: keywords)
        groups.append(g)
        return g
    }

    func updateGroup(_ id: String, name: String, symbol: String, keywords: [String]) {
        guard let i = groups.firstIndex(where: { $0.id == id }) else { return }
        groups[i].name = name.trimmingCharacters(in: .whitespaces)
        groups[i].symbol = symbol
        groups[i].keywords = keywords
        refresh()
    }

    /// Files a chat into a group only when it clearly belongs there: exactly one group's
    /// keywords match the title, or (if none match the title) exactly one matches the first
    /// message. Ties are left unfiled. Chats you filed yourself, or that have a group, are left alone.
    private func autoFile(_ rec: inout AgentRecord, _ s: LiveSession) {
        guard rec.groupID == nil, rec.groupLocked != true else { return }
        func hits(_ text: String) -> [(String, String)] {
            groups.compactMap { g in g.firstMatch(in: text).map { (g.id, $0) } }
        }
        var found = hits(s.name)
        if found.isEmpty { found = hits(s.name + "\n" + (s.firstPrompt ?? "")) }
        guard found.count == 1 else { return }
        rec.groupID = found[0].0
        rec.autoMatch = found[0].1
    }

    func deleteGroup(_ id: String) {
        groups.removeAll { $0.id == id }
        for i in agents.indices where agents[i].groupID == id { agents[i].groupID = nil }
    }

    func clearFinished() { agents.removeAll { $0.done } }

    func refresh() {
        // STICKY_NO_SCAN keeps screenshots to the seeded data only (no live chats).
        guard !scanning, ProcessInfo.processInfo.environment["STICKY_NO_SCAN"] == nil else { return }
        scanning = true
        let scanner = self.scanner
        Task.detached(priority: .utility) {
            let live = scanner.scan()
            await MainActor.run {
                self.merge(live)
                self.scanning = false
            }
        }
    }

    private func merge(_ live: [LiveSession]) {
        var updated = agents
        let liveIDs = Set(live.map(\.sessionId))

        for session in live {
            if let i = updated.firstIndex(where: { $0.id == session.sessionId }) {
                var rec = updated[i]
                rec.name = session.name
                rec.summary = session.summary
                rec.cwd = session.cwd
                rec.transcriptPath = session.transcriptPath
                rec.status = session.status
                rec.hostSessionId = session.hostSessionId ?? rec.hostSessionId
                // A chat you marked done comes back if you start working in it again.
                if rec.done, let doneAt = rec.doneAt, session.lastActive > doneAt.addingTimeInterval(10),
                   session.status == .working {
                    rec.done = false
                    rec.doneAt = nil
                }
                // A chat on hold goes back to normal once you send it a new message.
                if let parkedAt = rec.parkedAt, session.status == .working,
                   session.lastActive > parkedAt.addingTimeInterval(10) {
                    rec.parkedAt = nil
                    rec.hold = nil
                }
                rec.lastActive = max(rec.lastActive, session.lastActive)
                autoFile(&rec, session)
                updated[i] = rec
            } else {
                var rec = AgentRecord(
                    id: session.sessionId,
                    name: session.name,
                    summary: session.summary,
                    cwd: session.cwd,
                    transcriptPath: session.transcriptPath,
                    firstSeen: Date(),
                    lastActive: session.lastActive,
                    status: session.status,
                    hostSessionId: session.hostSessionId
                )
                autoFile(&rec, session)
                updated.append(rec)
            }
        }

        for i in updated.indices where !liveIDs.contains(updated[i].id) && updated[i].status != .closed {
            updated[i].status = .closed
        }

        // Forget chats that were finished more than a week ago.
        let cutoff = Date().addingTimeInterval(-7 * 24 * 3600)
        updated.removeAll { $0.done && ($0.doneAt ?? .distantPast) < cutoff }

        if updated != agents { agents = updated }
    }
}

/// Reads Claude Code's live-session registry (~/.claude/sessions/<pid>.json) and each
/// session's transcript (~/.claude/projects/<project>/<sessionId>.jsonl).
final class SessionScanner: @unchecked Sendable {
    private let home = FileManager.default.homeDirectoryForCurrentUser
    private var transcriptPaths: [String: URL] = [:]
    private var cache: [String: (stamp: String, info: TranscriptInfo)] = [:]
    private let lock = NSLock()

    private struct SessionFile: Decodable {
        let pid: Int32
        let sessionId: String
        let cwd: String?
        let name: String?
        let status: String?
        let kind: String?
        let updatedAt: Double?
        let hostSessionId: String?
    }

    func scan() -> [LiveSession] {
        lock.lock(); defer { lock.unlock() }
        let dir = home.appendingPathComponent(".claude/sessions")
        guard let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
            return []
        }
        var result: [LiveSession] = []
        for file in files where file.pathExtension == "json" {
            guard let data = try? Data(contentsOf: file),
                  let s = try? JSONDecoder().decode(SessionFile.self, from: data) else { continue }
            if let kind = s.kind, kind != "interactive" { continue }
            guard isAlive(s.pid) else { continue }
            guard let transcript = transcriptURL(for: s.sessionId) else { continue }
            let info = transcriptInfo(transcript)
            // Pre-warmed sessions have no prompt yet: they are not real chats.
            guard info.firstPrompt != nil else { continue }

            let name = nonEmpty(s.name) ?? info.title ?? info.firstPrompt.map { shorten($0, 50) } ?? "Untitled chat"
            let summary = info.lastRecap.map(firstSentence) ?? info.firstPrompt.map { shorten($0, 160) } ?? "Just started"
            let status: AgentStatus = s.status == "busy" ? .working : .waiting
            let lastActive = s.updatedAt.map { Date(timeIntervalSince1970: $0 / 1000) } ?? Date()

            result.append(LiveSession(
                sessionId: s.sessionId, name: name, summary: summary,
                cwd: s.cwd ?? "", transcriptPath: transcript.path,
                status: status, lastActive: lastActive,
                hostSessionId: s.hostSessionId,
                firstPrompt: info.firstPrompt
            ))
        }
        return result
    }

    private func isAlive(_ pid: Int32) -> Bool {
        kill(pid, 0) == 0 || errno == EPERM
    }

    private func transcriptURL(for sessionId: String) -> URL? {
        if let url = transcriptPaths[sessionId], FileManager.default.fileExists(atPath: url.path) { return url }
        let projects = home.appendingPathComponent(".claude/projects")
        guard let dirs = try? FileManager.default.contentsOfDirectory(at: projects, includingPropertiesForKeys: nil) else {
            return nil
        }
        for d in dirs {
            let candidate = d.appendingPathComponent("\(sessionId).jsonl")
            if FileManager.default.fileExists(atPath: candidate.path) {
                transcriptPaths[sessionId] = candidate
                return candidate
            }
        }
        return nil
    }

    private func transcriptInfo(_ url: URL) -> TranscriptInfo {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attrs?[.size] as? NSNumber)?.intValue ?? 0
        let mtime = (attrs?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        let stamp = "\(size)-\(mtime)"
        if let hit = cache[url.path], hit.stamp == stamp { return hit.info }
        let info = TranscriptReader.read(url, size: size)
        cache[url.path] = (stamp, info)
        return info
    }

    private func nonEmpty(_ s: String?) -> String? {
        guard let s, !s.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return s
    }
}

struct TranscriptInfo {
    var title: String?
    var firstPrompt: String?
    var lastRecap: String?
}

enum TranscriptReader {
    private static let headBytes = 512 * 1024
    private static let tailBytes = 2 * 1024 * 1024

    static func read(_ url: URL, size: Int) -> TranscriptInfo {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return TranscriptInfo() }
        defer { try? handle.close() }
        var info = TranscriptInfo()

        let head = (try? handle.read(upToCount: headBytes)) ?? Data()
        for line in lines(head, dropFirstPartial: false) {
            if info.firstPrompt == nil, let p = userPrompt(line) { info.firstPrompt = p }
            if let t = title(line) { info.title = t }
        }

        var tail = head
        if size > headBytes {
            let offset = UInt64(max(0, size - tailBytes))
            try? handle.seek(toOffset: offset)
            tail = (try? handle.readToEnd()) ?? Data()
        }
        for line in lines(tail, dropFirstPartial: size > headBytes) {
            if let r = recap(line) { info.lastRecap = r }
            if let t = title(line) { info.title = t }
        }
        return info
    }

    private static func lines(_ data: Data, dropFirstPartial: Bool) -> [Substring] {
        let text = String(decoding: data, as: UTF8.self)
        var parts = text.split(separator: "\n", omittingEmptySubsequences: true)
        if dropFirstPartial, !parts.isEmpty { parts.removeFirst() }
        return parts
    }

    private static func json(_ line: Substring) -> [String: Any]? {
        guard let data = line.data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private static func title(_ line: Substring) -> String? {
        guard line.contains("\"custom-title\"") || line.contains("\"ai-title\""),
              let obj = json(line) else { return nil }
        return (obj["customTitle"] as? String) ?? (obj["aiTitle"] as? String)
    }

    private static func recap(_ line: Substring) -> String? {
        guard line.contains("mcp__ccd_turn__wrap_up"), let obj = json(line),
              let message = obj["message"] as? [String: Any],
              let content = message["content"] as? [[String: Any]] else { return nil }
        for block in content where (block["name"] as? String) == "mcp__ccd_turn__wrap_up" {
            if let input = block["input"] as? [String: Any], let recap = input["recap"] as? String {
                return recap
            }
        }
        return nil
    }

    private static func userPrompt(_ line: Substring) -> String? {
        guard line.contains("\"type\":\"user\""), let obj = json(line),
              obj["type"] as? String == "user", obj["isMeta"] as? Bool != true,
              let message = obj["message"] as? [String: Any] else { return nil }
        var texts: [String] = []
        if let s = message["content"] as? String {
            texts = [s]
        } else if let blocks = message["content"] as? [[String: Any]] {
            texts = blocks.compactMap { $0["type"] as? String == "text" ? $0["text"] as? String : nil }
        }
        for t in texts {
            let clean = t.trimmingCharacters(in: .whitespacesAndNewlines)
            if clean.isEmpty || clean.hasPrefix("<") || clean.hasPrefix("[Request interrupted") { continue }
            return clean
        }
        return nil
    }
}

func shorten(_ s: String, _ max: Int) -> String {
    let flat = s.components(separatedBy: .newlines).joined(separator: " ")
        .replacingOccurrences(of: "  ", with: " ")
    return flat.count > max ? String(flat.prefix(max - 1)) + "…" : flat
}

func firstSentence(_ s: String) -> String {
    let flat = shorten(s, 400)
    if let r = flat.range(of: ". ") {
        return String(flat[..<r.lowerBound]) + "."
    }
    return flat
}
