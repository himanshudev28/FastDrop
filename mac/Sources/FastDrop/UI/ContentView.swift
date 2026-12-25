import FastDropCore
import SwiftUI

/// The single main window: radar of nearby devices, the file tray, and overlays for the
/// running transfer, an incoming offer and toasts.
struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var windowDropTargeted = false

    private var mood: Mood {
        switch model.activeDirectionOutgoing {
        case .some(true): return .sending
        case .some(false): return .receiving
        case .none: return .idle
        }
    }

    var body: some View {
        @Bindable var model = model
        ZStack {
            AmbientBackground(mood: mood)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                RadarStage(mood: mood)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                // The transfer card floats over this spot; hide the tray so it can't peek out or take clicks.
                let cardShown = model.pending != nil || model.live != nil
                Dock(dropTargeted: windowDropTargeted)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)
                    .opacity(cardShown ? 0 : 1)
                    .allowsHitTesting(!cardShown)
                    .accessibilityHidden(cardShown)
            }

            // Running / finished transfer floats above the tray.
            VStack {
                Spacer()
                if model.pending != nil || model.live != nil {
                    TransferCard()
                        .padding(.horizontal, 20)
                        .padding(.bottom, 18)
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
            }

            VStack(spacing: 8) {
                if let ssid = model.joining {
                    JoiningPill(ssid: ssid)
                        .padding(.top, 12)
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                }
                if let toast = model.toast {
                    ToastView(toast: toast)
                        .padding(.top, 12)
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                        .id(toast.id)
                }
                Spacer()
            }

            if let offer = model.offer {
                Color.black.opacity(0.35)
                    .ignoresSafeArea()
                    .transition(.opacity)
                OfferCard(offer: offer)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.86).combined(with: .opacity))
                    .id(offer.id)
                    .zIndex(1)
            }

            ConfettiBurst(trigger: model.celebrations)
                .allowsHitTesting(false)
                .ignoresSafeArea()
        }
        .dropDestination(for: URL.self) { urls, _ in
            model.addFiles(urls)
            return !urls.isEmpty
        } isTargeted: { t in
            withAnimation(Motion.snappy(reduceMotion)) { windowDropTargeted = t }
        }
        .navigationTitle("FastDrop")
        .navigationSubtitle(model.listenError ?? "")
        .toolbar { toolbar }
        .toolbarBackground(.hidden, for: .windowToolbar)
        .inspector(isPresented: $model.showHistory) {
            HistoryView()
                .inspectorColumnWidth(min: 260, ideal: 300, max: 420)
        }
        .sheet(item: $model.sheet) { sheet in
            switch sheet {
            case .qr: QRCodeView()
            case .addDevice: AddDeviceView()
            case .scanner: QRScannerView(onCode: { model.connect(scanned: $0) }, onCancel: { model.sheet = nil })
            case .compose(let target): TextComposer(target: target)
            }
        }
        .background(WindowTracker { model.mainWindow = $0 })
        .debugHooks()
        .onAppear { model.openMainWindow = { [openWindow] in openWindow(id: "main") } }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            // While an offer waits for an answer, nothing else should open on top of it.
            let offerUp = model.offer != nil
            Button { model.chooseFiles() } label: {
                Label("Add Files", systemImage: "plus")
            }
            .help("Add files or folders to send (⌘O)")
            .disabled(offerUp)

            Button { model.composeText() } label: {
                Label("Send Text", systemImage: "text.bubble")
            }
            .help("Send a text or link to a device")
            .disabled(offerUp)

            Menu {
                Button("My QR Code", systemImage: "qrcode") { model.sheet = .qr }
                Button("Scan Phone's QR", systemImage: "qrcode.viewfinder") { model.sheet = .scanner }
                    .disabled(model.joining != nil)
                Button("Add by IP", systemImage: "network") { model.sheet = .addDevice }
                Divider()
                Button("Scan Network", systemImage: "dot.radiowaves.left.and.right") { model.scanNetwork() }
                    .disabled(model.scanning)
            } label: {
                Label("Connect", systemImage: "antenna.radiowaves.left.and.right")
                    .symbolEffect(.pulse, isActive: model.scanning && !reduceMotion)
            }
            .help("Connect a phone or TV")
            .accessibilityLabel("Connect")
            .disabled(offerUp)

            Button { model.showHistory.toggle() } label: {
                Label("History", systemImage: "clock.arrow.circlepath")
            }
            .help("Recent transfers")
        }
    }
}

/// Hands the hosting NSWindow to the model, so it can bring the main window (not Settings) forward.
private struct WindowTracker: NSViewRepresentable {
    let found: (NSWindow?) -> Void
    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        DispatchQueue.main.async { [weak v] in found(v?.window) }
        return v
    }
    func updateNSView(_ v: NSView, context: Context) {
        if v.window != nil { DispatchQueue.main.async { [weak v] in found(v?.window) } }
    }
}
