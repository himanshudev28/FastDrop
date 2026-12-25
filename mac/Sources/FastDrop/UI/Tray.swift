import FastDropCore
import SwiftUI

struct BottomTray: View {
    let dropTargeted: Bool
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showAll = false
    private static let collapsedCount = 4

    private var swap: AnyTransition { reduceMotion ? .opacity : .scale(scale: 0.96).combined(with: .opacity) }

    var body: some View {
        ZStack {
            if model.picked.isEmpty {
                hint.transition(swap)
            } else {
                tray.transition(swap)
            }
        }
        .animation(Motion.pop(reduceMotion), value: model.picked.isEmpty)
    }

    // MARK: empty tray

    private var hint: some View {
        HStack(spacing: 16) {
            Image(systemName: dropTargeted ? "square.and.arrow.down.on.square" : "arrow.down.doc")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(dropTargeted ? Palette.violet : .secondary)
                .symbolEffect(.bounce, value: dropTargeted)
                .frame(width: 40)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Drop files or folders here").font(TypeScale.headline)
                Text("then click a device to send").font(TypeScale.body).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Choose Files…") { model.chooseFiles() }
                .quietButton().controlSize(.large)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, minHeight: 84, maxHeight: 84)
        .animation(Motion.bouncy(reduceMotion), value: dropTargeted)
        .accessibilityElement(children: .contain)
    }

    // MARK: tray

    private var tray: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(model.picked.count) item\(model.picked.count == 1 ? "" : "s")").font(TypeScale.headline)
                Text(Fmt.bytes(model.pickedTotal)).font(TypeScale.meta).foregroundStyle(.secondary).monospacedDigit()
            }
            .fixedSize()
            .frame(minWidth: 60, alignment: .leading)

            chips

            VStack(alignment: .trailing, spacing: 8) {
                HStack(spacing: 8) {
                    Button { model.chooseFiles() } label: { Label("Add", systemImage: "plus") }
                    Button("Clear") { model.clearPicked(); model.clearSelection() }
                }
                .quietButton().controlSize(.small)
                footerAction
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 84)
    }

    /// The one next step for what's in the tray.
    @ViewBuilder private var footerAction: some View {
        if !model.selectedIDs.isEmpty {
            sendButton("Send to \(model.selectedIDs.count) device\(model.selectedIDs.count == 1 ? "" : "s")") {
                model.sendToSelected()
            }
        } else if model.devices.count == 1, let peer = model.devices.first {
            sendButton("Send to \(peer.name)") { model.send(to: peer, urls: model.picked.map(\.url)) }
        } else {
            Label(model.devices.isEmpty ? "Waiting for a device…" : "Choose a device above",
                  systemImage: model.devices.isEmpty ? "dot.radiowaves.left.and.right" : "arrow.up")
                .font(TypeScale.meta).foregroundStyle(.secondary)
                .frame(height: 20)
        }
    }

    private func sendButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: "paperplane.fill").lineLimit(1).truncationMode(.tail)
        }
        .primaryButton().controlSize(.regular)
        .frame(maxWidth: 200, alignment: .trailing)
        .fixedSize(horizontal: false, vertical: true)
        .disabled(model.isBusy)
    }

    /// Up to 4 whole items, as many as fit, then "Show all N" / "Show less" (matches the Android Send screen).
    @ViewBuilder private var chips: some View {
        let files = model.picked
        if showAll && files.count > 1 {
            VStack(alignment: .leading, spacing: 4) {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 172), spacing: 10, alignment: .leading)], alignment: .leading, spacing: 10) {
                        ForEach(files) { f in FileChip(file: f).transition(chipTransition) }
                    }
                    .padding(.vertical, 6)
                }
                // Short enough that the stage keeps its room in the smallest window.
                .frame(maxHeight: 140)
                Button("Show less") { withAnimation(Motion.pop(reduceMotion)) { showAll = false } }
                    .buttonStyle(.link).font(.caption)
            }
        } else {
            // The first row that fits wins, so a chip is never cut in half.
            ViewThatFits(in: .horizontal) {
                chipRow(4)
                chipRow(3)
                chipRow(2)
                chipRow(1)
                chipRow(0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var chipTransition: AnyTransition { reduceMotion ? .opacity : .scale(scale: 0.5).combined(with: .opacity) }

    private func chipRow(_ limit: Int) -> some View {
        let files = model.picked
        let shown = min(limit, Self.collapsedCount, files.count)
        return HStack(spacing: 10) {
            ForEach(files.prefix(shown)) { f in FileChip(file: f).transition(chipTransition) }
            if files.count > shown {
                Button("Show all \(files.count)") { withAnimation(Motion.pop(reduceMotion)) { showAll = true } }
                    .quietButton().controlSize(.small)
                    .fixedSize()
            }
        }
        .padding(.vertical, 6)
    }
}
