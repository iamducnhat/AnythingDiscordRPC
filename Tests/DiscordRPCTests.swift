import Darwin
import Foundation
import XCTest
@testable import AnythingDiscordRPC

final class DiscordRPCTests: XCTestCase {
    func testFragmentedHandshakeActivityPingAndReconnect() async throws {
        let server = try DiscordRPCFixtureServer()
        defer { server.stop() }
        let client = DiscordRPCClient(socketPaths: [server.socketPath])

        try await client.connect(applicationID: "345229890980937739")
        try await client.checkSocket()

        let activity = DiscordActivity(
            displayName: "Fixture title",
            details: "Fixture track",
            state: "Fixture artist",
            activityType: 2,
            statusDisplayType: 1,
            detailsURL: "https://music.example/track/42",
            stateURL: "https://music.example/artist/fixture",
            startTimestamp: 1_700_000_000,
            endTimestamp: 1_700_000_240,
            largeImageKey: "https://media.example/fixture_cover.png",
            largeImageText: "Fixture album",
            largeImageLinkURL: "https://music.example/album/42",
            buttons: [
                DiscordActivityButton(label: "Open in Apple Music", url: "https://music.example/track/42"),
                DiscordActivityButton(label: "View Artist", url: "https://music.example/artist/fixture")
            ]
        )
        try await client.setActivity(activity)
        XCTAssertEqual(server.lastActivityObject?["name"] as? String, "Fixture title")
        XCTAssertEqual(server.lastActivityObject?["details"] as? String, "Fixture track")
        XCTAssertEqual(server.lastActivityObject?["details_url"] as? String, "https://music.example/track/42")
        XCTAssertEqual(server.lastActivityObject?["state_url"] as? String, "https://music.example/artist/fixture")
        XCTAssertEqual(server.lastActivityObject?["type"] as? Int, 2)
        XCTAssertEqual(server.lastActivityObject?["status_display_type"] as? Int, 1)
        XCTAssertEqual(server.lastActivityObject?["assets"] as? [String: String], [
            "large_image": "https://media.example/fixture_cover.png",
            "large_text": "Fixture album",
            "large_url": "https://music.example/album/42"
        ])
        XCTAssertEqual(server.lastActivityObject?["buttons"] as? [[String: String]], [
            ["label": "Open in Apple Music", "url": "https://music.example/track/42"],
            ["label": "View Artist", "url": "https://music.example/artist/fixture"]
        ])

        try await client.setActivity(DiscordActivity(displayName: "Apple Music", details: "Another track", activityType: 2))
        XCTAssertNotNil(server.lastActivityObject)
        XCTAssertNil(server.lastActivityObject?["assets"])

        try await client.clearActivity()
        XCTAssertTrue(server.lastActivityWasCleared)

        XCTAssertTrue(server.sendPing())
        XCTAssertTrue(server.waitForPong(timeout: 3))
        server.dropActiveConnection()

        let disconnected = await waitUntilDisconnected(client, timeout: 3)
        XCTAssertTrue(disconnected)

        try await client.connect(applicationID: "345229890980937739")
        try await client.checkConnection()
        await client.disconnect()
        XCTAssertTrue(server.waitForAcceptedConnections(2, timeout: 3))
    }

    func testChessPackagesSendOnlyTheNameAndOptionalBoardOverIPC() async throws {
        let server = try DiscordRPCFixtureServer()
        defer { server.stop() }
        let client = DiscordRPCClient(socketPaths: [server.socketPath])
        try await client.connect(applicationID: "345229890980937739")

        let position = "K7/8/8/8/8/8/8/7k"
        for name in ["Chess.com", "Chess.com - Chrome"] {
            let file = try XCTUnwrap(Bundle(for: Self.self).url(
                forResource: name, withExtension: "discordrpc", subdirectory: "Examples"
            ))
            let profile = try PresenceConfiguration.load(from: file)
            for hasPosition in [true, false] {
                var url = "https://www.chess.com/game/live/123456789?ref=private"
                if hasPosition { url += "&fen=\(position)+b+-+-+4+25" }
                let snapshot = LivePresenceSnapshot(values: ["url": url], duration: nil, position: nil, isActive: true)
                let card = try XCTUnwrap(profile.makeActivity(using: snapshot, safariBoardPosition: { _ in nil }))
                try await client.setActivity(card)
                let payload = try XCTUnwrap(server.lastActivityObject)
                var fields: Set<String> = ["name", "type", "status_display_type"]
                if hasPosition {
                    fields.insert("assets")
                    let assets = try XCTUnwrap(payload["assets"] as? [String: String])
                    XCTAssertEqual(Set(assets.keys), ["large_image"])
                    let image = try XCTUnwrap(assets["large_image"].flatMap(URL.init(string:)))
                    XCTAssertEqual(image.host, "chessvg.com")
                    XCTAssertEqual(image.path, "/b/\(position).png")
                    XCTAssertFalse(image.absoluteString.contains("123456789"))
                    XCTAssertFalse(image.absoluteString.contains("private"))
                }
                XCTAssertEqual(Set(payload.keys), fields)
                XCTAssertEqual(payload["name"] as? String, "Chess.com")
                XCTAssertEqual(payload["type"] as? Int, 0)
                XCTAssertEqual(payload["status_display_type"] as? Int, 0)
            }
        }
        try await client.clearActivity()
        XCTAssertTrue(server.lastActivityWasCleared)
        await client.disconnect()
    }

