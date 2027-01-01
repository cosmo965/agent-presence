import Foundation
import Testing
@testable import PresenceCore

/// Stands in for the Discord app on a private socket, so tests never touch the real one.
private final class FakeDiscord: @unchecked Sendable {
    let directory: String
    private let listener: Int32
    private let lock = NSLock()
    private var frames: [[String: Any]] = []

    init(reply: @escaping @Sendable ([String: Any]) -> [(UInt32, [String: Any])]) {
        directory = "/tmp/ap-\(UUID().uuidString.prefix(8))"
        try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        listener = socket(AF_UNIX, SOCK_STREAM, 0)
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { target in
            Array("\(directory)/discord-ipc-0".utf8CString).withUnsafeBytes { target.copyMemory(from: $0) }
        }
        _ = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(listener, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        listen(listener, 1)
        Thread.detachNewThread { [self] in
            let fd = accept(listener, nil, nil)
            var on: Int32 = 1
            setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
            while let message = Self.read(fd) {
                lock.withLock { frames.append(message) }
                for (opcode, json) in reply(message) { Self.write(fd, opcode, json) }
            }
            close(fd)
        }
    }

    deinit { close(listener); try? FileManager.default.removeItem(atPath: directory) }

    var received: [[String: Any]] { lock.withLock { frames } }

    private static func read(_ fd: Int32) -> [String: Any]? {
        var header = [UInt32](repeating: 0, count: 2)
        guard recv(fd, &header, 8, MSG_WAITALL) == 8 else { return nil }
        var body = [UInt8](repeating: 0, count: Int(header[1]))
        guard recv(fd, &body, body.count, MSG_WAITALL) == body.count else { return nil }
        return try? JSONSerialization.jsonObject(with: Data(body)) as? [String: Any]
    }

    private static func write(_ fd: Int32, _ opcode: UInt32, _ json: [String: Any]) {
        let body = try! JSONSerialization.data(withJSONObject: json)
        let header = [opcode, UInt32(body.count)]
        _ = header.withUnsafeBytes { send(fd, $0.baseAddress, 8, 0) }
        _ = body.withUnsafeBytes { send(fd, $0.baseAddress, body.count, 0) }
    }
}

private let sample = Card(details: "Thinking", state: "my-game", startedAt: Date(timeIntervalSince1970: 1))

@Test func sendsAndClearsTheCard() throws {
    let discord = FakeDiscord { message in
        if message["v"] != nil { return [(1, ["cmd": "DISPATCH", "evt": "READY"])] }
        // A ping in between must be answered, not mistaken for the reply.
        return [(3, ["ping": 1]), (1, ["cmd": "SET_ACTIVITY", "nonce": message["nonce"] ?? ""])]
    }
    let client = DiscordClient(socketDirectory: discord.directory)
    try client.connect(clientID: "123")
    try client.setActivity(sample)
    try client.setActivity(nil)

    let sets = discord.received.filter { $0["cmd"] as? String == "SET_ACTIVITY" }.compactMap { $0["args"] as? [String: Any] }
    let activity = try #require(sets.first?["activity"] as? [String: Any])
    #expect(activity["details"] as? String == "Thinking")
    #expect((activity["timestamps"] as? [String: Int])?["start"] == 1000)
    #expect(sets.last?["activity"] is NSNull)
    #expect(client.isConnected)
}

@Test func reportsWhyDiscordRefused() {
    let discord = FakeDiscord { _ in [(2, ["code": 4000, "message": "Invalid Client ID"])] }
    let client = DiscordClient(socketDirectory: discord.directory)
    #expect(throws: DiscordError.rejected("Invalid Client ID")) { try client.connect(clientID: "1") }
    #expect(!client.isConnected)
}

@Test func missingDiscordIsNotACrash() {
    let client = DiscordClient(socketDirectory: "/tmp/no-such-folder")
    #expect(throws: DiscordError.notRunning) { try client.connect(clientID: "1") }
}

@Test func workerSendsOnceThenDisconnectsWhenTurnedOff() async throws {
    let fixture = try Fixture()
    try Data(#"{"pid":\#(getpid())}"#.utf8).write(to: fixture.store.userdata.appendingPathComponent("server-runtime.json"))
    let discord = FakeDiscord { message in
        message["v"] != nil ? [(1, ["evt": "READY"])] : [(1, ["nonce": message["nonce"] ?? ""])]
    }
    let worker = PresenceWorker(socketDirectory: discord.directory) { _ in ["working"] }
    var settings = PresenceSettings()
    settings.t3Home = fixture.home.path
    #expect(await worker.tick(settings).discord == .needsClientID)
    #expect(discord.received.isEmpty)

    settings.clientID = "123456789012345678"
    for _ in 0..<4 { #expect(await worker.tick(settings).discord == .connected) }
    let sets = discord.received.filter { $0["cmd"] as? String == "SET_ACTIVITY" }
    #expect(sets.count == 1) // unchanged cards are not resent
    let activity = try #require((sets.first?["args"] as? [String: Any])?["activity"] as? [String: Any])
    #expect(activity["state"] as? String == "Client work · GPT-5.5 · +2 agents")
    #expect((activity["assets"] as? [String: String])?["small_image"] == "working")

    settings.enabled = false
    let off = await worker.tick(settings)
    #expect(off.discord == .off && off.card == nil)
}
