import SwiftUI
import AppKit

/// Visual style of the whole window: two app looks plus the sticky-note colors.
enum AppTheme: String, Codable, CaseIterable, Identifiable {
    case system, graphite, yellow, pink, blue, green, purple

    var id: String { rawValue }

    static let appStyles: [AppTheme] = [.system, .graphite]
    static let notes: [AppTheme] = [.yellow, .pink, .blue, .green, .purple]

    var label: String {
        switch self {
        case .system: return "macOS (follows light/dark)"
        case .graphite: return "Graphite (dark)"
        default: return rawValue.capitalized
        }
    }

    var palette: Palette {
        switch self {
        case .system: return .system
        case .graphite: return .graphite
        case .yellow: return .note(bg: (1.00, 0.95, 0.62), accent: (0.62, 0.48, 0.00))
        case .pink: return .note(bg: (1.00, 0.83, 0.88), accent: (0.70, 0.20, 0.38))
        case .blue: return .note(bg: (0.79, 0.90, 1.00), accent: (0.12, 0.38, 0.70))
        case .green: return .note(bg: (0.80, 0.95, 0.80), accent: (0.16, 0.50, 0.22))
        case .purple: return .note(bg: (0.89, 0.85, 1.00), accent: (0.40, 0.28, 0.70))
        }
    }
}

/// Every color the views use. Views read it from the environment (`\.palette`).
struct Palette {
    var background: Color
    var usesMaterial: Bool          // translucent native sidebar background
    var scheme: ColorScheme?        // nil = follow the system
    var accent: Color
    var onAccent: Color             // text on a filled accent shape
    var text: Color
    var secondary: Color
    var tertiary: Color
    var faint: Color                // chips, subtle fills
    var card: Color
    var cardHover: Color
    var input: Color
    var divider: Color

    static func note(bg: (Double, Double, Double), accent a: (Double, Double, Double)) -> Palette {
        let accent = Color(red: a.0, green: a.1, blue: a.2)
        return Palette(
            background: Color(red: bg.0, green: bg.1, blue: bg.2), usesMaterial: false, scheme: .light,
            accent: accent, onAccent: .white,
            text: .black.opacity(0.85), secondary: .black.opacity(0.55), tertiary: .black.opacity(0.38),
            faint: .black.opacity(0.06), card: .white.opacity(0.45), cardHover: .white.opacity(0.65),
            input: .black.opacity(0.04), divider: accent.opacity(0.15)
        )
    }

    static let system = Palette(
        background: .clear, usesMaterial: true, scheme: nil,
        accent: .accentColor, onAccent: .white,
        text: .primary, secondary: .secondary, tertiary: Color(nsColor: .tertiaryLabelColor),
        faint: .primary.opacity(0.07), card: .primary.opacity(0.045), cardHover: .primary.opacity(0.08),
        input: .primary.opacity(0.05), divider: .primary.opacity(0.1)
    )

    static let graphite = Palette(
        background: Color(red: 0.118, green: 0.125, blue: 0.141), usesMaterial: false, scheme: .dark,
        accent: Color(red: 0.42, green: 0.66, blue: 1.0), onAccent: Color(red: 0.06, green: 0.08, blue: 0.12),
        text: .white.opacity(0.92), secondary: .white.opacity(0.6), tertiary: .white.opacity(0.38),
        faint: .white.opacity(0.08), card: .white.opacity(0.05), cardHover: .white.opacity(0.085),
        input: .white.opacity(0.05), divider: .white.opacity(0.08)
    )
}

private struct PaletteKey: EnvironmentKey {
    static let defaultValue: Palette = AppTheme.yellow.palette
}

extension EnvironmentValues {
    var palette: Palette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}

struct ThemeBackground: View {
    let palette: Palette

    var body: some View {
        if palette.usesMaterial {
            VisualEffectBackground()
        } else {
            palette.background
        }
    }
}

struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .sidebar
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
