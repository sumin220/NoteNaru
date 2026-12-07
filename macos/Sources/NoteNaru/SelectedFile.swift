import AppKit
import PDFKit

/// Decode the file before presenting it as sendable. Independent of the transfer UI.
struct SelectedFile {
    let kind: String
    let preview: NSImage?
    let bytes: UInt64
    enum ValidationError: Error { case invalid, pdf }
    static func load(_ url: URL) throws -> SelectedFile {
        var kind = ""
        var preview: NSImage?
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true else { throw ValidationError.invalid }
        let data = try Data(contentsOf: url)
        if data.starts(with: Data("%PDF-".utf8)) {
            guard let document = PDFDocument(data: data), !document.isLocked,
                  document.pageCount > 0,
                  (0..<document.pageCount).allSatisfy({ document.page(at: $0) != nil }) else { throw ValidationError.pdf }
            kind = "원본 PDF · \(document.pageCount)쪽"
            preview = document.page(at: 0)?.thumbnail(of: NSSize(width: 260, height: 160), for: .mediaBox)
        } else {
            guard data.starts(with: Data([0x89,0x50,0x4e,0x47,0x0d,0x0a,0x1a,0x0a])) || data.starts(with: Data([0xff,0xd8,0xff])),
                  let image = NSImage(data: data), image.isValid else { throw ValidationError.invalid }
            kind = "사진 · 현재 쪽에 삽입"; preview = image
        }
        return SelectedFile(kind: kind, preview: preview, bytes: UInt64(data.count))
    }
}