    func testActivityTimestampEquivalenceUsesTwoSecondTolerance() {
        let first = DiscordActivity(details: "Song", startTimestamp: 100, endTimestamp: 200)
        let second = DiscordActivity(details: "Song", startTimestamp: 102, endTimestamp: 198)
        let third = DiscordActivity(details: "Song", startTimestamp: 103, endTimestamp: 200)

        XCTAssertTrue(first.isEquivalent(to: second))
        XCTAssertFalse(first.isEquivalent(to: third))
    }

    func testStatusDisplayAndActivityURLsRoundTripThroughProfile() throws {
        let configuration = PresenceConfiguration(
            name: "Custom Presence",
            applicationID: "345229890980937739",
            source: .static,
            activityType: .listening,
            statusDisplay: .details,
            displayName: "Custom title",
            details: "Listening to a track",
            state: "An artist",
            detailsURL: "https://music.example/track/42",
            stateURL: "https://music.example/artist/fixture",
            largeImageURL: "https://media.example/cover.png",
            smallImageKey: "small-icon"
        )

        let encoded = try configuration.encoded()
        let decoded = try JSONDecoder().decode(PresenceConfiguration.self, from: encoded)
        let activity = try XCTUnwrap(decoded.makeActivity(using: nil))

        XCTAssertEqual(decoded.statusDisplay, .details)
        XCTAssertEqual(activity.displayName, "Custom title")
        XCTAssertEqual(activity.largeImageKey, "https://media.example/cover.png")
        XCTAssertEqual(activity.smallImageKey, "small-icon")
        XCTAssertEqual(activity.statusDisplayType, 2)
        XCTAssertEqual(activity.detailsURL, "https://music.example/track/42")
        XCTAssertEqual(activity.stateURL, "https://music.example/artist/fixture")
        XCTAssertEqual(PresenceStatusDisplay.allCases.map(\.discordValue), [0, 1, 2])

        var legacyObject = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        legacyObject.removeValue(forKey: "statusDisplay")
        legacyObject.removeValue(forKey: "displayName")
        legacyObject.removeValue(forKey: "largeImageURL")
        legacyObject.removeValue(forKey: "detailsURL")
        legacyObject.removeValue(forKey: "stateURL")
        let legacyData = try JSONSerialization.data(withJSONObject: legacyObject)
        let legacyConfiguration = try JSONDecoder().decode(PresenceConfiguration.self, from: legacyData)
        XCTAssertNil(legacyConfiguration.statusDisplay)
        XCTAssertNil(legacyConfiguration.displayName)
        XCTAssertNil(legacyConfiguration.largeImageURL)
        XCTAssertNil(legacyConfiguration.detailsURL)
        XCTAssertNil(legacyConfiguration.stateURL)
    }

    func testActivityURLsRequireHTTPSAndRespectDiscordLengthLimit() {
        let insecure = PresenceConfiguration(
            name: "Invalid URL",
            applicationID: "345229890980937739",
            source: .static,
            detailsURL: "http://music.example/track/42"
        )
        XCTAssertThrowsError(try insecure.validate()) {
            XCTAssertEqual($0 as? PresenceConfigurationError, .invalidActivityURL("detailsURL"))
        }

        let oversized = PresenceConfiguration(
            name: "Oversized URL",
            applicationID: "345229890980937739",
            source: .static,
            stateURL: "https://music.example/" + String(repeating: "a", count: 240)
        )
        XCTAssertThrowsError(try oversized.validate()) {
            XCTAssertEqual($0 as? PresenceConfigurationError, .invalidActivityURL("stateURL"))
        }
    }

