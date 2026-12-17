import Foundation
@preconcurrency import Network

struct DiscordActivityButton: Codable, Sendable, Equatable {
    var label: String
    var url: String
}

struct DiscordActivity: Codable, Sendable, Equatable {
    var displayName: String?
    var details: String?
    var state: String?
    var activityType: Int?
    var statusDisplayType: Int?
    var detailsURL: String?
    var stateURL: String?
    var startTimestamp: Int64?
    var endTimestamp: Int64?
    var largeImageKey: String?
    var largeImageText: String?
    var largeImageLinkURL: String?
    var smallImageKey: String?
    var smallImageText: String?
    var buttons: [DiscordActivityButton]?

    init(
        displayName: String? = nil,
        details: String? = nil,
        state: String? = nil,
        activityType: Int? = nil,
        statusDisplayType: Int? = nil,
        detailsURL: String? = nil,
        stateURL: String? = nil,
        startTimestamp: Int64? = nil,
        endTimestamp: Int64? = nil,
        largeImageKey: String? = nil,
        largeImageText: String? = nil,
        largeImageLinkURL: String? = nil,
        smallImageKey: String? = nil,
        smallImageText: String? = nil,
        buttons: [DiscordActivityButton]? = nil
    ) {
        self.displayName = displayName
        self.details = details
        self.state = state
        self.activityType = activityType
        self.statusDisplayType = statusDisplayType
        self.detailsURL = detailsURL
        self.stateURL = stateURL
        self.startTimestamp = startTimestamp
        self.endTimestamp = endTimestamp
        self.largeImageKey = largeImageKey
        self.largeImageText = largeImageText
        self.largeImageLinkURL = largeImageLinkURL
        self.smallImageKey = smallImageKey
        self.smallImageText = smallImageText
        self.buttons = buttons
    }

    func isEquivalent(to other: DiscordActivity, timestampTolerance: Int64 = 2) -> Bool {
        displayName == other.displayName
            && details == other.details
            && state == other.state
            && activityType == other.activityType
            && statusDisplayType == other.statusDisplayType
            && detailsURL == other.detailsURL
            && stateURL == other.stateURL
            && timestampsMatch(startTimestamp, other.startTimestamp, tolerance: timestampTolerance)
            && timestampsMatch(endTimestamp, other.endTimestamp, tolerance: timestampTolerance)
            && largeImageKey == other.largeImageKey
            && largeImageText == other.largeImageText
            && largeImageLinkURL == other.largeImageLinkURL
            && smallImageKey == other.smallImageKey
            && smallImageText == other.smallImageText
            && buttons == other.buttons
    }

    fileprivate var rpcObject: [String: Any] {
        var object: [String: Any] = [:]

        if let displayName { object["name"] = displayName }
        if let details { object["details"] = details }
        if let detailsURL { object["details_url"] = detailsURL }
        if let state { object["state"] = state }
        if let stateURL { object["state_url"] = stateURL }
        if let activityType { object["type"] = activityType }
        if let statusDisplayType { object["status_display_type"] = statusDisplayType }

        if startTimestamp != nil || endTimestamp != nil {
            var timestamps: [String: Any] = [:]
            if let startTimestamp { timestamps["start"] = startTimestamp }
            if let endTimestamp { timestamps["end"] = endTimestamp }
            object["timestamps"] = timestamps
        }

        if largeImageKey != nil || largeImageText != nil || largeImageLinkURL != nil || smallImageKey != nil || smallImageText != nil {
            var assets: [String: Any] = [:]
            if let largeImageKey { assets["large_image"] = largeImageKey }
            if let largeImageText { assets["large_text"] = largeImageText }
            if let largeImageLinkURL { assets["large_url"] = largeImageLinkURL }
            if let smallImageKey { assets["small_image"] = smallImageKey }
            if let smallImageText { assets["small_text"] = smallImageText }
            object["assets"] = assets
        }

        if let buttons, !buttons.isEmpty {
            object["buttons"] = buttons.map { ["label": $0.label, "url": $0.url] }
        }

        return object
    }

    private func timestampsMatch(_ lhs: Int64?, _ rhs: Int64?, tolerance: Int64) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil):
            return true
        case let (left?, right?):
            let (difference, overflow) = left.subtractingReportingOverflow(right)
            return !overflow && difference.magnitude <= UInt64(max(tolerance, 0))
        default:
            return false
        }
    }
}

