import AppKit
import FastDropCore
import Testing
@testable import FastDrop

struct RadarLayoutTests {
    /// The smallest window (760×580) minus tray, clipboard row and padding; a large one; history open.
    static let stages = [CGSize(width: 760, height: 390), CGSize(width: 1400, height: 800), CGSize(width: 460, height: 390)]
    /// Short stages: the smallest window with "Show all" open.
        + [760, 460].flatMap { w in [270, 300, 340, 380].map { CGSize(width: w, height: $0) } }

    static func frames(_ n: Int, _ size: CGSize) -> [CGRect] {
        let layout = RadarLayout.layout(count: n, in: size)
        let side = RadarLayout.bubble * layout.scale
        return layout.positions.map { CGRect(x: $0.x - side / 2, y: $0.y - side / 2, width: side, height: side) }
    }

    @Test(arguments: [1, 2, 3, 4, 5, 6, 7, 8], stages)
    func bubblesStayApartAndOnStage(n: Int, size: CGSize) {
        let c = RadarLayout.macCenter(in: size)
        let mac = CGRect(x: c.x - RadarLayout.macSize.width / 2, y: c.y - RadarLayout.macSize.height / 2,
                         width: RadarLayout.macSize.width, height: RadarLayout.macSize.height)
        let frames = Self.frames(n, size)
        #expect(frames.count == n)
        let stage = CGRect(origin: .zero, size: size).insetBy(dx: -0.5, dy: -0.5)
        for (i, f) in frames.enumerated() {
            #expect(!f.intersects(mac), "bubble \(i) of \(n) covers This Mac at \(size)")
            #expect(stage.contains(f), "bubble \(i) of \(n) leaves the stage at \(size)")
            for g in frames.dropFirst(i + 1) {
                #expect(!f.insetBy(dx: 0.5, dy: 0.5).intersects(g), "bubbles overlap for \(n) at \(size)")
            }
        }
    }

    @Test func oneDeviceIsCentred() {
        #expect(RadarLayout.layout(count: 1, in: CGSize(width: 900, height: 500)).positions[0].x == 450)
    }

    @Test func nineDevicesScroll() {
        let layout = RadarLayout.layout(count: 9, in: CGSize(width: 900, height: 500))
        #expect(layout.scrolls)
        #expect(layout.scale == 0.78)
    }
}

struct ClipboardActionTests {
    static func peer(_ id: String, v: Int = 2) -> Peer {
        Peer(id: id, name: id.uppercased(), type: "phone", ip: "192.0.2.1", port: 1, v: v)
    }

    static func text(_ length: Int = 5) -> ClipboardSnapshot {
        ClipboardSnapshot(changeCount: 1, content: .text("hello", isLink: false), length: length)
    }

    func resolve(_ s: ClipboardSnapshot, _ devices: [Peer], selected: Set<String> = [], recent: [String] = [],
                 busy: Bool = false) -> ClipboardAction {
        .resolve(s, devices: devices, selected: selected, recent: recent, isBusy: busy)
    }

    @Test func nonText() {
        let file = URL(fileURLWithPath: "/tmp/a")
        #expect(resolve(.init(changeCount: 1, content: .empty), []) == .hidden)
        #expect(resolve(.init(changeCount: 1, content: .files([file])), []) == .addToTray)
        #expect(resolve(.init(changeCount: 1, content: .image(thumb: nil, uti: "public.png")), []) == .addToTray)
        #expect(resolve(.init(changeCount: 1, content: .unread(.text)), []) == .show)
        guard case .disabled = resolve(.init(changeCount: 1, content: .concealed), [Self.peer("a")]) else {
            Issue.record("concealed content must not be sendable"); return
        }
    }

    @Test func textByDevices() {
        let a = Self.peer("a"), b = Self.peer("b"), old = Self.peer("old", v: 1)
        #expect(resolve(Self.text(), []) == .disabled(title: "No device yet", reason: nil))
        #expect(resolve(Self.text(), [a]) == .send(a))
        #expect(resolve(Self.text(), [a, old]) == .send(a))
        #expect(resolve(Self.text(), [a, b], recent: ["b"]) == .choose([b, a]))
        #expect(resolve(Self.text(), [a, b, old], selected: ["a", "b", "old"]) == .sendSelected([a, b]))
        #expect(resolve(Self.text(), [old]) == .disabled(title: "Send", reason: "Update FastDrop on OLD to send text"))
        #expect(resolve(Self.text(), [a, old], selected: ["old"])
                == .disabled(title: "Send", reason: "Update FastDrop on OLD to send text"))
        // A ticked device that has left doesn't count.
        #expect(resolve(Self.text(), [a], selected: ["gone"]) == .send(a))
    }

    @Test func textLimits() {
        let a = Self.peer("a")
        #expect(resolve(Self.text(Spec.maxText), [a]) == .send(a))
        #expect(resolve(Self.text(Spec.maxText + 1), [a])
                == .disabled(title: "Send", reason: "Too long to send (max 100,000 characters)"))
        #expect(resolve(Self.text(), [a], busy: true) == .disabled(title: "Send", reason: "A transfer is running"))
    }
}

/// A private pasteboard: the user's clipboard is never touched.
@MainActor
struct ClipboardReaderTests {
    func read(_ types: [(NSPasteboard.PasteboardType, String)]) -> ClipboardSnapshot {
        let pb = NSPasteboard.withUniqueName()
        defer { pb.releaseGlobally() }
        pb.declareTypes(types.map(\.0), owner: nil)
        for (type, value) in types { pb.setString(value, forType: type) }
        return ClipboardReader.read(userInitiated: true, from: pb)
    }

