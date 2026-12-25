import FastDropCore
import SwiftUI

/// The stage: nearby devices above, This Mac at the bottom with calm radar rings around it.
struct RadarStage: View {
    let mood: Mood
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Idle radar motion pauses while the window is in the background (keeps CPU near zero),
    /// but keeps running during a transfer, where it shows activity.
    @Environment(\.controlActiveState) private var activeState
    private var animation: StageMotion {
        StageMotion(reduceMotion: reduceMotion, windowActive: activeState != .inactive, busy: model.isBusy,
                    scanning: model.scanning, searching: model.devices.isEmpty)
    }

    var body: some View {
        GeometryReader { geo in
            stage(size: geo.size)
        }
    }

    private func stage(size: CGSize) -> some View {
        let devices = model.devices
        let layout = RadarLayout.layout(count: devices.count, in: size)
        let mac = RadarLayout.macCenter(in: size)

        return ZStack(alignment: .top) {
            if layout.scrolls {
                grid(devices, scale: layout.scale)
                    .frame(height: max(0, size.height - RadarLayout.reserved))
            } else {
                ZStack {
                    ForEach(Array(zip(devices, layout.positions)), id: \.0.id) { peer, p in
                        // .position makes the row fill the stage, so anchor the pop-in scale at the bubble itself.
                        let anchor = UnitPoint(x: p.x / max(size.width, 1), y: p.y / max(size.height, 1))
                        DeviceBubble(peer: peer, scale: layout.scale)
                            .position(p)
                            .transition(reduceMotion ? .opacity : .scale(scale: 0.3, anchor: anchor).combined(with: .opacity))
                    }
                }
            }
            if devices.isEmpty {
                emptyState
                    .anchorPreference(key: EmptyHelpBounds.self, value: .bounds) { $0 }
                    .frame(width: size.width, height: max(0, size.height - RadarLayout.reserved))
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.95).combined(with: .opacity))
            }
            thisMac.position(mac)
        }
        .frame(width: size.width, height: size.height)
        // The rings sit behind everything, faded out under the empty-state help and towards the dock.
        .backgroundPreferenceValue(EmptyHelpBounds.self) { help in
            GeometryReader { proxy in
                rings(origin: CGPoint(x: mac.x, y: mac.y - 17))
                    .mask { ringMask(hole: devices.isEmpty ? help.map { proxy[$0] } : nil) }
                    .mask {
                        LinearGradient(stops: [.init(color: .black, location: 0),
                                               .init(color: .black, location: max(0, (mac.y - 70) / max(size.height, 1))),
                                               .init(color: .clear, location: 1)],
                                       startPoint: .top, endPoint: .bottom)
                    }
            }
        }
        .animation(Motion.gentle(reduceMotion), value: model.devices.map(\.id))
        .animation(Motion.pop(reduceMotion), value: model.devices.isEmpty)
    }

    private func grid(_ devices: [Peer], scale: CGFloat) -> some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
                ForEach(devices) { DeviceBubble(peer: $0, scale: scale) }
            }
            .padding(12)
        }
    }

    // MARK: Rings

    private func rings(origin c: CGPoint) -> some View {
        let colors = mood.colors
        let scanning = model.scanning
        // Waves mean "something is happening"; with devices listed and nothing going on, the stage is still.
        let pulsing = animation.rings
        let sweeping = animation.rings && scanning
        return TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !pulsing)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            Canvas { gc, size in
                let ry = max(c.y * 0.9, 1)
                let rx = min(size.width * 0.46, ry * 1.5)
                func ellipse(_ f: CGFloat) -> Path {
                    Path(ellipseIn: CGRect(x: c.x - rx * f, y: c.y - ry * f, width: rx * 2 * f, height: ry * 2 * f))
                }
                for f in [0.56, 1.0] as [CGFloat] {
                    gc.stroke(ellipse(f), with: .color(colors[0].opacity(0.16)), lineWidth: 1)
                }
                if pulsing {
                    for k in 0..<3 {
                        let p = (t / 3 + Double(k) / 3).truncatingRemainder(dividingBy: 1)
                        gc.stroke(ellipse(0.15 + p * 0.95),
                                  with: .color(colors[colors.count > 1 ? k % 2 : 0].opacity(0.28 * (1 - p))),
                                  lineWidth: 1.5)
                    }
                }
                guard sweeping else { return }
                var wedge = Path()
                wedge.move(to: c)
                wedge.addArc(center: c, radius: max(rx, ry) * 1.1, startAngle: .degrees(-50), endAngle: .degrees(0),
                             clockwise: false)
                wedge.closeSubpath()
                var sweep = gc
                sweep.translateBy(x: c.x, y: c.y)
                sweep.scaleBy(x: 1, y: ry / max(rx, 1))
                sweep.rotate(by: .degrees(t / 6 * 360))
                sweep.translateBy(x: -c.x, y: -c.y)
                sweep.fill(wedge, with: .conicGradient(
                    Gradient(colors: [colors[0].opacity(0), colors[0].opacity(0.22)]),
                    center: c, angle: .degrees(-50)))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Opaque everywhere except a soft-edged hole over `hole`.
    private func ringMask(hole: CGRect?) -> some View {
        ZStack {
            Rectangle()
            if let hole {
                let area = hole.insetBy(dx: -70, dy: -30)
                EllipticalGradient(stops: [.init(color: .black, location: 0.68), .init(color: .black.opacity(0), location: 1)])
                    .frame(width: area.width, height: area.height)
                    .position(x: area.midX, y: area.midY)
                    .blendMode(.destinationOut)
            }
        }
        .compositingGroup()
    }

    // MARK: This Mac

    private var thisMac: some View {
        Button { model.sheet = .qr } label: {
            VStack(spacing: 3) {
                MacMarker(mood: mood, breathe: animation.breathing)
                Text(model.deviceName).font(TypeScale.body.weight(.semibold)).lineLimit(1)
                Text(model.lanIPs.isEmpty ? "Not on a network" : "This Mac")
                    .font(TypeScale.meta).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(width: RadarLayout.macSize.width)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(model.lanIPs.first.map { "\($0) · Show my QR code" } ?? "Show my QR code")
        .accessibilityLabel("This Mac, \(model.deviceName)")
        .accessibilityValue(model.lanIPs.first ?? "Not on a network")
        .accessibilityHint("Shows your QR code")
        .frame(width: RadarLayout.macSize.width, height: RadarLayout.macSize.height)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Text("Looking for devices").font(TypeScale.title)
            Text("Open FastDrop on your phone or TV on the same Wi‑Fi.")
                .font(TypeScale.body).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Show QR Code") { model.sheet = .qr }
                .primaryButton()
                .controlSize(.large)
                .padding(.top, 4)
            HStack(spacing: 18) {
                Button("Scan Network") { model.scanNetwork() }.disabled(model.scanning)
                Button("Add by IP") { model.sheet = .addDevice }
            }
            .buttonStyle(.link)
        }
    }
}

/// Where the empty-state block is, so the rings can fade out behind it.
private struct EmptyHelpBounds: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

/// When the stage may move: only while the Mac is searching, scanning or transferring. Otherwise it is
/// still, so an open window costs no CPU.
struct StageMotion: Equatable {
    var reduceMotion = false
    var windowActive = true
    var busy = false
    var scanning = false
    /// No devices yet.
    var searching = false

    private var allowed: Bool { !reduceMotion && (windowActive || busy) }
    var rings: Bool { allowed && (busy || scanning || searching) }
    /// This Mac's marker; during a transfer the progress carries the motion instead.
    var breathing: Bool { allowed && !busy && (scanning || searching) }
}

/// This Mac, quieter than the devices around it: a ring, not a filled disc.
///
/// Breathing is computed from the clock, not a `repeatForever` animation: a repeating animation
/// started in onAppear also captures the view's first layout move and swings the marker between the
/// window corner and its real position forever.
private struct MacMarker: View {
    let mood: Mood
    let breathe: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: !breathe)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let s = breathe ? 1 + 0.02 * (1 + sin(t * 2 * .pi / 4.8)) : 1
            ZStack {
                Circle().fill(Surface.card)
                    .shadow(color: mood.colors[0].opacity(0.22), radius: 9, y: 3)
                Circle().strokeBorder(mood.colors[0].opacity(0.75), lineWidth: 1.5)
                Image(systemName: "laptopcomputer")
                    .font(.system(size: 21, weight: .medium))
                    .foregroundStyle(mood.colors[0])
            }
            .frame(width: 52, height: 52)
            .scaleEffect(s)
        }
        .frame(width: 56, height: 56)
    }
}
