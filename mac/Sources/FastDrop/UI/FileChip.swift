import AppKit
import FastDropCore
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

/// QuickLook previews for pictures and video; everything else keeps its Finder icon.
@MainActor
enum Thumbnails {
    private static let cache = NSCache<NSURL, NSImage>()

    static func cached(_ url: URL) -> NSImage? { cache.object(forKey: url as NSURL) }

    static func wants(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return type.conforms(to: .image) || type.conforms(to: .movie)
    }

    static func load(_ url: URL) async -> NSImage? {
        if let hit = cached(url) { return hit }
        guard wants(url) else { return nil }
        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 40, height: 40), scale: 2,
                                                   representationTypes: .thumbnail)
        guard let image = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).nsImage else { return nil }
        cache.setObject(image, forKey: url as NSURL)
        return image
    }
}

/// One waiting file in the tray.
struct FileChip: View {
    let file: PickedFile
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false
    @State private var thumbnail: NSImage?
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 10) {
            picture
            VStack(alignment: .leading, spacing: 1) {
                Text(file.name).font(TypeScale.meta).lineLimit(1).truncationMode(.middle)
                Text(file.isFolder ? "Folder · \(Fmt.bytes(file.size))" : Fmt.bytes(file.size))
                    .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(width: 92, alignment: .leading)
        }
        .padding(.horizontal, 8)
        .frame(height: 56)
        .background(RoundedRectangle(cornerRadius: Surface.innerRadius, style: .continuous).fill(Surface.inset))
        .help(file.name)
        .overlay(alignment: .topTrailing) {
            Button { model.remove(file) } label: {
                Image(systemName: "xmark.circle.fill").font(.body)
                    .symbolRenderingMode(.palette).foregroundStyle(.white, .gray)
            }
            .buttonStyle(.plain)
            .focused($focused)
            // Not zero: a fully transparent button is dropped from the VoiceOver tree.
            .opacity(hovering || focused ? 1 : 0.02)
            .accessibilityLabel("Remove \(file.name)")
            .offset(x: 5, y: -5)
        }
        .padding(.top, 4).padding(.trailing, 4)
        .onHover { h in withAnimation(Motion.snappy(reduceMotion)) { hovering = h } }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(file.name)
        .accessibilityAction(named: "Remove") { model.remove(file) }
        .task(id: file.url) { thumbnail = await Thumbnails.load(file.url) }
    }

    @ViewBuilder private var picture: some View {
        if let thumbnail = thumbnail ?? Thumbnails.cached(file.url) {
            Image(nsImage: thumbnail).resizable().scaledToFill()
                .frame(width: 40, height: 40)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)
        } else {
            Image(nsImage: FileIcon.image(for: file.url)).resizable()
                .frame(width: 40, height: 40)
                .accessibilityHidden(true)
        }
    }
}
