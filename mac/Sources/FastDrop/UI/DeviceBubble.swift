import AppKit
import FastDropCore
import SwiftUI

/// One nearby device: click to send, drop files on it, or ⌘-click to tick several.
struct DeviceBubble: View {
    let peer: Peer
    let scale: CGFloat
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var hovering = false
    @State private var targeted = false

    private var isLive: Bool { model.live?.peerID == peer.id && model.live?.state == .running }
    private var selected: Bool { model.selectedIDs.contains(peer.id) }
    private var isPending: Bool { model.pending?.peer.id == peer.id }
    private var kind: String { DeviceGlyph.label(forType: peer.type) }

    var body: some View {
        Button(action: activate) {
            VStack(spacing: 6) {
                avatar
                VStack(spacing: 2) {
                    Text(targeted ? "Drop to send" : peer.name)
                        .font(TypeScale.body.weight(.semibold)).lineLimit(1).truncationMode(.tail)
                    Text(kind).font(TypeScale.meta).foregroundStyle(.secondary)
                }
            }
            .frame(width: RadarLayout.bubble - 4)
            .frame(width: RadarLayout.bubble, height: RadarLayout.bubble)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .scaleEffect(targeted ? 1.12 : (hovering ? 1.04 : 1))
        .animation(Motion.snappy(reduceMotion), value: hovering)
        .animation(Motion.bouncy(reduceMotion), value: targeted)
        .onHover { hovering = $0 }
        .dropDestination(for: URL.self) { urls, _ in
            return model.send(to: peer, urls: urls)
        } isTargeted: { targeted = $0 }
        .contextMenu {
            Button("Send Files…") { model.chooseFiles(thenSendTo: peer) }
            Button("Send Text…") { model.composeText(for: peer) }.disabled(peer.v < 2)
            Button("Send Clipboard") { model.sendClipboard(to: peer) }
            Divider()
            Button(selected ? "Deselect" : "Select for Sending to Several") { model.toggleSelected(peer) }
            Button("Copy IP Address (\(peer.ip))") { model.copyIP(peer) }
            if peer.manual { Button("Forget Device") { model.forget(peer) } }
        }
        .help("Send to \(peer.name) · \(peer.ip)")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Send to \(peer.name)")
        .accessibilityValue(selected ? "\(kind), \(peer.ip), selected" : "\(kind), \(peer.ip)")
        .accessibilityHint("Drop files here or click to choose files")
        .accessibilityAddTraits(.isButton)
        // The combined element above replaces the button, so its action has to be named again.
        .accessibilityAction { activate() }
        .scaleEffect(scale)
        .frame(width: RadarLayout.bubble * scale, height: RadarLayout.bubble * scale)
    }

    /// With devices ticked (or ⌘-click) a click selects; otherwise it sends.
    private func activate() {
        if !model.selectedIDs.isEmpty || NSEvent.modifierFlags.contains(.command) { model.toggleSelected(peer) }
        else { model.tap(peer) }
    }

    private var avatar: some View {
        ZStack {
            Circle()
                .fill(Surface.card)
                .shadow(color: .black.opacity(scheme == .dark ? 0.3 : 0.08), radius: 1.5, y: 1)
                .shadow(color: Palette.violet.opacity(hovering || targeted ? 0.45 : 0.24),
                        radius: hovering || targeted ? 18 : 13, y: 6)
            Circle().strokeBorder(Surface.hairline(scheme), lineWidth: 1)
            Circle().fill(Palette.avatar).padding(7)
            Image(systemName: DeviceGlyph.symbol(forType: peer.type))
                .font(.system(size: 28, weight: .medium)).foregroundStyle(.white)
            // Hover and drop ring.
            Circle().stroke(Palette.violet, lineWidth: targeted ? 3 : 2)
                .padding(-3)
                .opacity(hovering || targeted || selected ? 1 : 0)
            if selected {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title2).symbolRenderingMode(.palette).foregroundStyle(.white, Palette.blue)
                    .offset(x: 29, y: -29)
                    .transition(.scale.combined(with: .opacity))
            }
            if isLive, let live = model.live {
                Circle().trim(from: 0, to: live.fraction)
                    .stroke(Palette.sendA, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90)).padding(-5)
                    .animation(Motion.gentle(reduceMotion), value: live.fraction)
            } else if isPending {
                PendingRing(reduceMotion: reduceMotion)
            }
        }
        .frame(width: 80, height: 80)
    }
}

private struct PendingRing: View {
    let reduceMotion: Bool

    var body: some View {
        if reduceMotion {
            Circle().stroke(Palette.sendA, style: StrokeStyle(lineWidth: 3, dash: [4, 5])).padding(-5)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                Circle().trim(from: 0, to: 0.3)
                    .stroke(Palette.sendA, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(t.truncatingRemainder(dividingBy: 1) * 360))
                    .padding(-5)
            }
        }
    }
}
