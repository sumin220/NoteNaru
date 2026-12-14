import SwiftUI
import AppKit

/// Named-board override is opt-in for synthetic desktop QA. No clipboard is read
/// here: the board is accessed only when paste is invoked.
enum ClipboardPasteboard {
    static func explicitPaste() -> NSPasteboard {
        let args = CommandLine.arguments
        if let index = args.firstIndex(of: "--qa-clipboard"), args.indices.contains(index + 1),
           args[index + 1].hasPrefix("personal.notenaru.qa.") {
            return NSPasteboard(name: NSPasteboard.Name(args[index + 1]))
        }
        return .general
    }
}

/// A responder behind the transfer window, so native text editors keep their
/// normal paste action. Window/menu/key equivalents use the same explicit path.
struct ClipboardPasteTarget: NSViewRepresentable {
    var paste: () -> Void
    func makeNSView(context: Context) -> PasteView { PasteView(paste: paste) }
    func updateNSView(_ view: PasteView, context: Context) { view.handler = paste }

    final class PasteView: NSView {
        var handler: () -> Void
        private var bridge: PasteResponder?
        private weak var attachedWindow: NSWindow?
        init(paste: @escaping () -> Void) { handler = paste; super.init(frame: .zero) }
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let attachedWindow, attachedWindow.nextResponder === bridge { attachedWindow.nextResponder = bridge?.nextResponder }
            bridge = nil; attachedWindow = window
            if let window {
                let responder = PasteResponder()
                responder.handler = { [weak self] in self?.handler() }
                responder.nextResponder = window.nextResponder
                window.nextResponder = responder; bridge = responder
            }
        }
    }
}
final class PasteResponder: NSResponder {
    var handler: (() -> Void)?
    @objc func paste(_ sender: Any?) { handler?() }
}
