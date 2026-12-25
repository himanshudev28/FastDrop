import AppKit
import FastDropCore

/// Temp PNGs made from copied images. They live only as long as they may still need sending.
enum ClipboardFiles {
    /// A `var` so tests can use their own folder instead of the one a running app is using.
    static var folder = FileManager.default.temporaryDirectory.appendingPathComponent("FastDrop-clipboard", isDirectory: true)

    static func wipe() { try? FileManager.default.removeItem(at: folder) }

    /// Deletes those of `urls` that are our own temp files; anything else is left alone.
    static func delete(among urls: [URL]) {
        let ours = folder.standardizedFileURL.path
        for url in urls where url.standardizedFileURL.deletingLastPathComponent().path == ours {
            try? FileManager.default.removeItem(at: url)
        }
    }

    static func write(_ data: Data, date: Date = Date()) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let base = "Pasted \(f.string(from: date))"
        var url = folder.appendingPathComponent("\(base).png")
        var n = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = folder.appendingPathComponent("\(base) \(n).png")
            n += 1
        }
        try data.write(to: url, options: .atomic)
        return url
    }
}

extension AppModel {
    /// The snapshot the row showed, if it is still what's copied. Otherwise the row refreshes and nothing
    /// happens: what was previewed is what goes.
    private func current(_ shown: ClipboardSnapshot) -> Bool {
        guard !ClipboardReader.isReading else { return false }
        guard clipboard.pasteboard.changeCount == shown.changeCount else {
            clipboard.refresh()
            showToast("The clipboard changed. Check it and try again.", .info)
            return false
        }
        return true
    }

    /// Row button: send the previewed text to one or several devices.
    func sendCopiedText(_ shown: ClipboardSnapshot, to peers: [Peer], asBatch: Bool = false) {
        guard current(shown), case let .text(text, _) = shown.content, let first = peers.first else { return }
        if asBatch { startBatch(peers, urls: [], text: text) } else { sendText(text, to: first) }
    }

    /// Row button: put the previewed files or image in the tray.
    func addCopied(_ shown: ClipboardSnapshot) {
        guard current(shown) else { return }
        withCopiedFiles(shown) { self.addFiles($0) }
    }

    /// Context menu and menu-bar "Send Clipboard": reads now, and sends whatever is there.
    func sendClipboard(to peer: Peer) {
        let now = ClipboardReader.read(userInitiated: true, from: clipboard.pasteboard)
        switch now.content {
        case let .text(text, _): sendText(text, to: peer)
        case .files, .image: withCopiedFiles(now) { self.send(to: peer, urls: $0) }
        case .concealed: showToast("The clipboard holds private content, so it wasn't sent", .info)
        case .empty, .unread: showToast("The clipboard has nothing to send", .info)
        }
    }

    /// ⌘V in the main window: files and images go to the tray, text opens the composer.
    func pasteFromClipboard() {
        let now = ClipboardReader.read(userInitiated: true, from: clipboard.pasteboard)
        switch now.content {
        case let .text(text, _): composeText(initial: text)
        case .files, .image: withCopiedFiles(now) { self.addFiles($0) }
        case .concealed: showToast("Private content wasn't pasted", .info)
        case .empty, .unread: break
        }
    }

    /// Copied files as they are; a copied image as a temp PNG, converted off the main thread.
    private func withCopiedFiles(_ shot: ClipboardSnapshot, _ body: @escaping @MainActor ([URL]) -> Void) {
        if case let .files(urls) = shot.content { body(urls); return }
        guard case let .image(_, uti) = shot.content else { return }
        if let made = clipboard.imageFile, made.changeCount == shot.changeCount,
           FileManager.default.fileExists(atPath: made.url.path) { body([made.url]); return }
        guard !clipboard.converting.contains(shot.changeCount) else { return }
        let pasteboard = clipboard.pasteboard
        guard let data = ClipboardReader.reading({ pasteboard.data(forType: .init(uti)) }) else {
            showToast("Couldn't read the copied image", .error); return
        }
        clipboard.converting.insert(shot.changeCount)
        Task {
            defer { clipboard.converting.remove(shot.changeCount) }
            let png = await Task.detached { uti == NSPasteboard.PasteboardType.png.rawValue ? data : ClipboardStore.png(from: data) }.value
            guard let png, let url = try? ClipboardFiles.write(png) else {
                showToast("Couldn't save the copied image", .error); return
            }
            clipboard.imageFile = (shot.changeCount, url)
            body([url])
        }
    }
}
