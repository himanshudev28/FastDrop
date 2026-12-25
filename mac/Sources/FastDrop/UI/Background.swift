import SwiftUI

/// Window backdrop: a cool base with two soft, still glows in the mood's colours.
struct AmbientBackground: View {
    let mood: Mood
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            Surface.window
            if !reduceTransparency {
                GeometryReader { geo in
                    let radius = max(geo.size.width, geo.size.height) * 0.6
                    let strength = scheme == .dark ? 0.17 : 0.13
                    glow(mood.colors[0], strength, radius: radius)
                        .position(x: geo.size.width * 0.42, y: geo.size.height * 0.26)
                    glow(mood.colors[1], strength * 0.85, radius: radius * 0.8)
                        .position(x: geo.size.width * 0.82, y: geo.size.height * 0.62)
                }
                .transition(.opacity)
            }
        }
        .animation(Motion.gentle(reduceMotion), value: mood)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private func glow(_ color: Color, _ opacity: Double, radius: CGFloat) -> some View {
        Circle()
            .fill(RadialGradient(colors: [color.opacity(opacity), color.opacity(0)],
                                 center: .center, startRadius: 0, endRadius: radius))
            .frame(width: radius * 2, height: radius * 2)
    }
}
