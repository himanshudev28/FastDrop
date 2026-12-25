import SwiftUI

/// The bottom of the window as one surface: what's on the clipboard, then the files waiting to be sent.
struct Dock: View {
    let dropTargeted: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            ClipboardRow()
            BottomTray(dropTargeted: dropTargeted)
        }
        .card(highlight: dropTargeted ? Palette.violet : nil)
        .scaleEffect(dropTargeted && !reduceMotion ? 1.01 : 1)
        .animation(Motion.bouncy(reduceMotion), value: dropTargeted)
    }
}
