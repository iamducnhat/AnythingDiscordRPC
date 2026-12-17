import Foundation

struct URLActivityRoute: Codable, Equatable {
    let field: String
    let hosts: [String]
    let defaultDetail: String
    let stripLocalePrefix: Bool?
    let rules: [Rule]
    let artwork: Artwork?

    struct Rule: Codable, Equatable {
        let path: String
        let detail: String
    }

    struct Artwork: Codable, Equatable {
        let sourceParameter: String
        let endpoint: String
        let targetParameter: String?
        let allowedCharacters: String
        let required: Bool?
        var firstTokenOnly: Bool? = nil
        var fallbackPaths: [String]? = nil
        var useSafariBoard: Bool? = nil
    }

    func resolve(
        _ snapshot: LivePresenceSnapshot,
        safariBoardPosition: (URL) -> String? = SafariBoardSnapshot.position(for:)
    ) -> (LivePresenceSnapshot, PresenceArtwork?)? {
        guard let value = snapshot.values[field],
              let url = URLComponents(string: value),
              url.scheme?.lowercased() == "https",
              url.user == nil, url.password == nil,
              let host = url.host?.lowercased(),
              hosts.contains(where: { $0.lowercased() == host }) else { return nil }

        var path = url.path.lowercased().split(separator: "/")[...]
        if stripLocalePrefix == true, let first = path.first,
           first.utf8.count == 2, first.utf8.allSatisfy({ (97...122).contains($0) }) {
            path = path.dropFirst()
        }
        let supportsNameOnly = artwork?.fallbackPaths?.contains { Self.matches($0, in: path) } == true
        let chessBoard = (host == "www.chess.com" || host == "chess.com")
            && artwork?.sourceParameter == "fen" && artwork?.firstTokenOnly == true
        if chessBoard {
            guard url.port == nil || url.port == 443 else { return nil }
            // Only the optional ChessVG examples use the same page list for both
            // board and name-only activity. Other templates can omit that list.
            if let artwork, artwork.required == true, artwork.fallbackPaths?.isEmpty == false,
               URLComponents(string: artwork.endpoint)?.host?.lowercased() == "chessvg.com",
               !supportsNameOnly { return nil }
        }
        let detail = rules.first { Self.matches($0.path, in: path) }?.detail ?? defaultDetail
        var values = snapshot.values
        values.removeValue(forKey: field)
        values["activity"] = detail
        let resolvedArtwork = artwork.flatMap { artwork in
            let board = artwork.useSafariBoard == true ? url.url.flatMap(safariBoardPosition) : nil
            return image(for: artwork, source: url, board: board, chessBoard: chessBoard)
        }
        if artwork?.required == true, resolvedArtwork == nil, !supportsNameOnly { return nil }
        let safe = LivePresenceSnapshot(
            values: values,
            duration: snapshot.duration,
            position: snapshot.position,
            isActive: snapshot.isActive,
            startedAt: snapshot.startedAt
        )
        return (safe, resolvedArtwork)
    }

    private static func matches(_ prefix: String, in path: ArraySlice<Substring>) -> Bool {
        let segments = prefix.lowercased().split(separator: "/")
        return !segments.isEmpty && path.starts(with: segments)
    }

    private func image(
        for artwork: Artwork, source: URLComponents, board: String?, chessBoard: Bool
    ) -> PresenceArtwork? {
        let candidates = source.queryItems?.filter { $0.name == artwork.sourceParameter }
        let queryPosition = candidates?.count == 1 ? candidates?.first?.value : nil
        guard let raw = board ?? queryPosition,
              !raw.isEmpty, raw.utf8.count <= 128,
              var endpoint = URLComponents(string: artwork.endpoint),
              endpoint.scheme?.lowercased() == "https",
              endpoint.host != nil, endpoint.user == nil, endpoint.password == nil,
              endpoint.fragment == nil else { return nil }

        let value = artwork.firstTokenOnly == true
            ? raw.split(maxSplits: 1, whereSeparator: { $0 == " " || $0 == "+" }).first.map(String.init)
            : raw
        let allowed = Set(artwork.allowedCharacters.utf8)
        guard let value, value.utf8.allSatisfy(allowed.contains),
              !chessBoard || SafariBoardSnapshot.isPiecePlacement(value) else { return nil }
        let normalized = value.replacingOccurrences(of: "+", with: " ")
        if let target = artwork.targetParameter {
            var query = endpoint.queryItems ?? []
            query.removeAll { $0.name == target }
            query.append(URLQueryItem(name: target, value: normalized))
            endpoint.queryItems = query
        } else {
            let path = endpoint.path
            let pieces = normalized.split(separator: "/", omittingEmptySubsequences: false)
            guard path.components(separatedBy: "{value}").count == 2,
                  pieces.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else { return nil }
            endpoint.path = path.replacingOccurrences(of: "{value}", with: normalized)
        }
        guard let imageURL = endpoint.url?.absoluteString, imageURL.utf8.count <= 256 else { return nil }
        return PresenceArtwork(imageURL: imageURL, linkURL: nil)
    }
}
