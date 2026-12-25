import AppKit
import SwiftUI

#if DEBUG
/// Environment switches for screenshots and measurements. Debug builds only:
/// `FASTDROP_CONFIG=debug scripts/build-app.sh`, then `open -g -n build/FastDrop.app --env NAME=value`.
///
/// `FASTDROP_FAKE_PEERS=n`, `FASTDROP_FAKE_CLIPBOARD=text|files|image`, `FASTDROP_FAKE_FILES=folder`,
/// `FASTDROP_FAKE_OFFLINE=1`, `FASTDROP_APPEARANCE=dark`, `FASTDROP_APPEARS_ACTIVE=1` (views behave as in
/// the key window), `FASTDROP_BACKGROUND=1` (don't activate on launch), `FASTDROP_WINDOW=WxH`.
enum DebugHooks {
    static func value(_ name: String) -> String? { ProcessInfo.processInfo.environment[name] }
}
#endif

extension View {
    @ViewBuilder func debugHooks() -> some View {
        #if DEBUG
        let size = DebugHooks.value("FASTDROP_WINDOW")?.split(separator: "x").compactMap { Double($0) } ?? []
        let resized = background(WindowSizer(size: size.count == 2 ? CGSize(width: size[0], height: size[1]) : nil))
        if DebugHooks.value("FASTDROP_APPEARS_ACTIVE") != nil {
            resized.environment(\.controlActiveState, .key)
        } else {
            resized
        }
        #else
        self
        #endif
    }
}

#if DEBUG
private struct WindowSizer: NSViewRepresentable {
    let size: CGSize?
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        if let size {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak view] in
                guard let window = view?.window else { return }
                window.setFrame(CGRect(origin: window.frame.origin, size: size), display: true)
            }
        }
        return view
    }
    func updateNSView(_ view: NSView, context: Context) {}
}
#endif
