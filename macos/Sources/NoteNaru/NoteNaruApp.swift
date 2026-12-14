import SwiftUI
import AppKit
import UniformTypeIdentifiers

@main
struct NoteNaruApp: App {
    @State private var model = TransferModel()
    init() {
        // Optional initial provisioning for local device development. Never receives files.
        let args = CommandLine.arguments
        if args.count == 3 && args[1] == "--configure-pairing" {
            let key = String(data: FileHandle.standardInput.readDataToEndOfFile(), encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard key.count == 64, key.allSatisfy({ $0.isHexDigit }) else {
                FileHandle.standardError.write(Data("Invalid pairing key\n".utf8)); exit(2)
            }
            do {
                try PairingStore.save(key)
                UserDefaults.standard.set(args[2], forKey: "tabletAddress")
                print("Initial pairing stored in Keychain")
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("Keychain setup failed: \(error)\n".utf8)); exit(3)
            }
        }
    }
    var body: some Scene {
        // A menu-bar popover disappears when Finder becomes active. Keep the
        // drop target and all modal presentations in one ordinary app window.
        Window("NoteNaru", id: "transfer") { TransferView(model: model).tint(NoteNaruStyle.ink) }
            .defaultSize(width: 420, height: 620).windowResizability(.contentSize)
            .commands { CommandGroup(replacing: .newItem) { TransferActions(model: model) } }
        MenuBarExtra("NoteNaru", systemImage: "paperplane") { TransferMenu(model: model) }
    }
}
struct TransferMenu: View {
    @Bindable var model: TransferModel

    var body: some View {
        Label(model.connected ? "태블릿 연결됨" : "태블릿 연결 대기", systemImage: model.connected ? "checkmark.circle" : "wifi")
        Divider()
        TransferActions(model: model)
        Divider()
        Button("NoteNaru 종료") { NSApp.terminate(nil) }
    }
}
struct TransferActions: View {
    @Environment(\.openWindow) private var openWindow
    @Bindable var model: TransferModel

    var body: some View {
        Button("전송 창 열기") { showTransferWindow() }
        Button("파일 선택…") {
            showTransferWindow()
            model.showFilePicker = true
        }.keyboardShortcut("o").disabled(model.selectionLocked || model.showConnection)
        Button("연결 설정…") {
            showTransferWindow()
            model.showConnection = true
        }.disabled(model.busy || model.showFilePicker)
    }

