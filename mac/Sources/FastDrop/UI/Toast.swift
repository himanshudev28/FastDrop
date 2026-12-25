import SwiftUI

/// The pills that drop in from the top of the window.
struct ToastView: View {
    let toast: Toast
    @Environment(AppModel.self) private var model

    private var symbol: (String, Color) {
        switch toast.kind {
        case .info: return ("info.circle.fill", .secondary)
        case .success: return ("checkmark.circle.fill", Palette.success)
        case .error: return ("exclamationmark.triangle.fill", Palette.danger)
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol.0).foregroundStyle(symbol.1).font(.body)
            Text(toast.text).font(TypeScale.body).lineLimit(2)
            Button { model.dismissToast() } label: {
                Image(systemName: "xmark").font(TypeScale.meta.weight(.semibold)).foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .surface(Capsule(), elevation: .floating, thick: true)
        .frame(maxWidth: 520)
        .accessibilityElement(children: .combine)
    }
}

/// Shown while the Mac switches its Wi‑Fi to a phone's direct link.
struct JoiningPill: View {
    let ssid: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "wifi")
                .symbolEffect(.variableColor.iterative, isActive: !reduceMotion)
                .foregroundStyle(Palette.recvA)
            Text("Joining “\(ssid)”…").font(TypeScale.body.weight(.medium))
            ProgressView().controlSize(.small)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .surface(Capsule(), elevation: .floating, thick: true)
        .accessibilityElement(children: .combine)
    }
}
