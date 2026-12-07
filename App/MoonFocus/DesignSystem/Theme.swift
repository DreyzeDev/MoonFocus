import SwiftUI
import MoonCore

/// MoonFocus design tokens. Every screen pulls colours, type, spacing and motion from here.
/// Surfaces follow the selected `AppTheme`; reading them in a view body re-renders it when the theme changes.
enum Theme {
    private static var current: AppTheme { ThemeStore.shared.current }

    static var background: Color { current.surfaceColor(\.background) }
    static var surface: Color { current.surfaceColor(\.surface) }
    static var surfaceRaised: Color { current.surfaceColor(\.raised) }

    // Text follows the colour scheme, so the always-dark player stays white even in the light theme.
    static let separator = adaptive(dark: .white.withAlphaComponent(0.08), light: .black.withAlphaComponent(0.10))
    static let textPrimary = adaptive(dark: .white, light: UIColor(hex: 0x16161C))
    static let textSecondary = adaptive(dark: .white.withAlphaComponent(0.64), light: .black.withAlphaComponent(0.64))
    static let textTertiary = adaptive(dark: .white.withAlphaComponent(0.48), light: .black.withAlphaComponent(0.55))
    /// Text and symbols drawn on top of the accent colour.
    static let onAccent = adaptive(dark: .black, light: .white)
    /// Shade under the pre-iOS 26 material, so floating controls stay legible.
    static let glassShade = adaptive(dark: .black.withAlphaComponent(0.22), light: .white.withAlphaComponent(0.35))

    static func adaptive(dark: UIColor, light: UIColor) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .light ? light : dark })
    }
}

enum AppTheme: String, CaseIterable, Identifiable, Codable {
    case moon, ocean, plum, forest, ember, paper

    struct Surfaces { let background, surface, raised, glow: UInt32 }

    var id: String { rawValue }
    var name: String {
        switch self {
        case .moon: return "Moon"
        case .ocean: return "Ocean"
        case .plum: return "Plum"
        case .forest: return "Forest"
        case .ember: return "Ember"
        case .paper: return "Paper"
        }
    }
    var isLight: Bool { self == .paper }
    var colorScheme: ColorScheme { isLight ? .light : .dark }

    var surfaces: Surfaces {
        switch self {
        case .moon: return Surfaces(background: 0x040406, surface: 0x161616, raised: 0x202020, glow: 0x383838)
        case .ocean: return Surfaces(background: 0x04101F, surface: 0x0C1D33, raised: 0x142A47, glow: 0x1F6FB2)
        case .plum: return Surfaces(background: 0x12071C, surface: 0x211033, raised: 0x301A48, glow: 0x7B3FBF)
        case .forest: return Surfaces(background: 0x04130D, surface: 0x0D2318, raised: 0x153324, glow: 0x1F8A5B)
        case .ember: return Surfaces(background: 0x170906, surface: 0x2A140E, raised: 0x3B1E15, glow: 0xC2502A)
        case .paper: return Surfaces(background: 0xF6F4EF, surface: 0xFFFFFF, raised: 0xEAE6DD, glow: 0x6F86D6)
        }
    }

    var glow: Color { Color(uiColor: UIColor(hex: surfaces.glow)) }

    /// A light theme still resolves to the Moon surfaces inside the always-dark player.
    func surfaceColor(_ key: KeyPath<Surfaces, UInt32>) -> Color {
        let own = UIColor(hex: surfaces[keyPath: key])
        guard isLight else { return Color(uiColor: own) }
        return Theme.adaptive(dark: UIColor(hex: AppTheme.moon.surfaces[keyPath: key]), light: own)
    }
}

@Observable
final class ThemeStore {
    static let shared = ThemeStore()
    var current: AppTheme = .moon
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

enum Spacing {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
    /// Horizontal page margin.
    static let page: CGFloat = 20
}

enum Radius {
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 18
    static let xl: CGFloat = 28
}

enum AppFont {
    static let largeTitle = Font.system(.largeTitle, design: .default, weight: .bold)
    static let title = Font.system(.title2, design: .default, weight: .bold)
    static let headline = Font.system(.headline, design: .default, weight: .semibold)
    static let body = Font.system(.body)
    static let subhead = Font.system(.subheadline)
    static let caption = Font.system(.caption)
    static let caption2Medium = Font.system(.caption2, design: .default, weight: .medium)
    static let mono = Font.system(.caption, design: .monospaced).monospacedDigit()
}

enum Motion {
    static let spring = Animation.spring(response: 0.45, dampingFraction: 0.86)
    static let snappy = Animation.spring(response: 0.3, dampingFraction: 0.8)
    static let expand = Animation.spring(response: 0.52, dampingFraction: 0.88)
    static let fade = Animation.easeInOut(duration: 0.25)

    /// Returns `nil` (no animation) when Reduce Motion is on.
    static func respecting(_ reduce: Bool, _ animation: Animation) -> Animation? { reduce ? nil : animation }
}

enum AccentTheme: String, CaseIterable, Identifiable, Codable {
    case moon, ember, mint, rose
    var id: String { rawValue }
    var name: String { rawValue.capitalized }
    /// Pastel on dark themes, a deeper shade of the same hue on the light one so it stays readable.
    var color: Color {
        switch self {
        case .moon: return Theme.adaptive(dark: UIColor(hex: 0x9EB5FF), light: UIColor(hex: 0x3550C8))
        case .ember: return Theme.adaptive(dark: UIColor(hex: 0xFF855C), light: UIColor(hex: 0xB5431A))
        case .mint: return Theme.adaptive(dark: UIColor(hex: 0x5CE6C7), light: UIColor(hex: 0x0A7A63))
        case .rose: return Theme.adaptive(dark: UIColor(hex: 0xFF6B99), light: UIColor(hex: 0xB8245A))
        }
    }
}

enum AppTab: String, CaseIterable, Identifiable {
    case home, explore, search, library, profile
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var symbol: String {
        switch self {
        case .home: return "house"
        case .explore: return "safari"
        case .search: return "magnifyingglass"
        case .library: return "books.vertical"
        case .profile: return "person.crop.circle"
        }
    }
    var selectedSymbol: String {
        switch self {
        case .home: return "house.fill"
        case .explore: return "safari.fill"
        case .search: return "magnifyingglass"
        case .library: return "books.vertical.fill"
        case .profile: return "person.crop.circle.fill"
        }
    }
}

enum Haptics {
    static var enabled = true
    @MainActor static func tap() { guard enabled else { return }; UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    @MainActor static func medium() { guard enabled else { return }; UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    @MainActor static func selection() { guard enabled else { return }; UISelectionFeedbackGenerator().selectionChanged() }
    @MainActor static func success() { guard enabled else { return }; UINotificationFeedbackGenerator().notificationOccurred(.success) }
}

enum Format {
    static func time(_ t: TimeInterval) -> String {
        guard t.isFinite, t >= 0 else { return "0:00" }
        let s = Int(t.rounded(.down))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
    static func longDuration(_ t: TimeInterval) -> String {
        let mins = Int(t / 60)
        if mins >= 60 { return "\(mins / 60) hr \(mins % 60) min" }
        return "\(t > 0 ? max(mins, 1) : 0) min"
    }
    static func compact(_ n: Int) -> String {
        n.formatted(.number.notation(.compactName))
    }
    static func greeting(_ date: Date = Date()) -> String {
        switch Calendar.current.component(.hour, from: date) {
        case 5..<12: return "Good morning"
        case 12..<18: return "Good afternoon"
        case 18..<23: return "Good evening"
        default: return "Late night listening"
        }
    }
}
