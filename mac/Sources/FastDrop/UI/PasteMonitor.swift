import AppKit

/// ⌘V in the main window. A key monitor rather than a menu command, so the standard Paste item keeps
/// working in every text field.
@MainActor
enum PasteMonitor {
    private static var monitor: Any?

    static func install() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let taken = MainActor.assumeIsolated { take(event) }
            return taken ? nil : event
        }
    }

    private static func take(_ event: NSEvent) -> Bool {
        let model = AppModel.shared
        let window = event.window
        let decision = PasteDecision.decide(
            modifiers: event.modifierFlags,
            key: event.characters(byApplyingModifiers: .command),
            isMainWindow: window != nil && window === model.mainWindow,
            hasSheet: window?.attachedSheet != nil,
            editingText: window?.firstResponder is NSText,
            offerUp: model.offer != nil,
            isRepeat: event.isARepeat)
        if decision == .paste { model.pasteFromClipboard() }
        return decision != .ignore
    }
}

/// What a key press means for the paste monitor.
enum PasteDecision: Equatable {
    /// Not ours: the event goes on to the app.
    case ignore
    /// Ours, but nothing to do (the key is auto-repeating).
    case swallow
    case paste

    static func decide(modifiers: NSEvent.ModifierFlags, key: String?, isMainWindow: Bool, hasSheet: Bool,
                       editingText: Bool, offerUp: Bool, isRepeat: Bool) -> PasteDecision {
        let flags = modifiers.intersection(.deviceIndependentFlagsMask).subtracting(.capsLock)
        guard flags == .command, key?.lowercased() == "v",
              isMainWindow, !hasSheet, !editingText, !offerUp else { return .ignore }
        return isRepeat ? .swallow : .paste
    }
}