    private func showTransferWindow() {
        openWindow(id: "transfer")
        NSApp.activate()
    }
}
enum NoteNaruStyle {
    static let ink = Color(red: 45 / 255, green: 91 / 255, blue: 219 / 255)
    static let darkInk = Color(red: 175 / 255, green: 194 / 255, blue: 255 / 255)
}
struct TransferView: View {
    @Bindable var model: TransferModel
    @State private var isDropTargeted = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    private var readableInk: Color { colorScheme == .dark ? NoteNaruStyle.darkInk : NoteNaruStyle.ink }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("NoteNaru").font(.system(size: 20, weight: .semibold))
                    Text("맥의 자료를, 쓰던 노트에.").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "paperplane.fill").font(.title2).foregroundStyle(readableInk)
            }
            HStack {
                Image(systemName: "ipad.landscape").font(.title2).foregroundStyle(readableInk)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Galaxy Tab").font(.headline)
                    Label(model.connected ? "연결됨" : "연결을 확인해 주세요", systemImage: model.connected ? "checkmark.circle.fill" : "wifi.exclamationmark")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("연결 설정") { model.showConnection = true }.buttonStyle(.link)
                    .tint(readableInk)
                    .disabled(model.busy || model.showFilePicker)
            }.font(.subheadline).padding(12).background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
            VStack(spacing: 14) {
                if let preview = model.preview {
                    Image(nsImage: preview).resizable().scaledToFit().frame(height: 168).accessibilityLabel("선택 파일 미리보기")
                } else {
                    Image(systemName: "doc.badge.plus").font(.system(size: 44, weight: .light)).foregroundStyle(.secondary).frame(height: 120)
                }
                if model.file != nil {
                    Text(model.sourceLabel).font(.headline).lineLimit(2)
                    Text("\(model.kind) · \(ByteCountFormatter.string(fromByteCount: Int64(model.totalBytes), countStyle: .file))").font(.subheadline).foregroundStyle(.secondary)
                } else {
                    Text("사진 한 장 또는 원본 PDF").font(.headline)
                }
                Button(model.file == nil ? "파일 선택…" : "다른 파일 선택…") { model.showFilePicker = true }.tint(readableInk).disabled(model.selectionLocked)
                Button("클립보드에서 붙여넣기") { model.pasteImage(from: ClipboardPasteboard.explicitPaste()) }
                    .tint(readableInk).disabled(!model.canChangeSelection)
                if model.file != nil {
                    Button("선택 지우기") { model.clearSelection() }.font(.caption).disabled(!model.canChangeSelection)
                }
                Text(isDropTargeted ? "여기에 놓아 선택하세요" : "Finder에서 사진·PDF를 이곳으로 끌어다 놓으세요")
                    .font(.caption).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity).padding(20).background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(isDropTargeted ? readableInk : Color.primary.opacity(0.12), style: StrokeStyle(lineWidth: isDropTargeted ? 2 : 1, dash: model.file == nil ? [5, 4] : [])) }
                .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
                    guard let provider = providers.first, model.canChangeSelection else { return false }
                    _ = provider.loadObject(ofClass: URL.self) { url, _ in if let url { Task { @MainActor in model.select(url) } } }
                    return true
                }
            VStack(alignment: .leading, spacing: 10) {
                if model.busy && (model.canCancelPending || model.canResolve) {
                    HStack { ProgressView().controlSize(.small); Text("이전 전송을 해제하는 중…").font(.subheadline) }
                } else if model.busy {
                    ProgressView(value: Double(model.sentBytes), total: Double(max(1, model.totalBytes)))
                    Text("\(model.totalBytes == 0 ? 0 : Int(100 * model.sentBytes / model.totalBytes))% · \(ByteCountFormatter.string(fromByteCount: Int64(model.sentBytes), countStyle: .file)) / \(ByteCountFormatter.string(fromByteCount: Int64(model.totalBytes), countStyle: .file))").font(.caption).monospacedDigit()
                }
                Label(model.status, systemImage: model.failure ? "exclamationmark.circle" : "info.circle")
                    .id(model.status).transition(.opacity)
                    .font(.subheadline).foregroundStyle(model.failure ? .orange : .secondary).fixedSize(horizontal: false, vertical: true)
                if model.canResolve {
                    Text("삽입을 시도했다면 노트의 실제 결과부터 확인하세요. 해제는 삽입을 취소하거나 되돌리지 않습니다.").font(.caption)
                    Button("결과 확인 · 이전 전송 해제") { Task { await model.resolve() } }.tint(readableInk).disabled(model.busy)
                }
                if model.canCancelPending {
                    Button("대기 파일 취소") { Task { await model.resolve() } }.font(.caption).tint(readableInk).disabled(model.busy)
                }
                Button { Task { await model.send() } } label: {
                    Text(model.remoteState == "ready" ? "전송 완료 · 갤탭에서 삽입 대기" : ["received", "preparing"].contains(model.remoteState) ? "전송 완료 · 갤탭에서 준비 중" : model.remoteState == "inserting" ? "삼성노트에 삽입 중" : model.canResolve ? "결과 확인 필요" : model.failure ? "전송 재시도" : "태블릿으로 보내기").frame(maxWidth: .infinity)
                }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled(model.file == nil || model.busy || model.address.isEmpty || model.pairingKey.count != 64 || !model.sentID.isEmpty || model.canResolve || model.canCancelPending || ["preparing", "inserting"].contains(model.remoteState))
            }
            Text("같은 Wi-Fi · 직접 암호화 전송\n사진은 현재 쪽에, PDF는 삼성노트 기본 가져오기 위치에 추가합니다.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }.background(ClipboardPasteTarget { model.pasteImage(from: ClipboardPasteboard.explicitPaste()) })
            .padding(22).frame(width: 420).fixedSize(horizontal: false, vertical: true).background(Color(nsColor: .windowBackgroundColor))
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: model.status)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: model.busy)
            .fileImporter(isPresented: $model.showFilePicker, allowedContentTypes: [.png, .jpeg, .pdf]) { result in
                switch result {
                case .success(let url): model.select(url)
                case .failure(let error):
                    if (error as NSError).code != NSUserCancelledError {
                        model.failure = true
                        model.status = "파일 선택 창을 열지 못했습니다. 다시 시도하거나 Finder에서 파일을 끌어다 놓으세요."
                    }
                }
            }
            .sheet(isPresented: $model.showConnection) { ConnectionView(model: model) }
            .task { while !Task.isCancelled { await model.refresh(); try? await Task.sleep(for: .seconds(2)) } }
    }
}
struct ConnectionView: View {
    @Bindable var model: TransferModel
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("갤탭과 연결하기").font(.title2.bold())
            Text("태블릿 NoteNaru에서 ‘연결 코드 만들기’를 누른 뒤 주소와 8자리 코드를 입력하세요. 다음부터는 자동으로 연결됩니다.")
            Text("연결 코드").font(.subheadline.weight(.medium))
            PairingCodeField(code: $model.pairingCode)
            Text("영문 대문자와 숫자 8자리 · 전체 붙여넣기 가능").font(.caption).foregroundStyle(.secondary)
            Text("갤탭 주소").font(.subheadline.weight(.medium))
            TextField("예: 192.168.1.10:8733", text: $model.address).accessibilityLabel("갤탭 주소")
            if model.pairingKey.count == 64 {
                Text("같은 태블릿의 주소만 바뀌었다면 코드는 비워 두세요.").font(.caption).foregroundStyle(.secondary)
            }
            if !model.connectionMessage.isEmpty {
                Text(model.connectionMessage).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button("닫기") { model.showConnection = false }.keyboardShortcut(.cancelAction).disabled(model.busy)
                Spacer()
                if model.busy { ProgressView().controlSize(.small) }
                Button("연결") { Task { await model.saveConnection() } }.buttonStyle(.borderedProminent).disabled(model.busy)
            }
        }.textFieldStyle(.roundedBorder).padding(24).frame(width: 420)
    }
}
