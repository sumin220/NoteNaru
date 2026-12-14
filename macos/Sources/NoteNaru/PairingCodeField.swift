import SwiftUI
import AppKit

/// One native text editor provides normal editing; eight cells show its positions.
struct PairingCodeField: View {
    @Binding var code: String
    @State private var cursor = 0
    @State private var editing = false

    var body: some View {
        ZStack {
            HStack(spacing: 5) {
                ForEach(0..<8, id: \.self) { index in
                    Text(index < code.count ? String(Array(code)[index]) : "")
                        .font(.system(size: 22, weight: .medium, design: .monospaced))
                        .frame(width: 36, height: 46)
                        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 7))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(
                            editing && cursor == index ? Color.accentColor : Color.secondary.opacity(0.3),
                            lineWidth: editing && cursor == index ? 2 : 1
                        ))
                        .padding(.trailing, index == 3 ? 9 : 0)
                }
            }.accessibilityHidden(true)
            NativeCodeEditor(code: $code) { position, active in
                cursor = min(7, position); editing = active
            }
        }.frame(width: 332, height: 46)
    }
}

private struct NativeCodeEditor: NSViewRepresentable {
    @Binding var code: String
    var selection: (Int, Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> CodeEditor {
        let view = CodeEditor(frame: .zero)
        view.delegate = context.coordinator
        view.isRichText = false
        view.isFieldEditor = false
        view.drawsBackground = false
        view.textColor = .clear
        view.insertionPointColor = .clear
        view.font = .monospacedSystemFont(ofSize: 22, weight: .medium)
        view.focusRingType = .none
        view.textContainerInset = .zero
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isContinuousSpellCheckingEnabled = false
        view.isGrammarCheckingEnabled = false
        view.setAccessibilityLabel("8자리 연결 코드")
        view.setAccessibilityHelp("영문 대문자와 숫자 8자리. 전체 붙여넣기, 방향키와 백스페이스를 사용할 수 있습니다.")
        view.focusChanged = { [weak coordinator = context.coordinator, weak view] in
            if let view { coordinator?.publishSelection(view) }
        }
        DispatchQueue.main.async { [weak view] in
            guard let view else { return }
            view.window?.makeFirstResponder(view)
            view.setSelectedRange(NSRange(location: view.string.count, length: 0))
        }
        return view
    }
    func updateNSView(_ view: CodeEditor, context: Context) {
        context.coordinator.parent = self
        if view.string != code {
            let position = min(code.count, view.selectedRange().location)
            view.string = code
            view.setSelectedRange(NSRange(location: position, length: 0))
        }
    }
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: NativeCodeEditor
        init(_ parent: NativeCodeEditor) { self.parent = parent }
        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? CodeEditor else { return }
            parent.code = view.string
            publishSelection(view)
        }
        func textViewDidChangeSelection(_ notification: Notification) {
            if let view = notification.object as? CodeEditor { publishSelection(view) }
        }
        func publishSelection(_ view: CodeEditor) {
            let position = view.selectedRange().location
            let active = view.window?.firstResponder === view
            DispatchQueue.main.async { [weak self] in self?.parent.selection(position, active) }
        }
    }
}

final class CodeEditor: NSTextView {
    var pasteboard: () -> NSPasteboard = ClipboardPasteboard.explicitPaste
    var focusChanged: (() -> Void)?
    override func becomeFirstResponder() -> Bool {
        let result = super.becomeFirstResponder(); focusChanged?(); return result
    }
    override func resignFirstResponder() -> Bool {
        let result = super.resignFirstResponder()
        DispatchQueue.main.async { [weak self] in self?.focusChanged?() }
        return result
    }
    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        var x = convert(event.locationInWindow, from: nil).x
        if x >= 164 { x -= 9 }
        let index = min(string.count, max(0, min(7, Int(x / 41))))
        setSelectedRange(NSRange(location: index, length: index < string.count ? 1 : 0))
    }
    override func insertText(_ insertString: Any, replacementRange: NSRange) {
        let incoming = (insertString as? String) ?? (insertString as? NSAttributedString)?.string ?? ""
        let clean = incoming.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        guard !clean.isEmpty else { return }
        if clean.count >= 8 {
            string = String(clean.prefix(8))
            setSelectedRange(NSRange(location: 8, length: 0))
        } else {
            let range = replacementRange.location == NSNotFound ? selectedRange() : replacementRange
            let next = (string as NSString).replacingCharacters(in: range, with: clean)
            string = String(next.prefix(8))
            setSelectedRange(NSRange(location: min(string.count, range.location + clean.count), length: 0))
        }
        didChangeText()
    }
    override func paste(_ sender: Any?) {
        if let text = pasteboard().string(forType: .string) { insertText(text, replacementRange: selectedRange()) }
    }
    override func insertNewline(_ sender: Any?) {} // Connecting remains an explicit button action.
    override func insertTab(_ sender: Any?) { window?.selectNextKeyView(sender) }
    override func insertBacktab(_ sender: Any?) { window?.selectPreviousKeyView(sender) }
}
