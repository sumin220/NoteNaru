import Foundation
@main struct Smoke {
    static func main() throws {
        let key = newPairingKey()
        precondition(key.count == 64)
        let directory = URL(fileURLWithPath: CommandLine.arguments[1])
        let relay = try Relay(directory: directory.appendingPathComponent("inbox").path)
        precondition(relay.status().id.isEmpty)
        let path = directory.appendingPathComponent("sample.pdf").path
        try Data("%PDF-1.7\noriginal".utf8).write(to: URL(fileURLWithPath: path))
        let digest = try fingerprint(path: path)
        precondition(digest == "f6edb37d1e9a988f0707d82bf7f2cf1ba57085d154fd34b57b62f9ca2da996d2")
        print("Swift → UniFFI → Rust key, hash and queue smoke passed")
    }
}
