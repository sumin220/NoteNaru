import AppKit
import Foundation
@main struct FileValidationTest {
    static func main() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        let scratch = URL(fileURLWithPath: CommandLine.arguments[2])
        for name in ["notenaru-photo.png", "notenaru-original.pdf"] {
            let result = try SelectedFile.load(root.appendingPathComponent("fixtures/" + name))
            precondition(result.bytes > 0 && result.preview != nil)
            if name.hasSuffix("pdf") { precondition(result.kind.contains("2쪽")) }
        }
        for (name, data) in [("broken.pdf", Data("%PDF-1.7\nbroken".utf8)), ("unsupported.txt", Data("hello".utf8)), ("broken.png", Data([0x89,0x50,0x4e,0x47,0x0d,0x0a,0x1a,0x0a]))] {
            let path = scratch.appendingPathComponent(name)
            try data.write(to: path)
            do { _ = try SelectedFile.load(path); fatalError("Invalid file accepted: \(name)") }
            catch { }
        }
        do { _ = try SelectedFile.load(scratch); fatalError("Directory accepted") } catch { }
        for symbol in ["paperplane", "paperplane.fill", "checkmark.circle.fill", "wifi", "doc.badge.plus", "exclamationmark.circle", "info.circle"] {
            precondition(NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil, symbol)
        }
        print("Valid photo/PDF, corrupt PDF/image, unsupported file, directory rejection and all SF Symbols passed")
    }
}
