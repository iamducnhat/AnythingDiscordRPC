import CryptoKit
import Foundation

struct SafariBoardSnapshot: Codable {
    static let extensionIdentifier = Bundle.main.object(forInfoDictionaryKey: "RPCExtensionIdentifier") as? String ?? ""
    static let groupIdentifier = Bundle.main.object(forInfoDictionaryKey: "RPCAppGroupIdentifier") as? String ?? ""
    private static let maximumAge: TimeInterval = 12
    private static let maximumFileSize = 1_024

    let page: Data
    let position: String
    let capturedAt: Date

    static func position(for url: URL) -> String? {
        guard let page = pageIdentity(for: url), let file = fileURL(),
              let snapshot = read(from: file), snapshot.page == page,
              (0...maximumAge).contains(Date().timeIntervalSince(snapshot.capturedAt)),
              isPiecePlacement(snapshot.position) else { return nil }
        return snapshot.position
    }

    static func write(position: String?, for url: URL) throws {
        guard let page = pageIdentity(for: url), let file = fileURL() else { return }
        if let position {
            guard isPiecePlacement(position) else { return }
            let snapshot = Self(page: page, position: position, capturedAt: Date())
            try JSONEncoder().encode(snapshot).write(to: file, options: .atomic)
        } else if read(from: file)?.page == page {
            try FileManager.default.removeItem(at: file)
        }
    }

    static func pageIdentity(for url: URL) -> Data? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == "https", components.user == nil, components.password == nil,
              components.port == nil || components.port == 443,
              let host = components.host?.lowercased(), host == "www.chess.com" || host == "chess.com" else {
            return nil
        }
        let path = components.percentEncodedPath
        let query = components.percentEncodedQuery.map { "?\($0)" } ?? ""
        return Data(SHA256.hash(data: Data((host + path + query).utf8)))
    }

    static func isPiecePlacement(_ value: String) -> Bool {
        guard value.utf8.count <= 71 else { return false }
        let ranks = value.split(separator: "/", omittingEmptySubsequences: false)
        guard ranks.count == 8 else { return false }
        let pieces = Set("PNBRQKpnbrqk".utf8)
        return ranks.allSatisfy { rank in
            var squares = 0
            var previousWasDigit = false
            for character in rank.utf8 {
                if (49...56).contains(character) {
                    guard !previousWasDigit else { return false }
                    previousWasDigit = true
                    squares += Int(character - 48)
                } else if pieces.contains(character) {
                    previousWasDigit = false
                    squares += 1
                } else {
                    return false
                }
            }
            return squares == 8
        }
    }

    private static func fileURL() -> URL? {
        guard !groupIdentifier.isEmpty else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupIdentifier)?
            .appending(path: "SafariBoard.json", directoryHint: .notDirectory)
    }

    private static func read(from file: URL) -> Self? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: maximumFileSize + 1), data.count <= maximumFileSize else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }
}
