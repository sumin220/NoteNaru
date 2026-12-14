import SwiftUI
import AppKit
import PDFKit
import UniformTypeIdentifiers

@MainActor @Observable
final class TransferModel {
    var address = UserDefaults.standard.string(forKey: "tabletAddress") ?? ""
    var pairingKey = PairingStore.load()
    var pairingCode = ""
    var connectionMessage = ""
    var file: URL?
    var preview: NSImage?
    var kind = ""
    var status = "태블릿을 연결하고 파일을 선택하세요"
    var busy = false
    var connected = false
    var transferID = UUID().uuidString
    var sentID = ""
    var showConnection = false
    var showFilePicker = false
    var failure = false
    var sentBytes: UInt64 = 0
    var totalBytes: UInt64 = 0
    var canResolve = false
    var canCancelPending = false
    var remoteState = ""
    var remoteID = ""
    private var polling = false
    private var staging: ClipboardStaging?
    private var stagedFile: URL?
    var sourceLabel: String { stagedFile == file && file != nil ? "클립보드 사진" : file?.lastPathComponent ?? "" }
    var selectionLocked: Bool {
        busy || !sentID.isEmpty || canResolve || canCancelPending || ["received", "ready", "preparing", "inserting"].contains(remoteState)
    }
    var canChangeSelection: Bool { !selectionLocked && !showConnection && !showFilePicker }

    func pasteImage(from board: NSPasteboard) {
        guard canChangeSelection else { return }
        do {
            let data = try ClipboardImage.png(from: board)
            if staging == nil { staging = try ClipboardStaging() }
            guard let staging else { return }
            let url = try staging.stage(data)
            do { try replaceSelection(url, staged: true) }
            catch { staging.remove(url); throw error }
        } catch {
            failure = true
            status = (error as? ClipboardImage.InputError)?.message ?? "사진을 임시 저장하지 못했습니다. 저장 공간을 확인하고 다시 붙여넣으세요."
        }
    }
    func clearSelection() {
        guard canChangeSelection else { return }
        staging?.remove(stagedFile); stagedFile = nil
        file = nil; preview = nil; kind = ""; totalBytes = 0; sentBytes = 0
        failure = false; status = "사진 또는 PDF를 선택하거나 클립보드 사진을 붙여넣으세요"
    }
    private func replaceSelection(_ url: URL, staged: Bool) throws {
        let selection = try SelectedFile.load(url)
        let previous = stagedFile
        kind = selection.kind; preview = selection.preview; file = url
        stagedFile = staged ? url : nil
        totalBytes = selection.bytes; sentBytes = 0; failure = false
        transferID = UUID().uuidString; sentID = ""
        status = "보낼 준비가 되었습니다"
        staging?.remove(previous)
    }

    func select(_ url: URL) {
        guard !selectionLocked else { return }
        do { try replaceSelection(url, staged: false) }
        catch {
            failure = true
            status = "파일을 열 수 없습니다. 정상적인 PNG·JPEG 사진 또는 잠기지 않은 원본 PDF를 선택하세요."
        }
    }

