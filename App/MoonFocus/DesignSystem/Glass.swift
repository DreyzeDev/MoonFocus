import SwiftUI

/// Liquid Glass on iOS 26+, a layered material fallback before that.
/// Glass is reserved for floating chrome (tab bar, mini player, transport controls, chips)
/// so content stays the focus.
struct GlassSurface<S: InsettableShape>: ViewModifier {
    let shape: S
    var tint: Color?
    var interactive: Bool

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            let base: Glass = interactive ? .regular.interactive() : .regular
            content.glassEffect(tint.map { base.tint($0.opacity(0.28)) } ?? base, in: shape)
        } else {
            fallback(content)
        }
        #else
        fallback(content)
        #endif
    }

    private func fallback(_ content: Content) -> some View {
        content
            .background {
                ZStack {
                    shape.fill(.thinMaterial)
                    shape.fill(Color.black.opacity(0.22))
                    if let tint { shape.fill(tint.opacity(0.14)) }
                    shape.fill(LinearGradient(colors: [.white.opacity(0.10), .white.opacity(0.0)], startPoint: .top, endPoint: .bottom))
                }
            }
            .overlay { shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom), lineWidth: 0.6) }
    }
}

/// Groups nearby glass elements so iOS 26 renders them in one shared glass pass (and lets close shapes blend).
/// On earlier systems it is a transparent pass-through.
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat = 8
    @ViewBuilder var content: () -> Content

    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content() }
        } else {
            content()
        }
        #else
        content()
        #endif
    }
}

extension View {
    /// Flat, opaque card surface for content. Glass is reserved for floating controls.
    func cardSurface(radius: CGFloat = Radius.l) -> some View {
        background(Theme.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

extension View {
    func glass<S: InsettableShape>(in shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(GlassSurface(shape: shape, tint: tint, interactive: interactive))
    }
    func glassCapsule(tint: Color? = nil, interactive: Bool = false) -> some View {
        glass(in: Capsule(), tint: tint, interactive: interactive)
    }
}

struct PressableStyle: ButtonStyle {
    var scale: CGFloat = 0.94
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Round glass control used for player transport and toolbars.
struct GlassIconButton: View {
    let systemName: String
    let label: String
    var size: CGFloat = 44
    var tint: Color?
    var isActive = false
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Image(systemName: systemName)
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(isActive ? Color.accentColor : Theme.textPrimary)
                .frame(width: size, height: size)
                .glass(in: Circle(), tint: tint, interactive: true)
                .contentShape(Circle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

struct GlassChip: View {
    let title: String
    var systemImage: String?
    var isSelected = false
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: 6) {
                if let systemImage { Image(systemName: systemImage).font(.caption.weight(.semibold)) }
                Text(title).font(AppFont.subhead.weight(.medium))
            }
            .foregroundStyle(isSelected ? Color.black : Theme.textPrimary)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background { if isSelected { Capsule().fill(Color.accentColor) } }
            .glass(in: Capsule(), tint: nil, interactive: !isSelected)
        }
        .buttonStyle(PressableStyle(scale: 0.96))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var filled = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppFont.headline)
            .lineLimit(1).minimumScaleFactor(0.8)
            .foregroundStyle(filled ? Color.black : Theme.textPrimary)
            .padding(.horizontal, 18).padding(.vertical, 12)
            .background { if filled { Capsule().fill(Color.accentColor) } else { Capsule().fill(Theme.surfaceRaised) } }
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}
