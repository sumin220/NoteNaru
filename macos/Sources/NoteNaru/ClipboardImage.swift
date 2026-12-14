import AppKit
import ImageIO
import UniformTypeIdentifiers
import Darwin

/// Reads only the board supplied by an explicit user action. Never follows file URLs.
enum ClipboardImage {
    enum InputError: Error {
        case empty, invalid, multiple, tooLarge
        var message: String {
            switch self {
            case .empty: return "클립보드에 사진이 없습니다. 스크린샷이나 사진 한 장을 복사한 뒤 붙여넣으세요."
            case .invalid: return "클립보드 사진을 읽을 수 없습니다. PNG 또는 TIFF 사진 한 장을 다시 복사하세요."
            case .multiple: return "사진은 한 번에 한 장만 보낼 수 있습니다. 사진 한 장만 복사하세요."
            case .tooLarge: return "클립보드 사진이 너무 큽니다. 4천만 픽셀·64MB 이하의 사진을 사용하세요."
            }
        }
    }
    static let maxBytes = 64 * 1024 * 1024
    static func png(from board: NSPasteboard) throws -> Data {
        var selected: CGImage?
        var pixels: Data?
        for item in board.pasteboardItems ?? [] {
            let types = [NSPasteboard.PasteboardType.png, .tiff].filter { item.types.contains($0) }
            guard !types.isEmpty else { continue }
            var decoded: CGImage?
            var lastError: Error = InputError.invalid
            for type in types {
                do {
                    guard let data = item.data(forType: type) else { throw InputError.invalid }
                    guard data.count <= maxBytes else { throw InputError.tooLarge }
                    guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { throw InputError.invalid }
                    guard CGImageSourceGetCount(source) == 1 else { throw InputError.multiple }
                    guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                          let width = properties[kCGImagePropertyPixelWidth] as? Int,
                          let height = properties[kCGImagePropertyPixelHeight] as? Int,
                          width > 0, height > 0, width <= 40_000_000 / height else { throw InputError.tooLarge }
                    guard let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary),
                          CGImageSourceGetStatus(source) == .statusComplete else { throw InputError.invalid }
                    decoded = image; break
                } catch { lastError = error }
            }
            guard let image = decoded else { throw lastError }
            let canonical = try rgba(image)
            if let previous = selected {
                guard previous.width == image.width, previous.height == image.height, pixels == canonical else { throw InputError.multiple }
            } else { selected = image; pixels = canonical }
        }
        guard let image = selected else { throw InputError.empty }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.png.identifier as CFString, 1, nil) else { throw InputError.invalid }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw InputError.invalid }
        guard output.length <= maxBytes else { throw InputError.tooLarge }
        return output as Data
    }
    static func rgba(_ image: CGImage) throws -> Data {
        var bytes = Data(count: image.width * image.height * 4)
        let success = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: image.width, height: image.height,
                bitsPerComponent: 8, bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        guard success else { throw InputError.invalid }
        return bytes
    }
}

/// A locked, private session directory owns only its own generated PNGs. Other
/// live instances keep their locks; a later paste reclaims abandoned sessions.
final class ClipboardStaging {
    private let directory: URL
    private var lock: Int32 = -1
    private var terminationObserver: NSObjectProtocol?
    init(root: URL = FileManager.default.temporaryDirectory.appendingPathComponent("personal.notenaru.clipboard", isDirectory: true)) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        guard try root.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true else { throw ClipboardImage.InputError.invalid }
        // Take a root lock to prevent a sweeper racing a newly created session.
        let gate = Darwin.open(root.appendingPathComponent(".lock").path, O_CREAT | O_RDWR | O_NOFOLLOW, 0o600)
        guard gate >= 0 else { throw ClipboardImage.InputError.invalid }
        defer { flock(gate, LOCK_UN); Darwin.close(gate) }
        guard flock(gate, LOCK_EX) == 0 else { throw ClipboardImage.InputError.invalid }
        for child in try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isSymbolicLinkKey]) {
            guard UUID(uuidString: child.lastPathComponent) != nil,
                  (try? child.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false else { continue }
            let fd = Darwin.open(child.appendingPathComponent(".lock").path, O_RDWR | O_NOFOLLOW)
            guard fd >= 0 else {
                // Root lock excludes a live creator. A missing session lock is
                // the crash window between mkdir and open, not a live session.
                if errno == ENOENT { try? fm.removeItem(at: child) }
                continue
            }
            if flock(fd, LOCK_EX | LOCK_NB) == 0 { try? fm.removeItem(at: child); flock(fd, LOCK_UN) }
            Darwin.close(fd)
        }
        directory = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        lock = Darwin.open(directory.appendingPathComponent(".lock").path, O_CREAT | O_EXCL | O_RDWR | O_NOFOLLOW, 0o600)
        guard lock >= 0, flock(lock, LOCK_EX | LOCK_NB) == 0 else { try? fm.removeItem(at: directory); throw ClipboardImage.InputError.invalid }
        terminationObserver = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: nil) { [weak self] _ in self?.cleanup() }
    }
    func stage(_ data: Data) throws -> URL {
        let url = directory.appendingPathComponent(UUID().uuidString + ".png")
        guard lock >= 0, data.count <= ClipboardImage.maxBytes else { throw ClipboardImage.InputError.invalid }
        do {
            try data.write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            return url
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }
    func remove(_ url: URL?) {
        guard let url, url.deletingLastPathComponent() == directory else { return }
        try? FileManager.default.removeItem(at: url)
    }
    func cleanup() {
        guard lock >= 0 else { return }
        try? FileManager.default.removeItem(at: directory)
        flock(lock, LOCK_UN); Darwin.close(lock); lock = -1
    }
    deinit {
        if let terminationObserver { NotificationCenter.default.removeObserver(terminationObserver) }
        cleanup()
    }
}
