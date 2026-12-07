import Foundation

// Replace only external I/O so the production TransferModel can be exercised
// without a tablet, a network listener, or changes to the user's Keychain.
struct Transfer {
    var id: String
    var state: String
    var accessibilityReady = true
    var message = "test"
    var kind = "image"
}
enum PairingStore {
    static var savedKey = ""
    static func load() -> String { "" }
    static func save(_ key: String) throws { savedKey = key }
}
enum Remote {
    static var status = Transfer(id: "", state: "")
    static var sentIDs: [String] = []
    static var failResolve = false
    static var failPairing = false
    static var pairingCalls = 0
}
func pairDevice(address: String, code: String) throws -> String {
    Remote.pairingCalls += 1
    assert(code == "ABCD2345")
    if Remote.failPairing { throw NSError(domain: "pairing", code: 1) }
    return String(repeating: "b", count: 64)
}
func remoteStatus(address: String, pairingKey: String) throws -> Transfer { Remote.status }
func resolveRemote(address: String, pairingKey: String, transferId: String) throws -> Transfer {
    if Remote.failResolve { throw NSError(domain: "test", code: 1) }
    Remote.status = Transfer(id: transferId, state: "resolved")
    return Remote.status
}
func sendFile(address: String, pairingKey: String, path: String, transferId: String) throws -> Transfer {
    Remote.sentIDs.append(transferId)
    Remote.status = Transfer(id: transferId, state: "ready")
    return Remote.status
}
func sendProgress(transferId: String) -> (sentBytes: UInt64, totalBytes: UInt64) { (0, 0) }

@main struct TransferModelTest {
    @MainActor static func main() async {
        for state in ["display_confirmed_by_user", "resolved", "returned_review_required"] {
            for accessibilityReady in [true, false] {
                let model = TransferModel()
                model.address = "test-tablet"
                model.pairingKey = String(repeating: "a", count: 64)
                model.file = URL(fileURLWithPath: "/selected-photo.png")
                model.kind = "image"
                model.totalBytes = 123
                await model.send()
                let firstID = model.transferID
                assert(model.sentID == firstID && !model.canResolve && model.canCancelPending && model.remoteState == "ready")
                Remote.status = Transfer(id: firstID, state: state, accessibilityReady: accessibilityReady)
                await model.refresh()
                assert(model.sentID.isEmpty && !model.canResolve && !model.canCancelPending && !model.busy)
                assert(model.transferID != firstID && model.sentBytes == 0)
                assert(model.file?.path == "/selected-photo.png" && model.kind == "image" && model.totalBytes == 123)
                let nextID = model.transferID
                let sendsBeforeRefresh = Remote.sentIDs.count
                await model.refresh()
                assert(model.transferID == nextID) // Repeated status must not rotate the ID.
                assert(Remote.sentIDs.count == sendsBeforeRefresh) // No automatic retry.
                await model.send()
                assert(Remote.sentIDs.suffix(2) == [firstID, nextID])
                assert(model.sentID == nextID && !model.canResolve && model.canCancelPending)
            }
        }

        let model = TransferModel()
        model.address = "test-tablet"
        model.pairingKey = String(repeating: "a", count: 64)
        model.file = URL(fileURLWithPath: "/selected.pdf")
        await model.send()
        let id = model.transferID
        for state in ["received", "preparing", "ready", "inserting", "failed_review_required", "interrupted_review_required"] {
            Remote.status = Transfer(id: id, state: state)
            await model.refresh()
            assert(model.sentID == id && model.transferID == id) // No automatic retry of uncertain insertion.
        }
        for state in ["resolved", "display_confirmed_by_user"] {
            Remote.status = Transfer(id: "another-transfer", state: state)
            await model.refresh()
            assert(model.sentID == id && model.transferID == id)
        }
        Remote.status = Transfer(id: id, state: "failed_review_required")
        await model.refresh()
        Remote.failResolve = true
        await model.resolve()
        assert(model.failure && model.sentID == id && model.transferID == id && model.canResolve)
        Remote.failResolve = false
        await model.resolve()
        assert(!model.failure && model.sentID.isEmpty && !model.canResolve && model.remoteID.isEmpty)
        assert(model.transferID != id && model.file?.path == "/selected.pdf")
        let pendingModel = TransferModel()
        pendingModel.address = "test-tablet"
        pendingModel.pairingKey = String(repeating: "a", count: 64)
        pendingModel.file = URL(fileURLWithPath: "/pending-photo.png")
        await pendingModel.send()
        assert(pendingModel.canCancelPending && !pendingModel.canResolve && !pendingModel.failure)
        await pendingModel.resolve()
        assert(!pendingModel.canCancelPending && !pendingModel.canResolve && pendingModel.remoteState.isEmpty)
        assert(pendingModel.sentID.isEmpty && pendingModel.status.contains("대기 파일을 취소"))

        let reopenedModel = TransferModel()
        reopenedModel.address = "test-tablet"
        reopenedModel.pairingKey = String(repeating: "a", count: 64)
        reopenedModel.file = URL(fileURLWithPath: "/next-photo.png")
        Remote.status = Transfer(id: "observed-transfer", state: "inserting")
        await reopenedModel.refresh()
        assert(reopenedModel.status.contains("삽입 중"))
        Remote.status = Transfer(id: "observed-transfer", state: "returned_review_required")
        await reopenedModel.refresh()
        assert(reopenedModel.status.contains("같은 노트로 돌아왔습니다"))
        assert(reopenedModel.sentID.isEmpty && !reopenedModel.canResolve)
        reopenedModel.status = "보낼 준비가 되었습니다"
        await reopenedModel.refresh()
        assert(reopenedModel.status == "보낼 준비가 되었습니다")

        let pairingModel = TransferModel()
        pairingModel.showConnection = true
        pairingModel.address = "test-tablet"
        pairingModel.pairingCode = "ABCD2345"
        Remote.failPairing = true
        await pairingModel.saveConnection()
        assert(pairingModel.showConnection && pairingModel.pairingKey.isEmpty && !pairingModel.busy)
        assert(PairingStore.savedKey.isEmpty && !pairingModel.connectionMessage.isEmpty)
        Remote.failPairing = false
        await pairingModel.saveConnection()
        assert(!pairingModel.showConnection && pairingModel.pairingCode.isEmpty)
        assert(pairingModel.pairingKey == String(repeating: "b", count: 64))
        assert(PairingStore.savedKey == pairingModel.pairingKey) // Save the exchanged key, never the short code.
        let calls = Remote.pairingCalls
        pairingModel.showConnection = true
        pairingModel.address = "new-address"
        await pairingModel.saveConnection()
        assert(!pairingModel.showConnection && Remote.pairingCalls == calls) // Address update reuses saved pairing.
        print("TransferModel: tablet acknowledgement/release, same-file resend, fresh IDs, uncertain-state guards and resolve failure passed")
    }
}
