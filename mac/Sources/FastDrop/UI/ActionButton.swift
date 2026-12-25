import SwiftUI

/// The app's one button shape, filled (primary) or tinted grey (secondary). Sized by `controlSize`.
struct ActionButtonStyle: ButtonStyle {
    let prominent: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(ActionChrome(prominent: prominent, pressed: configuration.isPressed))
    }
}

/// The look on its own, for a `Menu` label that has to match a button.
struct ActionChrome: ViewModifier {
    let prominent: Bool
    var pressed = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.controlActiveState) private var activeState
    @Environment(\.controlSize) private var controlSize
    @State private var hovering = false

    /// Like the system's: colour only in the active window, and never on a disabled button.
    private var filled: Bool { prominent && isEnabled && activeState != .inactive }

    private var metrics: (height: CGFloat, padding: CGFloat, font: Font) {
        switch controlSize {
        case .mini, .small: return (24, 10, .callout)
        case .large, .extraLarge: return (36, 18, .body.weight(.semibold))
        default: return (30, 14, .callout.weight(.semibold))
        }
    }

    func body(content: Content) -> some View {
        let m = metrics
        let shape = RoundedRectangle(cornerRadius: Surface.buttonRadius, style: .continuous)
        content
            .font(m.font)
            .lineLimit(1)
            .foregroundStyle(filled ? AnyShapeStyle(Color.white)
                             : AnyShapeStyle(isEnabled ? HierarchicalShapeStyle.primary : .tertiary))
            .padding(.horizontal, m.padding)
            .frame(height: m.height)
            .background {
                if filled {
                    shape.fill(LinearGradient(colors: [Color(hex: 0x8155F4), Color(hex: 0x6541E0)],
                                              startPoint: .top, endPoint: .bottom))
                        .shadow(color: Color(hex: 0x6541E0, opacity: 0.35), radius: 5, y: 2)
                } else {
                    shape.fill(Color.primary.opacity(!isEnabled ? 0.04 : prominent ? 0.11 : 0.065))
                }
            }
            .overlay {
                shape.fill((filled ? Color.black : Color.primary).opacity(pressed ? 0.14 : 0))
                shape.fill(Color.white.opacity(hovering && filled && !pressed ? 0.08 : 0))
                shape.fill(Color.primary.opacity(hovering && !filled && isEnabled && !pressed ? 0.035 : 0))
            }
            .contentShape(shape)
            .onHover { hovering = $0 }
    }
}
