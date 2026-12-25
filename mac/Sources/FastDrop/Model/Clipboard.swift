import AppKit
import FastDropCore

enum ClipboardKind: Equatable { case files, text, image }

enum ClipboardContent: Equatable {
    case empty
    case files([URL])
    case text(String, isLink: Bool)
    case image(thumb: NSImage?, uti: String)
    /// Marked by the source app as a password or similar: never previewed or sent with one click.
    case concealed
    /// Something is there, but reading it now could show macOS's paste alert (or pull it from another device).
    case unread(ClipboardKind)
}

struct ClipboardSnapshot: Equatable {
    var changeCount: Int
    var content: ClipboardContent
    /// Unicode scalars in copied text, counted once per read (the protocol's limit is in scalars).
    var length = 0
    /// One line built from the start of copied text.
    var preview = ""
}

/// The one place that reads the pasteboard: the clipboard row, ⌘V, the menus and `sendClipboard`.
@MainActor
enum ClipboardReader {
    static let concealedType = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")
    static let transientType = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")
    static let remoteType = NSPasteboard.PasteboardType("com.apple.is-remote-clipboard")
    static let filenamesType = NSPasteboard.PasteboardType("NSFilenamesPboardType")

    /// True while contents are being read. macOS may show its paste alert from inside that read, and the
    /// app's run loop keeps turning behind it: a second pasteboard call from a timer or a click then traps
    /// in libdispatch and kills the app. So nothing else may touch the general pasteboard meanwhile.
    private(set) static var isReading = false

    static func reading<T>(_ body: () -> T) -> T {
        let outer = isReading
        isReading = true
        defer { isReading = outer }
        return body()
    }

    /// Whether contents may be read without the user asking. Newer macOS can alert on such reads.
    static func mayReadAutomatically(_ pb: NSPasteboard = .general) -> Bool {
        guard #available(macOS 15.4, *) else { return true }
        switch pb.accessBehavior {
        case .alwaysAllow: return true
        case .default:
            if #available(macOS 26, *) { return false }
            // Before 26, "default" reads silently unless the privacy preview is switched on, which alerts.
            return !UserDefaults.standard.bool(forKey: "EnablePasteboardPrivacyDeveloperPreview")
        default: return false
        }
    }

    /// The text of a pasteboard that its source marked private (a password), else nil.
    static func privateText(in pb: NSPasteboard) -> String? {
        guard !isReading, pb.types?.contains(concealedType) == true else { return nil }
        let text = reading { pb.string(forType: .string) }
        return text?.isEmpty == false ? text : nil
    }

    static func read(userInitiated: Bool, from pb: NSPasteboard = .general) -> ClipboardSnapshot {
        guard !isReading else { return ClipboardSnapshot(changeCount: -1, content: .empty) }
        return reading { contents(userInitiated: userInitiated, of: pb) }
    }

    private static func contents(userInitiated: Bool, of pb: NSPasteboard) -> ClipboardSnapshot {
        let count = pb.changeCount
        func snapshot(_ content: ClipboardContent) -> ClipboardSnapshot { ClipboardSnapshot(changeCount: count, content: content) }

        // Types first: they are free to look at and decide whether the contents may be touched at all.
        let types = pb.types ?? []
        if types.contains(concealedType) { return snapshot(.concealed) }
        if types.isEmpty || types.contains(transientType) { return snapshot(.empty) }
        let hasFiles = types.contains(.fileURL) || types.contains(filenamesType)
        let imageType: NSPasteboard.PasteboardType? = types.contains(.png) ? .png : types.contains(.tiff) ? .tiff : nil

        if !userInitiated, types.contains(remoteType) || !mayReadAutomatically(pb) {
            if hasFiles { return snapshot(.unread(.files)) }
            if types.contains(.string) { return snapshot(.unread(.text)) }
            return snapshot(imageType == nil ? .empty : .unread(.image))
        }

        if hasFiles {
            let urls = ServicesProvider.fileURLs(from: pb)
            if !urls.isEmpty { return snapshot(.files(urls)) }
        }
        // "Copy Image" in a browser can add the picture's address as text: that is still a picture.
        if let text = pb.string(forType: .string), !text.isEmpty,
           imageType == nil || !(text.utf8.count <= 4096 && AppModel.url(in: text) != nil) {
            // A link is short; don't scan megabytes to find that out.
            let isLink = text.utf8.count <= 4096 && AppModel.url(in: text) != nil
            var s = snapshot(.text(text, isLink: isLink))
            s.length = text.unicodeScalars.count
            s.preview = text.prefix(300).split(whereSeparator: \.isNewline).joined(separator: " ")
                .trimmingCharacters(in: .whitespaces)
            return s
        }
        if let imageType { return snapshot(.image(thumb: nil, uti: imageType.rawValue)) }
        return snapshot(.empty)
    }
}

/// What the clipboard row offers: a pure function of what's copied, who is around and whether the app is busy.
enum ClipboardAction: Equatable {
    case hidden
    /// Not read yet: the button reads it first.
    case show
    case addToTray
    case send(Peer)
    case sendSelected([Peer])
    case choose([Peer])
    case disabled(title: String, reason: String?)

    static func resolve(_ snapshot: ClipboardSnapshot, devices: [Peer], selected: Set<String>,
                        recent: [String], isBusy: Bool) -> ClipboardAction {
        switch snapshot.content {
        case .empty: return .hidden
        case .unread: return .show
        case .files, .image: return .addToTray
        case .concealed: return .disabled(title: "Send", reason: "Marked private, so it isn't shown or sent")
        case .text:
            if snapshot.length > Spec.maxText { return .disabled(title: "Send", reason: "Too long to send (max 100,000 characters)") }
            if devices.isEmpty { return .disabled(title: "No device yet", reason: nil) }
            if isBusy { return .disabled(title: "Send", reason: "A transfer is running") }
            let ticked = devices.filter { selected.contains($0.id) }
            let pool = ticked.isEmpty ? devices : ticked
            let capable = pool.filter { $0.v >= 2 }
            if capable.isEmpty {
                let first = ordered(pool, recent: recent)[0]
                return .disabled(title: "Send", reason: "Update FastDrop on \(first.name) to send text")
            }
            if !ticked.isEmpty { return .sendSelected(capable) }
            return capable.count == 1 ? .send(capable[0]) : .choose(ordered(capable, recent: recent))
        }
    }

    /// Last used first; the rest keep their order.
    static func ordered(_ peers: [Peer], recent: [String]) -> [Peer] {
        let rank = Dictionary(recent.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        return peers.enumerated().sorted {
            (rank[$0.element.id] ?? .max, $0.offset) < (rank[$1.element.id] ?? .max, $1.offset)
        }.map(\.element)
    }
}