    func testImageCanUseAKeyOrHTTPSURL() throws {
        var configuration = PresenceConfiguration(
            name: "Artwork",
            applicationID: "345229890980937739",
            source: .static,
            largeImageKey: "registered-artwork",
            largeImageURL: "https://media.example/artwork.png"
        )
        XCTAssertThrowsError(try configuration.validate()) {
            XCTAssertEqual($0 as? PresenceConfigurationError, .conflictingImages("large"))
        }

        configuration.largeImageKey = nil
        configuration.largeImageURL = "file:///tmp/artwork.png"
        XCTAssertThrowsError(try configuration.validate()) {
            XCTAssertEqual($0 as? PresenceConfigurationError, .invalidActivityURL("largeImageURL"))
        }
    }

    private func waitUntilDisconnected(_ client: DiscordRPCClient, timeout: TimeInterval) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            do {
                try await client.checkSocket()
                try? await Task.sleep(for: .milliseconds(20))
            } catch {
                return true
            }
        }
        return false
    }
}

private final class DiscordRPCFixtureServer {
    private enum Opcode: UInt32 {
        case handshake = 0
        case frame = 1
        case ping = 3
        case pong = 4
    }

    let socketPath: String

    private let listener: Int32
    private let queue = DispatchQueue(label: "DiscordRPCFixtureServer")
    private let lock = NSLock()
    private let acceptedConnection = DispatchSemaphore(value: 0)
    private let receivedPong = DispatchSemaphore(value: 0)
    private var activeClient: Int32 = -1
    private var acceptedCount = 0
    private var latestActivity: [String: Any]?
    private var latestActivityWasCleared = false
    private var stopped = false

    var lastActivityObject: [String: Any]? {
        lock.lock()
        defer { lock.unlock() }
        return latestActivity
    }

    var lastActivityWasCleared: Bool {
        lock.lock()
        defer { lock.unlock() }
        return latestActivityWasCleared
    }

    init() throws {
        socketPath = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .path
        listener = socket(AF_UNIX, SOCK_STREAM, 0)
        guard listener >= 0 else { throw Self.posixError() }

        var noSignal: Int32 = 1
        _ = setsockopt(listener, SOL_SOCKET, SO_NOSIGPIPE, &noSignal, socklen_t(MemoryLayout<Int32>.size))

        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        let pathBytes = socketPath.utf8CString
        let pathCapacity = MemoryLayout.size(ofValue: address.sun_path)
        guard pathBytes.count <= pathCapacity else { throw DiscordRPCFixtureError.socketPathTooLong }
        withUnsafeMutablePointer(to: &address.sun_path) { destination in
            pathBytes.withUnsafeBufferPointer { source in
                _ = memcpy(destination, source.baseAddress!, source.count)
            }
        }

        let bindResult = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(listener, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bindResult == 0, listen(listener, 4) == 0 else {
            let error = Self.posixError()
            close(listener)
            throw error
        }

        queue.async { [weak self] in self?.acceptLoop() }
    }

    func stop() {
        lock.lock()
        guard !stopped else {
            lock.unlock()
            return
        }
        stopped = true
        let client = activeClient
        lock.unlock()

        _ = shutdown(listener, SHUT_RDWR)
        close(listener)
        if client >= 0 { _ = shutdown(client, SHUT_RDWR) }
        _ = unlink(socketPath)
    }

    func waitForAcceptedConnections(_ count: Int, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            lock.lock()
            let isAccepted = acceptedCount >= count
            lock.unlock()
            if isAccepted { return true }
            _ = acceptedConnection.wait(timeout: .now() + .milliseconds(20))
        }
        return false
    }

    func sendPing() -> Bool {
        lock.lock()
        let client = activeClient
        lock.unlock()
        guard client >= 0 else { return false }
        return sendFrame(opcode: .ping, payload: Data("fixture-ping".utf8), to: client, fragmented: true)
    }

    func waitForPong(timeout: TimeInterval) -> Bool {
        receivedPong.wait(timeout: .now() + timeout) == .success
    }

    func dropActiveConnection() {
        lock.lock()
        let client = activeClient
        lock.unlock()
        if client >= 0 { _ = shutdown(client, SHUT_RDWR) }
    }