    /// While a read is in progress (macOS may be showing its paste alert), a second read must not happen.
    @Test func noReentrantReads() {
        let inner = ClipboardReader.reading { read([(.string, "x")]) }
        #expect(inner.content == .empty)
        #expect(!ClipboardReader.isReading)
        #expect(read([(.string, "x")]).content == .text("x", isLink: false))
    }

    @Test func markersWin() {
        #expect(read([(.string, "hunter2"), (ClipboardReader.concealedType, "")]).content == .concealed)
        #expect(read([(.string, "tmp"), (ClipboardReader.transientType, "")]).content == .empty)
    }

    @Test func filesBeforeText() {
        let url = URL(fileURLWithPath: "/private/tmp/a b.txt")
        let s = read([(.fileURL, url.absoluteString), (.string, "a b.txt")])
        guard case let .files(urls) = s.content else { Issue.record("expected files"); return }
        #expect(urls.map(\.path) == [url.path])
    }

    @Test func textAndLinks() {
        let s = read([(.string, "line one\nline two 👍🏽")])
        #expect(s.content == .text("line one\nline two 👍🏽", isLink: false))
        #expect(s.length == 20)
        #expect(s.preview == "line one line two 👍🏽")
        #expect(read([(.string, "https://example.com/x")]).content == .text("https://example.com/x", isLink: true))
    }
}

/// Everything that writes temp files or drives an `AppModel`. Its own temp folder, settings suite and
/// pasteboard: nothing of the user's (or a running app's) is read or written, and nothing is sent.
@MainActor @Suite(.serialized)
struct AppModelTests {
    static let root: URL = {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("fastdrop-tests-\(UUID().uuidString)")
        ClipboardFiles.folder = root.appendingPathComponent("clipboard", isDirectory: true)
        Stores.shared = Stores(dir: root.appendingPathComponent("stores", isDirectory: true))
        return root
    }()

    struct Rig {
        let model: AppModel
        let pasteboard: NSPasteboard
        let folder: URL
    }

    /// `succeeds` is what the "network" does with every send.
    func rig(succeeds: Bool = false) -> Rig {
        let folder = Self.root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let defaults = UserDefaults(suiteName: "fastdrop-tests-\(UUID().uuidString)")!
        let pasteboard = NSPasteboard.withUniqueName()
        let model = AppModel(defaults: defaults, supportFolder: folder, pasteboard: pasteboard)
        model.runJob = { job in
            guard succeeds else { return "No answer" }
            let t = Transfer(outgoing: true, peerName: job.peer.name, peerType: job.peer.type, total: 1, names: ["f"])
            t.isText = job.text != nil
            job.onStart?(t)
            t.finish(.done, "")
            return nil
        }
        return Rig(model: model, pasteboard: pasteboard, folder: folder)
    }

    func until(_ condition: () -> Bool) async {
        for _ in 0..<500 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
        #expect(condition())
    }

    func put(_ pasteboard: NSPasteboard, _ types: [(NSPasteboard.PasteboardType, String)]) {
        pasteboard.declareTypes(types.map(\.0), owner: nil)
        for (type, value) in types { pasteboard.setString(value, forType: type) }
    }

    let peer = ClipboardActionTests.peer("a")

    @Test func deletesOnlyItsOwnFiles() throws {
        _ = Self.root
        let mine = try ClipboardFiles.write(Data([1]))
        let second = try ClipboardFiles.write(Data([2]))
        let outside = Self.root.appendingPathComponent("outside-\(UUID().uuidString).png")
        try Data([3]).write(to: outside)
        #expect(mine != second)
        ClipboardFiles.delete(among: [mine, outside])
        #expect(!FileManager.default.fileExists(atPath: mine.path))
        #expect(FileManager.default.fileExists(atPath: outside.path))
        #expect(FileManager.default.fileExists(atPath: second.path))
    }

    @Test func tempFileIsKeptAfterAFailedSend() async throws {
        let r = rig()
        let file = try ClipboardFiles.write(Data([1]))
        r.model.send(to: peer, urls: [file])
        await until { r.model.pending == nil }
        #expect(FileManager.default.fileExists(atPath: file.path))
    }

    @Test func tempFileIsDeletedAfterASend() async throws {
        let r = rig(succeeds: true)
        let file = try ClipboardFiles.write(Data([1]))
        r.model.send(to: peer, urls: [file])
        await until { !FileManager.default.fileExists(atPath: file.path) }
    }

    @Test(arguments: [true, false])
    func privateTextStaysOutOfHistory(sensitive: Bool) async throws {
        let r = rig(succeeds: true)
        #expect(r.model.sendText("hunter2-secret", to: peer, sensitive: sensitive))
        await until { !r.model.history.isEmpty }
        AppModel.flushHistory()
        let saved = try String(contentsOf: r.folder.appendingPathComponent("history.json"), encoding: .utf8)
        #expect(saved.contains("hunter2-secret") == !sensitive)
    }

    @Test func sendClipboardRefusesPrivateContent() {
        let r = rig()
        put(r.pasteboard, [(.string, "pw"), (ClipboardReader.concealedType, "")])
        r.model.sendClipboard(to: peer)
        #expect(r.model.pending == nil)
        #expect(r.model.toast?.text.contains("private") == true)
    }

    @Test func clickIsRefusedWhenTheClipboardHasChanged() {
        let r = rig()
        put(r.pasteboard, [(.string, "seen")])
        let shown = ClipboardReader.read(userInitiated: true, from: r.pasteboard)
        put(r.pasteboard, [(.string, "newer")])
        r.model.sendCopiedText(shown, to: [peer])
        #expect(r.model.pending == nil)
        #expect(r.model.toast?.text.contains("changed") == true)
    }
}
