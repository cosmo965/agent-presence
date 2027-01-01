import Foundation

public enum DiscordError: Error, Equatable {
    case notRunning
    case disconnected
    case rejected(String)
}

/// Talks to the Discord desktop app over its local socket. Not thread-safe; PresenceWorker owns it.
final class DiscordClient {
    private enum Opcode: UInt32 { case handshake = 0, frame, close, ping, pong }

    private var socketFD: Int32 = -1
    private let socketDirectory: String

    init(socketDirectory: String = NSTemporaryDirectory()) {
        self.socketDirectory = socketDirectory
    }

    deinit { disconnect() }

    var isConnected: Bool { socketFD >= 0 }

    func connect(clientID: String) throws {
        disconnect()
        for index in 0..<10 {
            if let fd = Self.openSocket((socketDirectory as NSString).appendingPathComponent("discord-ipc-\(index)")) {
                socketFD = fd
                break
            }
        }
        guard isConnected else { throw DiscordError.notRunning }
        try send(.handshake, ["v": 1, "client_id": clientID])
        _ = try receive { $0["evt"] as? String == "READY" }
    }

    /// Sets the card, or clears it when nil. Throws if Discord refuses it.
    func setActivity(_ card: Card?) throws {
        let nonce = UUID().uuidString
        let activity: Any = card?.payload ?? NSNull()
        try send(.frame, [
            "cmd": "SET_ACTIVITY", "nonce": nonce,
            "args": ["pid": Int(getpid()), "activity": activity],
        ])
        let reply = try receive { $0["nonce"] as? String == nonce }
        if reply["evt"] as? String == "ERROR" {
            throw DiscordError.rejected((reply["data"] as? [String: Any])?["message"] as? String ?? "Unknown error")
        }
    }

    /// Notices a Discord that quit, and answers pings that arrived between updates.
    func checkConnection() throws {
        while isConnected {
            var poller = pollfd(fd: socketFD, events: Int16(POLLIN), revents: 0)
            guard poll(&poller, 1, 0) > 0 else { return }
            _ = try readFrame()
        }
    }

    /// Discord removes the card when the socket closes.
    func disconnect() {
        if socketFD >= 0 { close(socketFD) }
        socketFD = -1
    }

    // MARK: Framing: opcode and length as little-endian UInt32, then JSON

    private func receive(until matches: ([String: Any]) -> Bool) throws -> [String: Any] {
        for _ in 0..<20 {
            if let message = try readFrame(), matches(message) { return message }
        }
        disconnect()
        throw DiscordError.disconnected
    }

    private func readFrame() throws -> [String: Any]? {
        let header = try read(8)
        func word(_ offset: Int) -> UInt32 {
            (0..<4).reduce(0) { $0 | UInt32(header[offset + $1]) << (8 * UInt32($1)) }
        }
        let length = Int(word(4))
        guard length <= 1 << 20 else {
            disconnect()
            throw DiscordError.disconnected
        }
        let message = try JSONSerialization.jsonObject(with: Data(read(length))) as? [String: Any] ?? [:]
        switch Opcode(rawValue: word(0)) {
        case .close:
            disconnect()
            throw DiscordError.rejected(message["message"] as? String ?? "Discord closed the connection")
        case .ping:
            try send(.pong, message)
            return nil
        default:
            return message
        }
    }

    private func send(_ opcode: Opcode, _ json: [String: Any]) throws {
        let body = try JSONSerialization.data(withJSONObject: json)
        var bytes: [UInt8] = []
        for value in [opcode.rawValue, UInt32(body.count)] {
            withUnsafeBytes(of: value.littleEndian) { bytes.append(contentsOf: $0) }
        }
        bytes.append(contentsOf: body)
        var sent = 0
        while sent < bytes.count {
            let count = bytes[sent...].withUnsafeBytes { write(socketFD, $0.baseAddress, $0.count) }
            guard count > 0 else {
                disconnect()
                throw DiscordError.disconnected
            }
            sent += count
        }
    }

    private func read(_ count: Int) throws -> [UInt8] {
        var buffer = [UInt8](repeating: 0, count: count)
        var filled = 0
        while filled < count {
            let got = buffer[filled...].withUnsafeMutableBytes { Darwin.read(socketFD, $0.baseAddress, $0.count) }
            guard got > 0 else {
                disconnect()
                throw DiscordError.disconnected
            }
            filled += got
        }
        return buffer
    }

    private static func openSocket(_ path: String) -> Int32? {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8CString)
        guard bytes.count <= MemoryLayout.size(ofValue: address.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &address.sun_path) { target in
            bytes.withUnsafeBytes { target.copyMemory(from: $0) }
        }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        // A Discord that stops answering must not hang us or kill us with SIGPIPE.
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        var timeout = timeval(tv_sec: 5, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        let result = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard result == 0 else {
            close(fd)
            return nil
        }
        return fd
    }
}