    private func acceptLoop() {
        while true {
            let client = accept(listener, nil, nil)
            guard client >= 0 else { return }

            var noSignal: Int32 = 1
            _ = setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &noSignal, socklen_t(MemoryLayout<Int32>.size))
            lock.lock()
            activeClient = client
            acceptedCount += 1
            lock.unlock()
            acceptedConnection.signal()

            serve(client)

            lock.lock()
            if activeClient == client { activeClient = -1 }
            lock.unlock()
            _ = shutdown(client, SHUT_RDWR)
            close(client)
        }
    }

    private func serve(_ client: Int32) {
        guard let handshake = readFrame(from: client), handshake.opcode == .handshake else { return }
        _ = sendFrame(opcode: .frame, payload: Data(#"{"cmd":"DISPATCH","evt":"READY","data":{"v":1}}"#.utf8), to: client, fragmented: true)

        while let frame = readFrame(from: client) {
            switch frame.opcode {
            case .pong:
                if frame.payload == Data("fixture-ping".utf8) { receivedPong.signal() }
            case .frame:
                handleCommand(frame.payload, client: client)
            default:
                break
            }
        }
    }

    private func handleCommand(_ payload: Data, client: Int32) {
        guard let request = try? JSONSerialization.jsonObject(with: payload) as? [String: Any],
              request["cmd"] as? String == "SET_ACTIVITY",
              let nonce = request["nonce"] as? String,
              let arguments = request["args"] as? [String: Any] else {
            return
        }

        let activity = arguments["activity"] as? [String: Any]
        lock.lock()
        latestActivity = activity
        latestActivityWasCleared = activity == nil
        lock.unlock()

        let response: [String: Any] = ["cmd": "SET_ACTIVITY", "data": NSNull(), "evt": NSNull(), "nonce": nonce]
        guard let responseData = try? JSONSerialization.data(withJSONObject: response, options: [.sortedKeys]) else { return }
        _ = sendFrame(opcode: .frame, payload: responseData, to: client, fragmented: true)
    }

    private func readFrame(from client: Int32) -> (opcode: Opcode, payload: Data)? {
        guard let header = readExactly(8, from: client),
              let opcodeValue = header.readUInt32(at: 0),
              let length = header.readUInt32(at: 4),
              let opcode = Opcode(rawValue: opcodeValue),
              length <= 1_048_576,
              let payload = readExactly(Int(length), from: client) else {
            return nil
        }
        return (opcode, payload)
    }

    private func readExactly(_ length: Int, from client: Int32) -> Data? {
        var bytes = [UInt8](repeating: 0, count: length)
        var offset = 0
        while offset < length {
            let count = bytes.withUnsafeMutableBytes { buffer in
                recv(client, buffer.baseAddress!.advanced(by: offset), length - offset, 0)
            }
            guard count > 0 else { return nil }
            offset += count
        }
        return Data(bytes)
    }

    @discardableResult
    private func sendFrame(opcode: Opcode, payload: Data, to client: Int32, fragmented: Bool) -> Bool {
        var bytes: [UInt8] = []
        bytes.append(contentsOf: opcode.rawValue.littleEndianBytes)
        bytes.append(contentsOf: UInt32(payload.count).littleEndianBytes)
        bytes.append(contentsOf: payload)

        var offset = 0
        while offset < bytes.count {
            let count = fragmented ? min(2, bytes.count - offset) : bytes.count - offset
            let sent = bytes.withUnsafeBytes { buffer in
                Darwin.send(client, buffer.baseAddress!.advanced(by: offset), count, 0)
            }
            guard sent > 0 else { return false }
            offset += sent
            if fragmented { usleep(500) }
        }
        return true
    }

    private static func posixError() -> NSError {
        NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
    }
}

private enum DiscordRPCFixtureError: Error {
    case socketPathTooLong
}

private extension UInt32 {
    var littleEndianBytes: [UInt8] {
        [UInt8(truncatingIfNeeded: self), UInt8(truncatingIfNeeded: self >> 8),
         UInt8(truncatingIfNeeded: self >> 16), UInt8(truncatingIfNeeded: self >> 24)]
    }
}

private extension Data {
    func readUInt32(at offset: Int) -> UInt32? {
        guard count >= offset + 4 else { return nil }
        return UInt32(self[offset])
            | UInt32(self[offset + 1]) << 8
            | UInt32(self[offset + 2]) << 16
            | UInt32(self[offset + 3]) << 24
    }
}
