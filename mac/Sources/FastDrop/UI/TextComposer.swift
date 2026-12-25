import AppKit
import FastDropCore
import SwiftUI

/// "Send Text": a message or link, or the clipboard, to one device.
struct TextComposer: View {
    let target: TextTarget
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var peerID = ""
    /// Some of the text came from a clipboard marked private, so History must not keep it.
    @State private var secret = false
    @FocusState private var focused: Bool

    private var capable: [Peer] { model.devices.filter { $0.v >= 2 } }
    private var peer: Peer? { capable.first { $0.id == peerID } }
    private var count: Int { text.unicodeScalars.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Send text or a link").font(.headline)
            if capable.isEmpty {
                if model.devices.isEmpty {
                    Label("Waiting for a device", systemImage: "dot.radiowaves.left.and.right")
                        .font(.callout).foregroundStyle(.secondary)
                } else {
                    Text("No nearby device supports text yet. Update FastDrop on the other device to 2.1 or newer.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            } else {
                Picker("To", selection: $peerID) {
                    ForEach(capable) { Text($0.name).tag($0.id) }
                }
            }
            TextEditor(text: $text)
                .font(.body)
                .focused($focused)
                .frame(minHeight: 120)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(RoundedRectangle(cornerRadius: Surface.innerRadius, style: .continuous).fill(Surface.inset))
                .accessibilityLabel("Text to send")
            HStack {
                Button {
                    let pasteboard = model.clipboard.pasteboard
                    text = ClipboardReader.reading { pasteboard.string(forType: .string) } ?? text
                } label: {
                    Label("Paste Clipboard", systemImage: "doc.on.clipboard")
                }
                Text("\(count.formatted()) / \(Spec.maxText.formatted())")
                    .font(.caption).monospacedDigit()
                    .foregroundStyle(count > Spec.maxText ? Palette.danger : .secondary)
                Spacer()
                if model.isBusy {
                    Text("A transfer is running").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Send") {
                    notePrivateText()
                    // The sheet and the typed text stay unless the send really started.
                    if let p = peer, model.sendText(text, to: p, sensitive: secret) { dismiss() }
                }
                .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                .disabled(peer == nil || text.isEmpty || count > Spec.maxText || model.isBusy)
            }
        }
        .padding(20)
        .frame(width: 420)
        .onAppear {
            text = target.initial
            peerID = target.peer.flatMap { p in capable.contains { $0.id == p.id } ? p.id : nil } ?? preferredID
            focused = true
        }
        // Noticed as it is pasted: a password manager may clear the clipboard before Send is clicked.
        .onChange(of: text) { notePrivateText() }
        // A device that shows up (or leaves) while the sheet is open.
        .onChange(of: capable.map(\.id)) { _, ids in
            if !ids.contains(peerID) { peerID = preferredID }
        }
    }

    private func notePrivateText() {
        if !secret, let hidden = ClipboardReader.privateText(in: model.clipboard.pasteboard), text.contains(hidden) {
            secret = true
        }
    }

    /// The device used last, if it can take text.
    private var preferredID: String {
        ClipboardAction.ordered(capable, recent: model.recentPeerIDs).first?.id ?? ""
    }
}
