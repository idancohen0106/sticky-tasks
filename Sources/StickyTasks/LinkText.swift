import SwiftUI
import AppKit

/// Task text where every URL becomes a clickable chip (an icon for known services).
struct LinkifiedText: View {
    let text: String
    let done: Bool
    @Environment(\.palette) private var p

    var body: some View {
        FlowLayout(spacing: 4, lineSpacing: 3) {
            ForEach(Array(LinkToken.parse(text).enumerated()), id: \.offset) { _, token in
                switch token {
                case .word(let word):
                    Text(word)
                        .font(.system(size: 13))
                        .foregroundStyle(done ? p.tertiary : p.text)
                        .strikethrough(done, color: p.tertiary)
                case .link(let url):
                    LinkChip(url: url, dimmed: done)
                }
            }
        }
    }
}

enum LinkToken {
    case word(String)
    case link(URL)

    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    static func parse(_ text: String) -> [LinkToken] {
        let ns = text as NSString
        var tokens: [LinkToken] = []
        var cursor = 0

        func addWords(upTo end: Int) {
            guard end > cursor else { return }
            let chunk = ns.substring(with: NSRange(location: cursor, length: end - cursor))
            for w in chunk.split(whereSeparator: { $0.isWhitespace }) { tokens.append(.word(String(w))) }
        }

        let matches = detector?.matches(in: text, range: NSRange(location: 0, length: ns.length)) ?? []
        for m in matches {
            guard let url = m.url, let scheme = url.scheme?.lowercased(),
                  ["http", "https"].contains(scheme) else { continue }
            addWords(upTo: m.range.location)
            tokens.append(.link(url))
            cursor = m.range.location + m.range.length
        }
        addWords(upTo: ns.length)
        return tokens
    }
}

struct LinkChip: View {
    let url: URL
    var dimmed = false
    @Environment(\.palette) private var p
    @State private var hovering = false

    var body: some View {
        let kind = LinkKind(url)
        Button {
            NSWorkspace.shared.open(url)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: kind.symbol)
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 15, height: 15)
                    .background(RoundedRectangle(cornerRadius: 4).fill(kind.color))
                Text(kind.label)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(p.text)
                    .lineLimit(1)
            }
            .padding(.leading, 2).padding(.trailing, 7).padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 6).fill(hovering ? p.faint.opacity(2) : p.faint))
            .opacity(dimmed ? 0.55 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(url.absoluteString)
        .contextMenu {
            Button("Open link") { NSWorkspace.shared.open(url) }
            Button("Copy link") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(url.absoluteString, forType: .string)
            }
        }
    }
}

/// How a link is shown: a short label, an SF Symbol, and a badge color.
struct LinkKind {
    let label: String
    let symbol: String
    let color: Color

