import Darwin
import Foundation

/// Each connected app needs its own real PID in SET_ACTIVITY.
actor DiscordRPCProcess {
    private enum Command: String, Codable, Sendable {
        case connect, setActivity, clearActivity, checkConnection
    }

    private struct Request: Codable, Sendable {
        let command: Command
        var applicationID: String? = nil
        var activity: DiscordActivity? = nil
    }

    private struct Reply: Codable, Sendable {
        var error: String? = nil
    }

    private var process: Process?
    private var input: FileHandle?
    private var output: FileHandle?

    func connect(applicationID: String) async throws {
        if process?.isRunning != true {
            disconnect()
            try startWorker()
        }
        try await send(Request(command: .connect, applicationID: applicationID))
    }

    func setActivity(_ activity: DiscordActivity) async throws {
        try await send(Request(command: .setActivity, activity: activity))
    }

    func clearActivity() async throws {
        try await send(Request(command: .clearActivity))
    }

    func checkConnection() async throws {
        try await send(Request(command: .checkConnection))
    }

    func disconnect() {
        try? input?.close()
        try? output?.close()
        input = nil
        output = nil
        process = nil
    }

    private func startWorker() throws {
        guard let executable = Bundle.main.executableURL else { throw DiscordRPCError.unavailable }
        let child = Process()
        let requests = Pipe()
        let replies = Pipe()
        child.executableURL = executable
        child.arguments = ["--rpc-worker"]
        child.standardInput = requests
        child.standardOutput = replies
        child.standardError = FileHandle.nullDevice

        let writer = requests.fileHandleForWriting
        guard fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1) != -1 else {
            throw DiscordRPCError.protocolViolation("Could not prepare the activity worker.")
        }
        try child.run()
        process = child
        input = writer
        output = replies.fileHandleForReading
    }

    private func send(_ request: Request) async throws {
        guard let input, let output, let process, process.isRunning else {
            throw DiscordRPCError.disconnected
        }
        let timeout = Task.detached {
            do {
                try await Task.sleep(for: .seconds(30))
            } catch {
                return
            }
            if process.isRunning { process.terminate() }
        }
        defer { timeout.cancel() }

        let reply: Reply = try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(with: Result { try Self.exchange(request, input: input, output: output) })
            }
        }

        if let error = reply.error { throw DiscordRPCError.rejected(error) }
    }

    private static func exchange(_ request: Request, input: FileHandle, output: FileHandle) throws -> Reply {
        var bytes = try JSONEncoder().encode(request)
        bytes.append(0x0A)
        try input.write(contentsOf: bytes)

        var response = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while response.last != 0x0A {
            let count = buffer.withUnsafeMutableBytes {
                Darwin.read(output.fileDescriptor, $0.baseAddress, $0.count)
            }
            if count < 0 && errno == EINTR { continue }
            guard count > 0 else { throw DiscordRPCError.disconnected }
            response.append(contentsOf: buffer.prefix(count))
            guard response.count <= 4096 else {
                throw DiscordRPCError.protocolViolation("Activity worker reply was too large.")
            }
        }
        return try JSONDecoder().decode(Reply.self, from: response)
    }

    static func runWorker() async {
        let client = DiscordRPCClient()
        let decoder = JSONDecoder()
        let encoder = JSONEncoder()
        var hasActivity = false
        while let line = readLine() {
            var reply = Reply()
            do {
                let request = try decoder.decode(Request.self, from: Data(line.utf8))
                switch request.command {
                case .connect:
                    guard let id = request.applicationID else { throw DiscordRPCError.invalidApplicationID }
                    try await client.connect(applicationID: id)
                case .setActivity:
                    guard let activity = request.activity else { throw DiscordRPCError.protocolViolation("Missing activity.") }
                    try await client.setActivity(activity)
                    hasActivity = true
                case .clearActivity:
                    try await client.clearActivity()
                    hasActivity = false
                case .checkConnection:
                    try await client.checkConnection()
                }
            } catch {
                reply.error = String(error.localizedDescription.prefix(500))
            }
            do {
                var bytes = try encoder.encode(reply)
                bytes.append(0x0A)
                try FileHandle.standardOutput.write(contentsOf: bytes)
            } catch {
                break
            }
        }
        if hasActivity { try? await client.clearActivity() }
        await client.disconnect()
    }
}
