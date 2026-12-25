import AppKit
import ImageIO
import Observation
import UniformTypeIdentifiers

/// The clipboard as the row shows it. Properties are assigned only when something really changed.
@Observable @MainActor
final class ClipboardStore {
    private(set) var snapshot = ClipboardSnapshot(changeCount: -1, content: .empty)
    /// The temp PNG already written for the image currently copied, so "Add" twice doesn't make two files.
    @ObservationIgnored var imageFile: (changeCount: Int, url: URL)?
    /// Images being converted right now, by change count: a second click or ⌘V must not add them twice.
    @ObservationIgnored var converting: Set<Int> = []
    @ObservationIgnored let pasteboard: NSPasteboard

    init(pasteboard: NSPasteboard = .general) {
        self.pasteboard = pasteboard
        #if DEBUG
        if let fake = Self.fake { snapshot = fake }
        #endif
    }

    #if DEBUG
    /// `FASTDROP_FAKE_CLIPBOARD=text|files|image`: sample content; the pasteboard is never read.
    private static var fake: ClipboardSnapshot? {
        let content: ClipboardContent
        var preview = ""
        switch DebugHooks.value("FASTDROP_FAKE_CLIPBOARD") {
        case "text":
            preview = "Meet at the station at 6, platform 2"
            content = .text(preview, isLink: false)
        case "files":
            content = .files(["Trip plan.pdf", "Budget.xlsx"].map { URL(fileURLWithPath: "/private/tmp/\($0)") })
        case "image":
            let picture = NSImage(size: NSSize(width: 64, height: 64), flipped: false) { rect in
                NSGradient(colors: [.systemOrange, .systemPurple])?.draw(in: rect, angle: 60)
                return true
            }
            content = .image(thumb: picture, uti: "public.png")
        default: return nil
        }
        return ClipboardSnapshot(changeCount: -2, content: content, length: preview.count, preview: preview)
    }
    #endif

    /// Cheap when nothing changed: only `changeCount` is looked at.
    func refresh() {
        #if DEBUG
        if Self.fake != nil { return }
        #endif
        guard !ClipboardReader.isReading, pasteboard.changeCount != snapshot.changeCount else { return }
        apply(ClipboardReader.read(userInitiated: false, from: pasteboard))
    }

    /// The user asked to see it ("Show").
    func reveal() {
        #if DEBUG
        if Self.fake != nil { return }
        #endif
        guard !ClipboardReader.isReading else { return }
        apply(ClipboardReader.read(userInitiated: true, from: pasteboard))
    }

    private func apply(_ new: ClipboardSnapshot) {
        guard new != snapshot else { return }
        snapshot = new
        guard case let .image(nil, uti) = new.content,
              let data = ClipboardReader.reading({ pasteboard.data(forType: .init(uti)) }) else { return }
        Task {
            let thumb = await Task.detached(priority: .utility) { Self.thumbnail(data) }.value
            // Drop the result if something else was copied while it was being made.
            guard let thumb, snapshot.changeCount == new.changeCount else { return }
            snapshot.content = .image(thumb: NSImage(cgImage: thumb, size: .zero), uti: uti)
        }
    }

    nonisolated static func thumbnail(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: 96]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    nonisolated static func png(from data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImageFromSource(dest, source, 0, nil)
        return CGImageDestinationFinalize(dest) ? out as Data : nil
    }
}