    private static func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r, green: g, blue: b) }

    init(_ url: URL) {
        let host = (url.host ?? "").lowercased()
        let path = url.path

        func match(_ pattern: String) -> String? {
            guard let re = try? NSRegularExpression(pattern: pattern),
                  let m = re.firstMatch(in: path, range: NSRange(path.startIndex..., in: path)),
                  m.numberOfRanges > 1, let r = Range(m.range(at: 1), in: path) else { return nil }
            return String(path[r])
        }

        switch true {
        case host == "docs.google.com" && path.hasPrefix("/presentation"):
            self.init(label: "Slides", symbol: "play.rectangle.fill", color: Self.rgb(0.96, 0.66, 0.0))
        case host == "docs.google.com" && path.hasPrefix("/spreadsheets"):
            self.init(label: "Sheets", symbol: "tablecells", color: Self.rgb(0.06, 0.62, 0.35))
        case host == "docs.google.com" && path.hasPrefix("/document"):
            self.init(label: "Docs", symbol: "doc.text.fill", color: Self.rgb(0.26, 0.52, 0.96))
        case host == "docs.google.com" && path.hasPrefix("/forms"):
            self.init(label: "Forms", symbol: "checklist", color: Self.rgb(0.40, 0.23, 0.72))
        case host == "drive.google.com" || host == "docs.google.com":
            self.init(label: "Drive", symbol: "externaldrive.fill", color: Self.rgb(0.13, 0.59, 0.95))
        case host.hasSuffix("atlassian.net") && path.contains("/wiki"):
            self.init(label: "Confluence", symbol: "book.fill", color: Self.rgb(0.09, 0.36, 0.82))
        case host.hasSuffix("atlassian.net"):
            let key = match(#"/browse/([A-Z][A-Z0-9]+-\d+)"#)
                ?? URLComponents(url: url, resolvingAgainstBaseURL: false)?
                    .queryItems?.first(where: { $0.name == "selectedIssue" })?.value
            self.init(label: key ?? "Jira", symbol: "ticket.fill", color: Self.rgb(0.0, 0.40, 0.85))
        case host == "github.com":
            if let n = match(#"/pull/(\d+)"#) {
                self.init(label: "PR #\(n)", symbol: "arrow.triangle.pull", color: Self.rgb(0.51, 0.31, 0.85))
            } else if let n = match(#"/issues/(\d+)"#) {
                self.init(label: "Issue #\(n)", symbol: "exclamationmark.circle.fill", color: Self.rgb(0.13, 0.55, 0.28))
            } else {
                self.init(label: "GitHub", symbol: "chevron.left.forwardslash.chevron.right", color: Self.rgb(0.15, 0.16, 0.18))
            }
        case host.hasSuffix("slack.com"):
            self.init(label: "Slack", symbol: "number", color: Self.rgb(0.29, 0.08, 0.29))
        case host.hasSuffix("figma.com"):
            self.init(label: "Figma", symbol: "paintbrush.pointed.fill", color: Self.rgb(0.95, 0.31, 0.12))
        case host.hasSuffix("loom.com"):
            self.init(label: "Loom", symbol: "video.fill", color: Self.rgb(0.38, 0.33, 0.95))
        case host.hasSuffix("mixpanel.com"):
            self.init(label: "Mixpanel", symbol: "chart.bar.fill", color: Self.rgb(0.47, 0.33, 0.93))
        case host.hasSuffix("optibus.co"):
            self.init(label: "Optibus", symbol: "bus.fill", color: Self.rgb(0.0, 0.47, 0.84))
        case host.hasSuffix("claude.ai"):
            self.init(label: "Claude", symbol: "sparkle", color: Self.rgb(0.80, 0.45, 0.30))
        default:
            let domain = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
            self.init(label: domain.isEmpty ? "Link" : domain, symbol: "link", color: Self.rgb(0.45, 0.47, 0.50))
        }
    }

    private init(label: String, symbol: String, color: Color) {
        self.label = label
        self.symbol = symbol
        self.color = color
    }
}

/// Lays children out left to right and wraps to new lines, centering each line vertically.
struct FlowLayout: Layout {
    var spacing: CGFloat = 4
    var lineSpacing: CGFloat = 3

    private struct Line { var items: [(index: Int, size: CGSize)] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func lines(_ subviews: Subviews, maxWidth: CGFloat) -> [Line] {
        var result: [Line] = []
        var line = Line()
        for (i, view) in subviews.enumerated() {
            var size = view.sizeThatFits(.unspecified)
            size.width = min(size.width, maxWidth)
            let needed = line.items.isEmpty ? size.width : line.width + spacing + size.width
            if !line.items.isEmpty && needed > maxWidth {
                result.append(line)
                line = Line()
            }
            line.width = line.items.isEmpty ? size.width : line.width + spacing + size.width
            line.height = max(line.height, size.height)
            line.items.append((i, size))
        }
        if !line.items.isEmpty { result.append(line) }
        return result
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? .greatestFiniteMagnitude
        let ls = lines(subviews, maxWidth: maxWidth)
        let height = ls.reduce(0) { $0 + $1.height } + lineSpacing * CGFloat(max(0, ls.count - 1))
        let widest = ls.map(\.width).max() ?? 0
        return CGSize(width: maxWidth == .greatestFiniteMagnitude ? widest : maxWidth, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in lines(subviews, maxWidth: bounds.width) {
            var x = bounds.minX
            for item in line.items {
                let origin = CGPoint(x: x, y: y + (line.height - item.size.height) / 2)
                subviews[item.index].place(at: origin, proposal: ProposedViewSize(item.size))
                x += item.size.width + spacing
            }
            y += line.height + lineSpacing
        }
    }
}
