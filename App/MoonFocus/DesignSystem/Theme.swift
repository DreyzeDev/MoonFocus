import SwiftUI
import MoonCore

/// MoonFocus design tokens. Every screen pulls colours, type, spacing and motion from here.
enum Theme {
    // Surfaces: near-black base with graphite layers.
    static let background = Color(red: 0.016, green: 0.016, blue: 0.024)
    static let surface = Color(white: 0.085)
    static let surfaceRaised = Color(white: 0.125)
    static let separator = Color.white.opacity(0.08)

    // Text. Secondary/tertiary keep >= 4.5:1 contrast on `background`.
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.64)
    static let textTertiary = Color.white.opacity(0.48)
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
    var color: Color {
        switch self {
        case .moon: return Color(red: 0.62, green: 0.71, blue: 1.0)
        case .ember: return Color(red: 1.0, green: 0.52, blue: 0.36)
        case .mint: return Color(red: 0.36, green: 0.9, blue: 0.78)
        case .rose: return Color(red: 1.0, green: 0.42, blue: 0.6)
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
