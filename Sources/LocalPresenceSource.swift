import Foundation

struct LocalPresenceSource: Codable, Equatable {
    enum Reader: String, Codable {
        case codexRollout
    }

    let file: String?
    let fields: [String]
    let maximumAgeSeconds: Int?
    var reader: Reader? = nil

    private static let maximumFileSize = 32 * 1024

    func validate() throws {
        guard !fields.isEmpty, fields.count <= 16,
              fields.allSatisfy({ !$0.isEmpty && $0.count <= 64 }),
              Set(fields).count == fields.count else { throw LocalPresenceError.invalidFields }

        if reader == .codexRollout {
            let availableFields: Set<String> = ["status", "detail", "summary", "totalSummary", "statusLine"]
            guard file == nil, maximumAgeSeconds == nil,
                  fields.allSatisfy(availableFields.contains) else {
                throw LocalPresenceError.invalidReader
            }
            return
        }

        guard let file, file.hasSuffix(".json") else { throw LocalPresenceError.invalidFilename }
        let filename = file.dropLast(5)
        guard !filename.isEmpty, filename.utf8.count <= 64,
              filename.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0)
                  || (97...122).contains($0) || $0 == 45 || $0 == 95 }) else {
            throw LocalPresenceError.invalidFilename
        }
        if let maximumAgeSeconds, !(10...300).contains(maximumAgeSeconds) {
            throw LocalPresenceError.invalidMaximumAge
        }
    }

    func snapshot(in directory: URL, now: Date = .now) -> LivePresenceSnapshot? {
        guard reader == nil, let file, (try? validate()) != nil else { return nil }
        let url = directory.appending(path: file, directoryHint: .notDirectory)
        guard let metadata = try? url.resourceValues(forKeys: [
            .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey
        ]),
              metadata.isRegularFile == true, metadata.isSymbolicLink != true,
              let size = metadata.fileSize, (1...Self.maximumFileSize).contains(size),
              let modified = metadata.contentModificationDate,
              (-30...Double(maximumAgeSeconds ?? 90)).contains(now.timeIntervalSince(modified)),
              let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: Self.maximumFileSize + 1),
              data.count <= Self.maximumFileSize,
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }

        var values: [String: String] = [:]
        for field in fields {
            guard let value = json[field] as? String else { return nil }
            values[field] = String(value.prefix(128))
        }
        let startedAt = (json["startedAt"] as? Double).flatMap { seconds in
            seconds.isFinite && seconds > 0 && seconds <= now.timeIntervalSince1970 ? seconds : nil
        }
        return LivePresenceSnapshot(
            values: values, duration: nil, position: nil, isActive: true, startedAt: startedAt
        )
    }
}

enum LocalPresenceError: LocalizedError {
    case invalidFilename
    case invalidFields
    case invalidMaximumAge
    case invalidReader

    var errorDescription: String? {
        switch self {
        case .invalidFilename: "The source file must be a JSON filename in the RPC Inputs folder."
        case .invalidFields: "The local source must declare between one and sixteen unique fields."
        case .invalidMaximumAge: "The local source maximum age must be between 10 and 300 seconds."
        case .invalidReader: "The Codex session reader supports status, detail, summary, and statusLine without a configurable input file."
        }
    }
}