enum DiscordRPCError: LocalizedError, Sendable {
    case invalidApplicationID
    case invalidActivityType(Int)
    case invalidStatusDisplayType(Int)
    case unavailable
    case timedOut
    case disconnected
    case protocolViolation(String)
    case rejected(String)

    var errorDescription: String? {
        switch self {
        case .invalidApplicationID:
            "Enter a numeric Discord Application ID."
        case let .invalidActivityType(type):
            "Discord RPC does not support activity type \(type). Use 0, 2, 3, or 5."
        case let .invalidStatusDisplayType(type):
            "Discord RPC does not support status display type \(type). Use 0, 1, or 2."
        case .unavailable:
            "Could not find the Discord desktop RPC socket."
        case .timedOut:
            "Discord did not answer the RPC request in time."
        case .disconnected:
            "The Discord RPC connection closed."
        case let .protocolViolation(message):
            "Discord RPC protocol error: \(message)"
        case let .rejected(message):
            message
        }
    }
}

/// A small client for Discord's documented local IPC Rich Presence transport.
/// Socket reads run continuously so server pings are answered while idle and
/// disconnects are reported without writing new presence data.
actor DiscordRPCClient {
    private enum Opcode: UInt32 {
        case handshake = 0
        case frame = 1
        case close = 2
        case ping = 3
        case pong = 4
    }

    private struct RPCFrame {
        var opcode: Opcode
        var payload: Data
    }

    private struct RPCMessage: Decodable, Sendable {
        var command: String?
        var event: String?
        var nonce: String?
        var data: RPCErrorData?

        enum CodingKeys: String, CodingKey {
            case command = "cmd"
            case event = "evt"
            case nonce
            case data
        }
    }

    private struct RPCErrorData: Decodable, Sendable {
        var message: String?
    }

    private let maximumFrameLength = 1_048_576
    private let requestTimeout: Duration = .seconds(5)
    private let connectionTimeout: Duration = .seconds(3)
    private let socketPathOverrides: [String]?

    private var applicationID: String?
    private var connection: NWConnection?
    private var connectionGeneration = 0
    private var transportIsReady = false
    private var connectionIsReady = false
    private var readerTask: Task<Void, Never>?

    private var readinessContinuation: CheckedContinuation<Void, Error>?
    private var readinessResult: Result<Void, Error>?
    private var readinessTimeoutTask: Task<Void, Never>?
    private var handshakeContinuation: CheckedContinuation<Void, Error>?
    private var handshakeResult: Result<Void, Error>?
    private var handshakeTimeoutTask: Task<Void, Never>?
    private var handshakeIsPending = false

    private var pendingResponseNonces: Set<String> = []
    private var responseContinuations: [String: CheckedContinuation<RPCMessage, Error>] = [:]
    private var responseResults: [String: Result<RPCMessage, Error>] = [:]
    private var responseTimeoutTasks: [String: Task<Void, Never>] = [:]

    private var operationIsRunning = false
    private var waitingOperations: [CheckedContinuation<Void, Never>] = []

    init(socketPaths: [String]? = nil) {
        socketPathOverrides = socketPaths
    }

    func connect(applicationID: String) async throws {
        await acquireOperation()
        defer { releaseOperation() }

        guard applicationID.utf8.allSatisfy({ (48...57).contains($0) }), !applicationID.isEmpty else {
            throw DiscordRPCError.invalidApplicationID
        }

        if self.applicationID == applicationID, connectionIsReady { return }
        invalidateConnection(with: DiscordRPCError.disconnected)
        self.applicationID = applicationID
        try await openConnection()
    }

    func setActivity(_ activity: DiscordActivity) async throws {
        await acquireOperation()
        defer { releaseOperation() }

        guard connectionIsReady else { throw DiscordRPCError.disconnected }
        if let type = activity.activityType, ![0, 2, 3, 5].contains(type) {
            throw DiscordRPCError.invalidActivityType(type)
        }
        if let type = activity.statusDisplayType, !(0...2).contains(type) {
            throw DiscordRPCError.invalidStatusDisplayType(type)
        }
        try await sendActivity(activity)
    }

    func clearActivity() async throws {
        await acquireOperation()
        defer { releaseOperation() }

        guard connectionIsReady else { throw DiscordRPCError.disconnected }
        try await sendActivity(nil)
    }

    /// Reports whether the active Discord socket remains healthy.
    /// The background reader handles server pings and remote-close frames.
    func checkSocket() async throws {
        await acquireOperation()
        defer { releaseOperation() }

        guard connectionIsReady, transportIsReady, let connection,
              case .ready = connection.state else {
            throw DiscordRPCError.disconnected
        }
    }

    func checkConnection() async throws {
        try await checkSocket()
    }

    func disconnect() async {
        await acquireOperation()
        defer { releaseOperation() }
        applicationID = nil
        invalidateConnection(with: DiscordRPCError.disconnected)
    }

    private func acquireOperation() async {
        if !operationIsRunning {
            operationIsRunning = true
            return
        }

        await withCheckedContinuation { continuation in
            waitingOperations.append(continuation)
        }
    }

    private func releaseOperation() {
        if waitingOperations.isEmpty {
            operationIsRunning = false
        } else {
            waitingOperations.removeFirst().resume()
        }
    }

    private func openConnection() async throws {
        guard let applicationID else { throw DiscordRPCError.disconnected }
        let paths = candidateSocketPaths().filter { FileManager.default.fileExists(atPath: $0) }
        guard !paths.isEmpty else { throw DiscordRPCError.unavailable }

        var lastError: Error = DiscordRPCError.unavailable
        for path in paths {
            do {
                try await openConnection(at: path, applicationID: applicationID)
                return
            } catch let error as DiscordRPCError {
                if case .rejected = error { throw error }
                lastError = error
                invalidateConnection(with: error)
            } catch {
                lastError = error
                invalidateConnection(with: error)
            }
        }
        throw lastError
    }

    private func openConnection(at path: String, applicationID: String) async throws {
        let connection = NWConnection(to: .unix(path: path), using: .tcp)
        connectionGeneration += 1
        let generation = connectionGeneration
        self.connection = connection
        transportIsReady = false
        connectionIsReady = false
        readinessResult = nil
        handshakeResult = nil
        handshakeIsPending = true

        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                Task { await self?.transportDidBecomeReady(generation: generation) }
            case .failed:
                Task { await self?.connectionFailed(generation: generation) }
            case .cancelled:
                Task { await self?.connectionFailed(generation: generation) }
            default:
                break
            }
        }

        try await waitForTransport(generation: generation)
        readerTask = Task { await self.readLoop(connection: connection, generation: generation) }

        let handshake = try JSONSerialization.data(withJSONObject: [
            "v": 1,
            "client_id": applicationID
        ], options: [.sortedKeys])
        try await sendFrame(opcode: .handshake, payload: handshake, on: connection)
        try await waitForHandshake(generation: generation)
    }

    private func waitForTransport(generation: Int) async throws {
        try await withCheckedThrowingContinuation { continuation in
            if let readinessResult {
                continuation.resume(with: readinessResult)
                return
            }

            readinessContinuation = continuation
            readinessTimeoutTask = Task {
                do {
                    try await Task.sleep(for: connectionTimeout)
                } catch {
                    return
                }
                readinessTimedOut(generation: generation)
            }
            connection?.start(queue: DispatchQueue(label: "AnythingDiscordRPC.socket"))
        }
    }

    private func transportDidBecomeReady(generation: Int) {
        guard generation == connectionGeneration else { return }
        transportIsReady = true
        resolveReadiness(.success(()), generation: generation)
    }

    private func readinessTimedOut(generation: Int) {
        guard generation == connectionGeneration else { return }
        resolveReadiness(.failure(DiscordRPCError.timedOut), generation: generation)
        connection?.cancel()
    }

    private func resolveReadiness(_ result: Result<Void, Error>, generation: Int) {
        guard generation == connectionGeneration else { return }
        readinessResult = result
        readinessTimeoutTask?.cancel()
        readinessTimeoutTask = nil
        if let continuation = readinessContinuation {
            readinessContinuation = nil
            continuation.resume(with: result)
        }
    }

    private func waitForHandshake(generation: Int) async throws {
        try await withCheckedThrowingContinuation { continuation in
            if let handshakeResult {
                continuation.resume(with: handshakeResult)
                return
            }

            handshakeContinuation = continuation
            handshakeTimeoutTask = Task {
                do {
                    try await Task.sleep(for: requestTimeout)
                } catch {
                    return
                }
                handshakeTimedOut(generation: generation)
            }
        }
    }

    private func handshakeTimedOut(generation: Int) {
        guard generation == connectionGeneration else { return }
        resolveHandshake(.failure(DiscordRPCError.timedOut), generation: generation)
        connection?.cancel()
    }

    private func resolveHandshake(_ result: Result<Void, Error>, generation: Int) {
        guard generation == connectionGeneration else { return }
        handshakeResult = result
        handshakeTimeoutTask?.cancel()
        handshakeTimeoutTask = nil
        if let continuation = handshakeContinuation {
            handshakeContinuation = nil
            continuation.resume(with: result)
        }
    }

    private func readLoop(connection: NWConnection, generation: Int) async {
        while !Task.isCancelled, generation == connectionGeneration {
            do {
                let frame = try await readFrame(on: connection)
                switch frame.opcode {
                case .ping:
                    try await sendFrame(opcode: .pong, payload: frame.payload, on: connection)
                case .frame:
                    handleMessage(frame.payload, generation: generation)
                case .close:
                    connectionFailed(generation: generation)
                    return
                case .pong:
                    break
                case .handshake:
                    connectionFailed(generation: generation)
                    return
                }
            } catch {
                connectionFailed(generation: generation)
                return
            }
        }
    }

    private func handleMessage(_ payload: Data, generation: Int) {
        guard generation == connectionGeneration,
              let message = try? JSONDecoder().decode(RPCMessage.self, from: payload) else {
            return
        }

        if message.command == "DISPATCH", message.event == "READY" {
            connectionIsReady = true
            handshakeIsPending = false
            resolveHandshake(.success(()), generation: generation)
            return
        }

        if message.event == "ERROR", handshakeIsPending {
            handshakeIsPending = false
            resolveHandshake(
                .failure(DiscordRPCError.rejected(message.data?.message ?? "Discord rejected the RPC handshake.")),
                generation: generation
            )
            return
        }

        guard let nonce = message.nonce,
              pendingResponseNonces.contains(nonce) else { return }

        let result: Result<RPCMessage, Error>
        if message.event == "ERROR" {
            result = .failure(DiscordRPCError.rejected(message.data?.message ?? "Discord rejected the activity."))
        } else {
            result = .success(message)
        }
        resolveResponse(nonce: nonce, result: result)
    }

    private func connectionFailed(generation: Int) {
        guard generation == connectionGeneration else { return }
        let error = DiscordRPCError.disconnected
        transportIsReady = false
        connectionIsReady = false
        resolveReadiness(.failure(error), generation: generation)
        resolveHandshake(.failure(error), generation: generation)

        for nonce in Array(pendingResponseNonces) {
            resolveResponse(nonce: nonce, result: .failure(error))
        }
        readerTask = nil
        connection?.cancel()
    }

    private func sendActivity(_ activity: DiscordActivity?) async throws {
        guard let connection, connectionIsReady else { throw DiscordRPCError.disconnected }

        let nonce = UUID().uuidString
        pendingResponseNonces.insert(nonce)
        var args: [String: Any] = ["pid": ProcessInfo.processInfo.processIdentifier]
        args["activity"] = activity?.rpcObject ?? NSNull()
        let request = try JSONSerialization.data(withJSONObject: [
            "cmd": "SET_ACTIVITY",
            "args": args,
            "nonce": nonce
        ], options: [.sortedKeys])

        do {
            try await sendFrame(opcode: .frame, payload: request, on: connection)
            _ = try await waitForResponse(nonce: nonce)
        } catch {
            pendingResponseNonces.remove(nonce)
            responseTimeoutTasks.removeValue(forKey: nonce)?.cancel()
            responseContinuations.removeValue(forKey: nonce)?.resume(throwing: error)
            responseResults.removeValue(forKey: nonce)
            if !(error is DiscordRPCError) {
                connectionFailed(generation: connectionGeneration)
            }
            throw error
        }
    }

    private func waitForResponse(nonce: String) async throws -> RPCMessage {
        if let result = responseResults.removeValue(forKey: nonce) {
            pendingResponseNonces.remove(nonce)
            return try result.get()
        }

        return try await withCheckedThrowingContinuation { continuation in
            responseContinuations[nonce] = continuation
            responseTimeoutTasks[nonce] = Task {
                do {
                    try await Task.sleep(for: requestTimeout)
                } catch {
                    return
                }
                responseTimedOut(nonce: nonce)
            }
        }
    }

    private func responseTimedOut(nonce: String) {
        guard pendingResponseNonces.contains(nonce) else { return }
        resolveResponse(nonce: nonce, result: .failure(DiscordRPCError.timedOut))
    }

    private func resolveResponse(nonce: String, result: Result<RPCMessage, Error>) {
        guard pendingResponseNonces.contains(nonce) else { return }
        responseTimeoutTasks.removeValue(forKey: nonce)?.cancel()
        if let continuation = responseContinuations.removeValue(forKey: nonce) {
            pendingResponseNonces.remove(nonce)
            continuation.resume(with: result)
        } else {
            responseResults[nonce] = result
        }
    }

    private func sendFrame(opcode: Opcode, payload: Data, on connection: NWConnection) async throws {
        guard payload.count <= maximumFrameLength else {
            throw DiscordRPCError.protocolViolation("Outgoing frame is too large.")
        }

        var data = Data()
        data.appendLittleEndian(opcode.rawValue)
        data.appendLittleEndian(UInt32(payload.count))
        data.append(payload)

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            connection.send(content: data, completion: .contentProcessed { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            })
        }
    }

    private func readFrame(on connection: NWConnection) async throws -> RPCFrame {
        let header = try await receiveExactly(8, on: connection)
        guard let opcodeValue = header.readLittleEndian(at: 0),
              let lengthValue = header.readLittleEndian(at: 4),
              let opcode = Opcode(rawValue: opcodeValue) else {
            throw DiscordRPCError.protocolViolation("Invalid frame header.")
        }

        let length = Int(lengthValue)
        guard length <= maximumFrameLength else {
            throw DiscordRPCError.protocolViolation("Incoming frame is too large.")
        }
        return RPCFrame(opcode: opcode, payload: try await receiveExactly(length, on: connection))
    }

    private func receiveExactly(_ length: Int, on connection: NWConnection) async throws -> Data {
        guard length >= 0 else { throw DiscordRPCError.protocolViolation("Invalid frame length.") }
        if length == 0 { return Data() }

        var result = Data()
        while result.count < length {
            let remaining = length - result.count
            let chunk: Data = try await withCheckedThrowingContinuation { continuation in
                connection.receive(minimumIncompleteLength: 1, maximumLength: remaining) { data, _, isComplete, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else if let data, !data.isEmpty {
                        continuation.resume(returning: data)
                    } else if isComplete {
                        continuation.resume(throwing: DiscordRPCError.disconnected)
                    } else {
                        continuation.resume(throwing: DiscordRPCError.disconnected)
                    }
                }
            }
            result.append(chunk)
        }
        return result
    }

    private func candidateSocketPaths() -> [String] {
        if let socketPathOverrides { return socketPathOverrides }

        var prefixes: [String] = []
        for key in ["XDG_RUNTIME_DIR", "TMPDIR", "TMP", "TEMP"] {
            if let value = ProcessInfo.processInfo.environment[key], !value.isEmpty, !prefixes.contains(value) {
                prefixes.append(value)
            }
        }
        if !prefixes.contains("/tmp") { prefixes.append("/tmp") }

        return prefixes.flatMap { prefix in
            (0...9).map { "\(prefix)/discord-ipc-\($0)" }
        }
    }

    private func invalidateConnection(with error: Error) {
        readinessTimeoutTask?.cancel()
        handshakeTimeoutTask?.cancel()
        readinessTimeoutTask = nil
        handshakeTimeoutTask = nil
        handshakeIsPending = false
        readerTask?.cancel()
        readerTask = nil
        if let continuation = readinessContinuation {
            readinessContinuation = nil
            continuation.resume(throwing: error)
        }
        if let continuation = handshakeContinuation {
            handshakeContinuation = nil
            continuation.resume(throwing: error)
        }
        for (nonce, continuation) in responseContinuations {
            continuation.resume(throwing: error)
            responseTimeoutTasks[nonce]?.cancel()
        }
        responseContinuations.removeAll()
        responseResults.removeAll()
        responseTimeoutTasks.removeAll()
        pendingResponseNonces.removeAll()
        transportIsReady = false
        connectionIsReady = false
        connection?.stateUpdateHandler = nil
        connection?.cancel()
        connection = nil
        connectionGeneration += 1
    }
}

private extension Data {
    mutating func appendLittleEndian(_ value: UInt32) {
        var littleEndianValue = value.littleEndian
        Swift.withUnsafeBytes(of: &littleEndianValue) { bytes in
            append(contentsOf: bytes)
        }
    }

    func readLittleEndian(at offset: Int) -> UInt32? {
        guard offset >= 0, count >= offset + MemoryLayout<UInt32>.size else { return nil }
        return UInt32(self[offset])
            | UInt32(self[offset + 1]) << 8
            | UInt32(self[offset + 2]) << 16
            | UInt32(self[offset + 3]) << 24
    }
}
