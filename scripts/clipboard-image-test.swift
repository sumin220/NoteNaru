import AppKit
import ImageIO
import Darwin

// Avoid Keychain and app preferences in synthetic QA; the sender itself is real.
enum PairingStore {
    static func load() -> String { "" }
    static func save(_ key: String) throws {}
}

func check(_ value: Bool, line: UInt = #line) { precondition(value, "Check failed at line \(line)") }

final class DeferredImage: NSObject, NSPasteboardItemDataProvider {
    var reads = 0
    let png: Data
    init(_ png: Data) { self.png = png }
    func pasteboard(_ pasteboard: NSPasteboard?, item: NSPasteboardItem, provideDataForType type: NSPasteboard.PasteboardType) {
        reads += 1; item.setData(png, forType: type)
    }
}

@main struct ClipboardImageTest {
    static func fixture(_ seed: UInt8 = 17) -> NSBitmapImageRep {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 37, pixelsHigh: 23,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 37 * 4, bitsPerPixel: 32)!
        for y in 0..<23 { for x in 0..<37 {
            rep.setColor(NSColor(deviceRed: CGFloat(seed) / 255, green: CGFloat(x) / 37,
                blue: CGFloat(y) / 23, alpha: x < 12 ? 0 : x < 24 ? 0.5 : 1), atX: x, y: y)
        } }
        // Simulate a Retina screenshot whose point size differs from pixel size.
        rep.size = NSSize(width: 18.5, height: 11.5)
        return rep
    }
    static func item(_ data: Data, type: NSPasteboard.PasteboardType) -> NSPasteboardItem {
        let item = NSPasteboardItem(); item.setData(data, forType: type); return item
    }
    static func fill(_ board: NSPasteboard, _ items: [NSPasteboardItem]) {
        board.clearContents(); if !items.isEmpty { check(board.writeObjects(items)) }
    }
    static func image(_ data: Data) -> CGImage {
        CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithData(data as CFData, nil)!, 0, nil)!
    }
    static func assertPreserved(_ png: Data, _ original: CGImage) throws {
        let decoded = image(png)
        check(decoded.width == 37 && decoded.height == 23)
        check(try ClipboardImage.rgba(decoded) == ClipboardImage.rgba(original))
        let bytes = try ClipboardImage.rgba(decoded)
        let alpha = stride(from: 3, to: bytes.count, by: 4).map { bytes[$0] }
        check(alpha.contains(0) && (alpha.contains(127) || alpha.contains(128)) && alpha.contains(255))
    }
    static func port() -> UInt16 {
        let fd = socket(AF_INET, SOCK_STREAM, 0); check(fd >= 0); defer { close(fd) }
        var address = sockaddr_in(); address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET); address.sin_addr.s_addr = inet_addr("127.0.0.1")
        let result = withUnsafePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
        check(result == 0)
        var size = socklen_t(MemoryLayout<sockaddr_in>.size)
        check(withUnsafeMutablePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(fd, $0, &size) } } == 0)
        return UInt16(bigEndian: address.sin_port)
    }
    @MainActor static func main() async throws {
        let args = CommandLine.arguments
        if args.count == 3 && args[1] == "--orphan" {
            let store = try ClipboardStaging(root: URL(fileURLWithPath: args[2]))
            _ = try store.stage(Data("synthetic".utf8)); _exit(0)
        }
        let board = NSPasteboard(name: NSPasteboard.Name(args.count == 3 && args[1] == "--serve-board" ? args[2] : "personal.notenaru.qa." + UUID().uuidString))
        defer { board.releaseGlobally() }
        if args.count == 3 && args[1] == "--release-board" { NSPasteboard(name: NSPasteboard.Name(args[2])).releaseGlobally(); return }
        let rep = fixture(), png = rep.representation(using: .png, properties: [:])!, tiff = rep.tiffRepresentation!
        if args.count == 3 && args[1] == "--serve-board" {
            fill(board, [item(tiff, type: .tiff)])
            print("Synthetic named pasteboard ready"); fflush(stdout)
            while true { try await Task.sleep(for: .seconds(60)) }
        }
        for (data, type) in [(png, NSPasteboard.PasteboardType.png), (tiff, .tiff)] {
            fill(board, [item(data, type: type)])
            try assertPreserved(ClipboardImage.png(from: board), image(data))
        }
        let alternatives = item(png, type: .png); alternatives.setData(tiff, forType: .tiff)
        fill(board, [alternatives]); try assertPreserved(ClipboardImage.png(from: board), image(png))
        fill(board, [item(png, type: .png), item(tiff, type: .tiff)])
        try assertPreserved(ClipboardImage.png(from: board), image(png))
        let fallback = item(Data("invalid".utf8), type: .png); fallback.setData(tiff, forType: .tiff)
        fill(board, [fallback]); try assertPreserved(ClipboardImage.png(from: board), image(tiff))

        // Multiple TIFF pages are distinct images, not alternate encodings.
        let pages = NSMutableData()
        let destination = CGImageDestinationCreateWithData(pages, "public.tiff" as CFString, 2, nil)!
        CGImageDestinationAddImage(destination, image(png), nil)
        CGImageDestinationAddImage(destination, image(png), nil)
        check(CGImageDestinationFinalize(destination))
        for data in [pages as Data, Data(repeating: 0, count: ClipboardImage.maxBytes + 1)] {
            fill(board, [item(data, type: .tiff)])
            do { _ = try ClipboardImage.png(from: board); check(false) }
            catch { check(error is ClipboardImage.InputError) }
        }
        // Native text responders precede the window fallback. All paste data
        // below comes from this named board, including the real pairing editor.
        _ = NSApplication.shared
        var imagePastes = 0
        let target = ClipboardPasteTarget.PasteView { imagePastes += 1 }
        let window = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = target
        check(window.nextResponder is PasteResponder)
        check(target.tryToPerform(#selector(NSText.paste(_:)), with: nil))
        check(imagePastes == 1)
        let editor = CodeEditor(frame: .zero)
        editor.pasteboard = { board }
        target.addSubview(editor)
        fill(board, [item(Data("abCd2345".utf8), type: .string)])
        check(editor.tryToPerform(#selector(NSText.paste(_:)), with: nil))
        check(editor.string == "ABCD2345" && imagePastes == 1)
        // Standard address field editing uses NSTextView's native paste method;
        // verify responder routing without invoking the general pasteboard.
        let addressEditor = NSTextView(frame: .zero)
        target.addSubview(addressEditor)
        check(addressEditor.responds(to: #selector(NSText.paste(_:))))
        fill(board, [item(Data("127.0.0.1:8733".utf8), type: .string)])
        check(addressEditor.readSelection(from: board))
        check(addressEditor.string == "127.0.0.1:8733" && imagePastes == 1)
        window.contentView = nil

        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("notenaru-qa-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let root = scratch.appendingPathComponent("staging")
        let first = try ClipboardStaging(root: root), live = try first.stage(png)
        let second = try ClipboardStaging(root: root), other = try second.stage(png)
        check(FileManager.default.fileExists(atPath: live.path))
        first.remove(other); check(FileManager.default.fileExists(atPath: other.path))
        let original = scratch.appendingPathComponent("original.png"); try png.write(to: original)
        first.remove(original); check(FileManager.default.fileExists(atPath: original.path))
        first.cleanup(); check(!FileManager.default.fileExists(atPath: live.path))
        check(FileManager.default.fileExists(atPath: other.path))
        let child = Process(); child.executableURL = URL(fileURLWithPath: args[0]); child.arguments = ["--orphan", root.path]
        try child.run(); child.waitUntilExit(); check(child.terminationStatus == 0)
        check(try FileManager.default.contentsOfDirectory(atPath: root.path).count == 3) // lock + live + crashed
        let sweeper = try ClipboardStaging(root: root)
        check(try FileManager.default.contentsOfDirectory(atPath: root.path).count == 3) // crashed replaced, live protected
        check(FileManager.default.fileExists(atPath: other.path))
        sweeper.cleanup(); second.cleanup()

        let lazyImage = DeferredImage(png)
        let lazyItem = NSPasteboardItem(); lazyItem.setDataProvider(lazyImage, forTypes: [.png])
        fill(board, [lazyItem])
        let model = TransferModel()
        check(lazyImage.reads == 0)
        model.busy = true; model.pasteImage(from: board)
        check(lazyImage.reads == 0 && model.file == nil)
        model.busy = false; model.pasteImage(from: board)
        check(lazyImage.reads > 0 && model.sentID.isEmpty)
        model.clearSelection()
        model.address = "127.0.0.1:1"; model.pairingKey = newPairingKey()
        fill(board, [item(png, type: .png)]); model.pasteImage(from: board)
        let selected = model.file!, id = model.transferID
        let baseline = try Data(contentsOf: selected)
        check(model.sourceLabel == "클립보드 사진" && model.preview != nil && model.sentID.isEmpty)
        for items in [[], [item(Data("hello".utf8), type: .string)], [item(Data("invalid".utf8), type: .png)],
                      [item(Data(png.prefix(png.count / 2)), type: .png)],
                      [item(png, type: .png), item(fixture(80).representation(using: .png, properties: [:])!, type: .png)]] {
            fill(board, items); model.pasteImage(from: board)
            check(model.failure && !model.status.isEmpty && model.file == selected && model.transferID == id)
            check(try Data(contentsOf: selected) == baseline)
        }
        // All entry points obey pending/uncertain/in-flight guards, even direct calls.
        for state in ["received", "ready", "preparing", "inserting", "failed_review_required", "interrupted_review_required", "busy", "sent", "connection", "picker"] {
            model.remoteState = state
            model.canResolve = state.contains("review_required")
            model.busy = state == "busy"; model.sentID = state == "sent" ? id : ""
            model.showConnection = state == "connection"; model.showFilePicker = state == "picker"
            let status = model.status
            fill(board, [item(tiff, type: .tiff)]); model.pasteImage(from: board); model.clearSelection()
            check(model.file == selected && model.transferID == id && model.status == status)
            if !["connection", "picker"].contains(state) { model.select(original); await model.send(); check(model.file == selected) }
        }
        model.remoteState = ""; model.canResolve = false; model.busy = false; model.sentID = ""; model.showConnection = false; model.showFilePicker = false
        await model.send() // Closed loopback endpoint: retain bytes and ID for explicit retry.
        check(model.failure && model.file == selected && model.transferID == id && model.sentID.isEmpty)
        check(FileManager.default.fileExists(atPath: selected.path))
        let relay = try Relay(directory: scratch.appendingPathComponent("inbox").path)
        let localPort = port(); try relay.start(port: localPort, pairingKey: model.pairingKey)
        defer { relay.stop() }
        model.address = "127.0.0.1:\(localPort)"
        await model.send() // Production TransferModel -> UniFFI -> encrypted Rust sender/relay.
        let received = relay.status()
        check(!model.failure && received.id == id && received.kind == "png" && received.state == "received")
        check(try Data(contentsOf: URL(fileURLWithPath: received.path)) == Data(contentsOf: selected))
        model.clearSelection(); check(model.file == selected) // Pending bytes remain alive.
        await model.resolve(); check(!model.selectionLocked)
        model.pasteImage(from: board)
        check(model.file != selected && !FileManager.default.fileExists(atPath: selected.path))
        let replacement = model.file!; model.select(original)
        check(model.file == original && model.sourceLabel == "original.png" && !FileManager.default.fileExists(atPath: replacement.path))
        model.select(scratch.appendingPathComponent("missing.png")); check(model.file == original)
        model.pasteImage(from: board); let cleared = model.file!; model.clearSelection()
        check(model.file == nil && model.preview == nil && !FileManager.default.fileExists(atPath: cleared.path))
        check(FileManager.default.fileExists(atPath: original.path))
        model.pasteImage(from: board); let exitFile = model.file!
        NotificationCenter.default.post(name: NSApplication.willTerminateNotification, object: nil)
        check(!FileManager.default.fileExists(atPath: exitFile.path))
        print("Named-board PNG/TIFF dimensions/alpha, alternatives, invalid/multiple preservation, all guards, retry, encrypted real sender, replacement/clear/exit/crash/live-instance cleanup passed")
    }
}
