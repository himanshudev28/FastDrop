import AppKit
import FastDropCore
import SwiftUI

/// What's on the clipboard, one line, one button.
struct ClipboardRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var activeState

    private var snapshot: ClipboardSnapshot { model.clipboard.snapshot }
    private var action: ClipboardAction {
        .resolve(snapshot, devices: model.devices, selected: model.selectedIDs, recent: model.recentPeerIDs,
                 isBusy: model.isBusy)
    }
    private var active: Bool { activeState != .inactive }

    var body: some View {
        let action = self.action
        // The stack is always there, so the watch below runs even while there is nothing to show.
        VStack(spacing: 0) {
            if action != .hidden {
                VStack(spacing: 0) {
                    row(action)
                    Divider().padding(.horizontal, 16)
                }
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(Motion.pop(reduceMotion), value: action == .hidden)
        // Polled only while the window is active: a screenshot to the clipboard never deactivates the app.
        .task(id: active) {
            guard active else { return }
            while !Task.isCancelled {
                model.clipboard.refresh()
                try? await Task.sleep(for: .seconds(1), tolerance: .seconds(0.5))
            }
        }
    }

    private func row(_ action: ClipboardAction) -> some View {
        HStack(spacing: 12) {
            icon.frame(width: 32, height: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(TypeScale.body).lineLimit(1).truncationMode(.tail)
                Text(caption(action)).font(TypeScale.meta).foregroundStyle(.secondary).lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            button(action).controlSize(.regular).fixedSize()
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Clipboard")
    }

    @ViewBuilder private var icon: some View {
        switch snapshot.content {
        case .files(let urls):
            if let first = urls.first { Image(nsImage: FileIcon.image(for: first)).resizable() }
        case .image(let thumb, _):
            if let thumb {
                Image(nsImage: thumb).resizable().scaledToFill()
                    .frame(width: 32, height: 32)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            } else { symbol("photo") }
        case .text(_, let isLink): symbol(isLink ? "link" : "text.alignleft")
        case .concealed: symbol("lock.fill")
        case .unread, .empty: symbol("doc.on.clipboard")
        }
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(.secondary)
            .frame(width: 32, height: 32)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Surface.inset))
    }

    private var title: String {
        switch snapshot.content {
        case .empty: return ""
        case .files(let urls): return "\(urls.count) file\(urls.count == 1 ? "" : "s") copied"
        case .text: return snapshot.preview.isEmpty ? "Blank text" : snapshot.preview
        case .image: return "Image copied"
        case .concealed: return "Hidden content"
        case .unread(.files): return "Files copied"
        case .unread(.text): return "Text copied"
        case .unread(.image): return "Image copied"
        }
    }

    private func caption(_ action: ClipboardAction) -> String {
        if case let .disabled(_, reason?) = action { return reason }
        switch snapshot.content {
        case .text(_, let isLink): return isLink ? "Link on your clipboard" : "Text on your clipboard"
        case .files(let urls): return urls.map(\.lastPathComponent).prefix(3).joined(separator: ", ")
        default: return "On your clipboard"
        }
    }

    @ViewBuilder private func button(_ action: ClipboardAction) -> some View {
        let shot = snapshot
        switch action {
        case .hidden: EmptyView()
        case .show:
            Button("Show") { model.clipboard.reveal() }
                .quietButton()
                .accessibilityHint("Reads the clipboard")
        case .addToTray:
            Button("Add", systemImage: "plus") { model.addCopied(shot) }
                .quietButton()
                .accessibilityLabel("Add copied items to the tray")
        case .send(let peer):
            Button("Send", systemImage: "paperplane.fill") { model.sendCopiedText(shot, to: [peer]) }
                .primaryButton()
                .help("Send to \(peer.name)")
                .accessibilityLabel("Send copied text to \(peer.name)")
        case .sendSelected(let peers):
            Button("Send to \(peers.count) device\(peers.count == 1 ? "" : "s")", systemImage: "paperplane.fill") {
                model.sendCopiedText(shot, to: peers, asBatch: true)
            }
            .primaryButton()
        case .choose(let peers):
            Menu {
                ForEach(peers) { peer in
                    Button(peer.name) { model.sendCopiedText(shot, to: [peer]) }
                }
            } label: {
                // Drawn here: a system menu can't take the button's fill.
                HStack(spacing: 6) {
                    Label("Send", systemImage: "paperplane.fill")
                    Image(systemName: "chevron.down").font(.caption2.weight(.bold))
                }
                .modifier(ActionChrome(prominent: true))
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .accessibilityLabel("Send copied text")
        case .disabled(let title, _):
            Button(title) {}
                .quietButton()
                .disabled(true)
        }
    }
}