    func resolve() async {
        guard !busy, !remoteID.isEmpty else { return }
        let cancelPending = canCancelPending
        busy = true
        let a = address, k = pairingKey, id = remoteID
        do {
            _ = try await Task.detached { try resolveRemote(address: a, pairingKey: k, transferId: id) }.value
            sentID = ""; remoteID = ""; canResolve = false; canCancelPending = false; remoteState = ""; failure = false
            transferID = UUID().uuidString; sentBytes = 0
            status = cancelPending ? "대기 파일을 취소했습니다. 다른 파일을 보낼 수 있습니다." : "이전 전송을 해제했습니다. 파일을 다시 보낼 수 있습니다."
        } catch { failure = true; status = "전송 해제 실패: \(error)" }
        busy = false
    }
    func saveConnection() async {
        guard !busy else { return }
        let a = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let code = pairingCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !a.isEmpty, (!code.isEmpty || pairingKey.count == 64), code.isEmpty || (code.count == 8 && code.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) })) else {
            connectionMessage = "태블릿 주소와 8자리 연결 코드를 입력하세요"; return
        }
        busy = true; connectionMessage = "태블릿에 연결 중…"
        do {
            if !code.isEmpty {
                let secret = try await Task.detached { try pairDevice(address: a, code: code) }.value
                try PairingStore.save(secret)
                pairingKey = secret
            }
            address = a; UserDefaults.standard.set(a, forKey: "tabletAddress")
            pairingCode = ""; connectionMessage = ""; failure = false; showConnection = false
        } catch {
            connectionMessage = "연결하지 못했습니다. 주소와 코드를 확인하세요. 코드가 만료됐다면 태블릿에서 새로 만드세요."
        }
        busy = false
        if !showConnection { await refresh() }
    }
    func send() async {
        guard !selectionLocked, let file else { return }
        busy = true; sentBytes = 0; failure = false; status = "암호화해 전송 중…"
        let a = address, k = pairingKey, p = file.path, id = transferID
        let progressTask = Task { @MainActor in
            while !Task.isCancelled {
                let progress = sendProgress(transferId: id)
                if progress.totalBytes > 0 { sentBytes = progress.sentBytes; totalBytes = progress.totalBytes }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
        defer { progressTask.cancel() }
        do {
            let transfer = try await Task.detached { try sendFile(address: a, pairingKey: k, path: p, transferId: id) }.value
            sentID = id; connected = true; apply(transfer)
        } catch { failure = true; status = "전송을 마치지 못했습니다. 같은 Wi-Fi·태블릿 권한을 확인하고 재시도하세요. \(error)" }
        busy = false
    }
    func refresh() async {
        guard !polling, !busy, !address.isEmpty, pairingKey.count == 64 else { return }
        polling = true
        defer { polling = false }
        let a = address, k = pairingKey
        do {
            let t = try await Task.detached { try remoteStatus(address: a, pairingKey: k) }.value
            connected = true
            let observedAttemptEnded = remoteID == t.id && ["received", "preparing", "ready", "inserting"].contains(remoteState) && ["resolved", "display_confirmed_by_user", "returned_review_required"].contains(t.state)
            remoteID = t.id
            remoteState = t.state
            canResolve = !t.id.isEmpty && ["failed_review_required", "interrupted_review_required"].contains(t.state)
            canCancelPending = !t.id.isEmpty && ["received", "ready"].contains(t.state)
            let attemptFinished = t.id == sentID && !sentID.isEmpty && ["resolved", "display_confirmed_by_user", "returned_review_required"].contains(t.state)
            if !t.accessibilityReady && !attemptFinished {
                status = "태블릿 NoteNaru → 접근성 설정 열기 → NoteNaru 삽입을 켜세요. 수신한 파일은 유지됩니다."
                return
            }
            if attemptFinished || observedAttemptEnded || canResolve || canCancelPending || ["preparing", "inserting"].contains(t.state) || (!sentID.isEmpty && t.id == sentID) { apply(t) }
            else if file == nil { status = "태블릿 연결됨 · 사진 또는 PDF를 선택하세요" }
        } catch { connected = false; if !sentID.isEmpty { status = "연결이 끊겼습니다. 태블릿 앱과 같은 Wi-Fi를 확인하세요. 전송 상태를 다시 확인합니다." } }
    }
    private func apply(_ t: Transfer) {
        failure = false
        // Returning retires the attempt, not a claim of visual success. The relay
        // already allows a new explicit send after return. Never send automatically.
        if !sentID.isEmpty && t.id == sentID && ["resolved", "display_confirmed_by_user", "returned_review_required"].contains(t.state) {
            sentID = ""; transferID = UUID().uuidString; sentBytes = 0
        }
        remoteID = t.id
        remoteState = t.state
        canResolve = ["failed_review_required", "interrupted_review_required"].contains(t.state)
        canCancelPending = ["received", "ready"].contains(t.state)
        if !t.accessibilityReady && ["received", "ready"].contains(t.state) {
            status = "태블릿 NoteNaru에서 ‘접근성 설정 열기’ → ‘NoteNaru 삽입’을 켜세요. 파일은 수신되어 있습니다."
            return
        }
        switch t.state {
        case "preparing": status = "수신 완료 · 원본 검증·삽입 준비 중"
        case "received": status = "수신 완료 · 삽입 준비 중"
        case "ready": status = "\(t.message) · 태블릿에서 ‘\(t.kind == "pdf" ? "PDF" : "사진") 삽입’을 한 번 누르세요"
        case "inserting": status = "삼성노트에 삽입 중…"
        case "display_confirmed_by_user": status = "태블릿에서 실제 표시를 확인했습니다 · 위치·기존 내용 보존·자연스러움은 별도 확인 필요"
        case "resolved": status = "이전 전송을 해제했습니다. 파일을 다시 보낼 수 있습니다."
        case "returned_review_required": status = "같은 노트로 돌아왔습니다 · 실제 표시 결과는 노트에서 확인하세요"
        case "failed_review_required", "interrupted_review_required": failure = true; status = t.message + " · 결과 확인 후 아래에서 전송을 해제하면 다시 보낼 수 있습니다"
        default: status = t.message
        }
    }
}
