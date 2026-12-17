import Foundation

struct ArtworkLookupConfiguration: Codable, Equatable, Sendable {
    let endpoint: String
    let parameters: [String: String]
    let resultsKey: String
    let matches: [String: String]
    let imageKey: String
    let linkKey: String?
    let artistLinkKey: String?
    let artworkLinkKey: String?
    let imageSize: Int?
    let imageHostSuffix: String?
    let linkHostSuffix: String?
    let artistLinkHostSuffix: String?
    let artworkLinkHostSuffix: String?
    let buttonLabel: String?
    let artistButtonLabel: String?

    init(
        endpoint: String,
        parameters: [String: String],
        resultsKey: String,
        matches: [String: String],
        imageKey: String,
        linkKey: String? = nil,
        artistLinkKey: String? = nil,
        artworkLinkKey: String? = nil,
        imageSize: Int? = nil,
        imageHostSuffix: String? = nil,
        linkHostSuffix: String? = nil,
        artistLinkHostSuffix: String? = nil,
        artworkLinkHostSuffix: String? = nil,
        buttonLabel: String? = nil,
        artistButtonLabel: String? = nil
    ) {
        self.endpoint = endpoint
        self.parameters = parameters
        self.resultsKey = resultsKey
        self.matches = matches
        self.imageKey = imageKey
        self.linkKey = linkKey
        self.artistLinkKey = artistLinkKey
        self.artworkLinkKey = artworkLinkKey
        self.imageSize = imageSize
        self.imageHostSuffix = imageHostSuffix
        self.linkHostSuffix = linkHostSuffix
        self.artistLinkHostSuffix = artistLinkHostSuffix
        self.artworkLinkHostSuffix = artworkLinkHostSuffix
        self.buttonLabel = buttonLabel
        self.artistButtonLabel = artistButtonLabel
    }

    func validate(fields: Set<String>) throws {
        guard Self.isSecureEndpoint(endpoint) else {
            throw ArtworkLookupConfigurationError.invalidEndpoint
        }
        guard !resultsKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !imageKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ArtworkLookupConfigurationError.invalidResponseKey
        }
        guard !matches.isEmpty else {
            throw ArtworkLookupConfigurationError.missingMatchRules
        }

        for (responseKey, field) in matches {
            guard !responseKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !field.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw ArtworkLookupConfigurationError.invalidMatchRule
            }
            guard fields.contains(field) else {
                throw ArtworkLookupConfigurationError.unknownSnapshotField(field)
            }
        }

        for value in parameters.values {
            guard let tokens = Self.templateTokens(in: value) else {
                throw ArtworkLookupConfigurationError.invalidTemplate
            }
            for token in tokens where token != "region" && !fields.contains(token) {
                throw ArtworkLookupConfigurationError.unknownTemplateField(token)
            }
        }

        if linkKey?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true {
            throw ArtworkLookupConfigurationError.invalidResponseKey
        }
        for key in [artistLinkKey, artworkLinkKey] {
            if key?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true {
                throw ArtworkLookupConfigurationError.invalidResponseKey
            }
        }
        if let imageSize {
            guard (101...2_048).contains(imageSize), imageHostSuffix != nil else {
                throw ArtworkLookupConfigurationError.invalidImageSize
            }
        }

        for (name, label, key) in [
            ("buttonLabel", buttonLabel, linkKey),
            ("artistButtonLabel", artistButtonLabel, artistLinkKey)
        ] {
            if let label {
                guard key != nil,
                      !label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      label.count <= 32 else {
                    throw ArtworkLookupConfigurationError.invalidButtonLabel(name)
                }
            }
        }

        if let imageHostSuffix, !Self.isHostSuffix(imageHostSuffix) {
            throw ArtworkLookupConfigurationError.invalidHostSuffix("imageHostSuffix")
        }
        if let linkHostSuffix, !Self.isHostSuffix(linkHostSuffix) {
            throw ArtworkLookupConfigurationError.invalidHostSuffix("linkHostSuffix")
        }
        if let artistLinkHostSuffix, !Self.isHostSuffix(artistLinkHostSuffix) {
            throw ArtworkLookupConfigurationError.invalidHostSuffix("artistLinkHostSuffix")
        }
        if let artworkLinkHostSuffix, !Self.isHostSuffix(artworkLinkHostSuffix) {
            throw ArtworkLookupConfigurationError.invalidHostSuffix("artworkLinkHostSuffix")
        }
    }

    private static func templateTokens(in template: String) -> [String]? {
        var tokens: [String] = []
        var cursor = template.startIndex

        while let openingBrace = template[cursor...].firstIndex(of: "{") {
            guard let closingBrace = template[template.index(after: openingBrace)...].firstIndex(of: "}") else {
                return nil
            }
            let token = String(template[template.index(after: openingBrace)..<closingBrace])
            guard !token.isEmpty else { return nil }
            tokens.append(token)
            cursor = template.index(after: closingBrace)
        }

        guard !template[cursor...].contains("}") else { return nil }
        return tokens
    }

    fileprivate static func isSecureEndpoint(_ value: String) -> Bool {
        guard let components = URLComponents(string: value),
              components.scheme?.lowercased() == "https",
              let host = components.host,
              !host.isEmpty,
              components.user == nil,
              components.password == nil,
              components.fragment == nil,
              components.url != nil else {
            return false
        }
        return true
    }

    private static func isHostSuffix(_ value: String) -> Bool {
        let suffix = value.lowercased()
        guard !suffix.isEmpty,
              !suffix.hasPrefix("."),
              !suffix.hasSuffix("."),
              suffix.utf8.count <= 253 else {
            return false
        }

        return suffix.split(separator: ".").allSatisfy { label in
            guard !label.isEmpty,
                  label.count <= 63,
                  label.first != "-",
                  label.last != "-" else {
                return false
            }
            return label.unicodeScalars.allSatisfy {
                CharacterSet.alphanumerics.contains($0) || $0 == "-"
            }
        }
    }
}

enum ArtworkLookupConfigurationError: LocalizedError, Equatable {
    case invalidEndpoint
    case invalidResponseKey
    case missingMatchRules
    case invalidMatchRule
    case unknownSnapshotField(String)
    case unknownTemplateField(String)
    case invalidTemplate
    case invalidHostSuffix(String)
    case invalidImageSize
    case invalidButtonLabel(String)

    var errorDescription: String? {
        switch self {
        case .invalidEndpoint:
            "Artwork lookup endpoints must be valid HTTPS URLs without credentials or fragments."
        case .invalidResponseKey:
            "Artwork lookup response keys must not be empty."
        case .missingMatchRules:
            "Artwork lookup must define at least one exact metadata match."
        case .invalidMatchRule:
            "Artwork lookup match rules must include a response key and snapshot field."
        case .unknownSnapshotField(let field):
            "Artwork lookup references unknown snapshot field {\(field)}."
        case .unknownTemplateField(let field):
            "Artwork lookup query references unknown snapshot field {\(field)}."
        case .invalidTemplate:
            "Artwork lookup query contains unmatched or empty braces."
        case .invalidHostSuffix(let field):
            "Artwork lookup \(field) must be a valid host suffix."
        case .invalidImageSize:
            "Artwork lookup imageSize must be between 101 and 2048 and requires imageHostSuffix."
        case .invalidButtonLabel(let field):
            "Artwork lookup \(field) requires its corresponding link key and must contain 1–32 characters."
        }
    }
}

struct PresenceArtwork: Equatable, Sendable {
    let imageURL: String
    let linkURL: String?
    let artistURL: String?
    let imageLinkURL: String?
    let fallbackImageURL: String?

    init(
        imageURL: String,
        linkURL: String? = nil,
        artistURL: String? = nil,
        imageLinkURL: String? = nil,
        fallbackImageURL: String? = nil
    ) {
        self.imageURL = imageURL
        self.linkURL = linkURL
        self.artistURL = artistURL
        self.imageLinkURL = imageLinkURL
        self.fallbackImageURL = fallbackImageURL
    }
}

actor ArtworkLookup {
    private struct KeyValue: Hashable, Sendable {
        let key: String
        let value: String
    }

    private struct ConfigurationKey: Hashable, Sendable {
        let endpoint: String
        let parameters: [KeyValue]
        let resultsKey: String
        let matches: [KeyValue]
        let imageKey: String
        let linkKey: String?
        let artistLinkKey: String?
        let artworkLinkKey: String?
        let imageSize: Int?
        let imageHostSuffix: String?
        let linkHostSuffix: String?
        let artistLinkHostSuffix: String?
        let artworkLinkHostSuffix: String?
        let buttonLabel: String?
        let artistButtonLabel: String?

        init(_ configuration: ArtworkLookupConfiguration) {
            endpoint = configuration.endpoint
            parameters = configuration.parameters.sorted { $0.key < $1.key }
                .map { KeyValue(key: $0.key, value: $0.value) }
            resultsKey = configuration.resultsKey
            matches = configuration.matches.sorted { $0.key < $1.key }
                .map { KeyValue(key: $0.key, value: $0.value) }
            imageKey = configuration.imageKey
            linkKey = configuration.linkKey
            artistLinkKey = configuration.artistLinkKey
            artworkLinkKey = configuration.artworkLinkKey
            imageSize = configuration.imageSize
            imageHostSuffix = configuration.imageHostSuffix
            linkHostSuffix = configuration.linkHostSuffix
            artistLinkHostSuffix = configuration.artistLinkHostSuffix
            artworkLinkHostSuffix = configuration.artworkLinkHostSuffix
            buttonLabel = configuration.buttonLabel
            artistButtonLabel = configuration.artistButtonLabel
        }
    }

    private struct CacheKey: Hashable, Sendable {
        let configuration: ConfigurationKey
        let values: [KeyValue]

        init(configuration: ArtworkLookupConfiguration, values: [String: String]) {
            self.configuration = ConfigurationKey(configuration)
            let sortedValues = values.sorted { left, right in
                left.key < right.key
            }
            self.values = sortedValues.map { entry in
                KeyValue(key: entry.key, value: ArtworkLookup.normalized(entry.value))
            }
        }
    }

    private struct Request: Sendable {
        let key: CacheKey
        let configuration: ArtworkLookupConfiguration
        let values: [String: String]
    }

    private struct CacheEntry: Sendable {
        let artwork: PresenceArtwork?
        let expiresAt: Date
        var lastAccessedAt: Date
    }

    private struct LookupResult: Sendable {
        let artwork: PresenceArtwork?
        let retryAfter: TimeInterval?
    }

    private let session: URLSession
    private var cache: [CacheKey: CacheEntry] = [:]
    private var activeKey: CacheKey?
    private var queuedRequest: Request?
    private var scheduledStart: Task<Void, Never>?
    private var nextAllowedRequestAt = Date.distantPast

    private let minimumRequestInterval: TimeInterval = 3.25
    private let positiveCacheLifetime: TimeInterval = 24 * 60 * 60
    private let negativeCacheLifetime: TimeInterval = 10 * 60
    private let maximumCacheEntries = 128
    private let maximumResponseBytes = 1_000_000

    init() {
        let sessionConfiguration = URLSessionConfiguration.ephemeral
        sessionConfiguration.urlCache = nil
        sessionConfiguration.requestCachePolicy = .reloadIgnoringLocalCacheData
        sessionConfiguration.timeoutIntervalForRequest = 5
        sessionConfiguration.timeoutIntervalForResource = 7
        session = URLSession(configuration: sessionConfiguration)
    }

    func artwork(
        for configuration: ArtworkLookupConfiguration,
        values: [String: String],
        at sampledAt: Date = .now
    ) async -> PresenceArtwork? {
        guard (try? configuration.validate(fields: Set(values.keys))) != nil else {
            return nil
        }

        let key = CacheKey(configuration: configuration, values: values)
        if var entry = cache[key] {
            if entry.expiresAt > sampledAt {
                entry.lastAccessedAt = sampledAt
                cache[key] = entry
                return entry.artwork
            }
            cache.removeValue(forKey: key)
        }

        if activeKey == key {
            queuedRequest = nil
            return nil
        }
        guard queuedRequest?.key != key else { return nil }

        queuedRequest = Request(key: key, configuration: configuration, values: values)
        startQueuedRequestIfReady(at: sampledAt)
        return nil
    }

    static func requestURL(
        for configuration: ArtworkLookupConfiguration,
        values: [String: String],
        region: String?
    ) -> URL? {
        guard var components = URLComponents(string: configuration.endpoint),
              ArtworkLookupConfiguration.isSecureEndpoint(configuration.endpoint) else {
            return nil
        }

        let queryItems = configuration.parameters.sorted { $0.key < $1.key }.compactMap { key, template -> URLQueryItem? in
            guard let value = rendered(template, values: values, region: region) else { return nil }
            return URLQueryItem(name: key, value: value)
        }
        guard queryItems.count == configuration.parameters.count else { return nil }
        components.queryItems = (components.queryItems ?? []) + queryItems
        return components.url
    }

    static func match(
        configuration: ArtworkLookupConfiguration,
        values: [String: String],
        rows: [[String: String]]
    ) -> PresenceArtwork? {
        guard !configuration.matches.isEmpty else { return nil }
        let matchedRows = rows.filter { row in
            configuration.matches.allSatisfy { responseKey, field in
                guard let expected = values[field],
                      let actual = row[responseKey] else {
                    return false
                }
                return normalized(actual) == normalized(expected)
            }
        }

        let artworks = matchedRows.compactMap { row -> PresenceArtwork? in
            guard let imageURL = validatedURL(
                row[configuration.imageKey],
                hostSuffix: configuration.imageHostSuffix
            ) else {
                return nil
            }

            let linkURL = validatedURL(
                configuration.linkKey.flatMap { row[$0] },
                hostSuffix: configuration.linkHostSuffix
            )
            let artistURL = validatedURL(
                configuration.artistLinkKey.flatMap { row[$0] },
                hostSuffix: configuration.artistLinkHostSuffix
            )
            let artworkURL = validatedURL(
                configuration.artworkLinkKey.flatMap { row[$0] },
                hostSuffix: configuration.artworkLinkHostSuffix
            )
            let requestedImage = configuration.imageSize.flatMap { size in
                resizedImageURL(imageURL, size: size, hostSuffix: configuration.imageHostSuffix)
            }
            let resizedImage = requestedImage == imageURL ? nil : requestedImage
            return PresenceArtwork(
                imageURL: resizedImage ?? imageURL,
                linkURL: linkURL,
                artistURL: artistURL,
                imageLinkURL: configuration.artworkLinkKey == nil ? nil : (artworkURL ?? linkURL),
                fallbackImageURL: resizedImage == nil ? nil : imageURL
            )
        }

        guard let first = artworks.first,
              artworks.dropFirst().allSatisfy({ $0 == first }) else {
            return nil
        }
        return first
    }

    private func startQueuedRequestIfReady(at now: Date) {
        guard activeKey == nil, let request = queuedRequest else { return }

        let delay = nextAllowedRequestAt.timeIntervalSince(now)
        if delay > 0 {
            guard scheduledStart == nil else { return }
            scheduledStart = Task { [weak self] in
                do {
                    try await Task.sleep(for: .seconds(delay))
                } catch {
                    return
                }
                guard !Task.isCancelled else { return }
                await self?.scheduledStartDidFire()
            }
            return
        }

        queuedRequest = nil
        activeKey = request.key
        nextAllowedRequestAt = now.addingTimeInterval(minimumRequestInterval)

        let session = self.session
        let maximumResponseBytes = self.maximumResponseBytes
        Task.detached(priority: .utility) { [weak self] in
            let result = await Self.fetch(
                request,
                using: session,
                maximumResponseBytes: maximumResponseBytes
            )
            await self?.finish(request.key, with: result, at: .now)
        }
    }

    private func scheduledStartDidFire() {
        scheduledStart = nil
        startQueuedRequestIfReady(at: .now)
    }

    private func finish(_ key: CacheKey, with result: LookupResult, at completedAt: Date) {
        guard activeKey == key else { return }
        activeKey = nil

        if let retryAfter = result.retryAfter {
            nextAllowedRequestAt = max(
                nextAllowedRequestAt,
                completedAt.addingTimeInterval(retryAfter)
            )
        }

        let lifetime = result.artwork == nil ? negativeCacheLifetime : positiveCacheLifetime
        cache[key] = CacheEntry(
            artwork: result.artwork,
            expiresAt: completedAt.addingTimeInterval(lifetime),
            lastAccessedAt: completedAt
        )
        trimCacheIfNeeded()
        startQueuedRequestIfReady(at: completedAt)
    }

    private func trimCacheIfNeeded() {
        guard cache.count > maximumCacheEntries else { return }
        let excess = cache.count - maximumCacheEntries
        let oldestKeys = cache.sorted { $0.value.lastAccessedAt < $1.value.lastAccessedAt }
            .prefix(excess)
            .map(\.key)
        for key in oldestKeys {
            cache.removeValue(forKey: key)
        }
    }

    private static func fetch(
        _ request: Request,
        using session: URLSession,
        maximumResponseBytes: Int
    ) async -> LookupResult {
        guard let url = requestURL(
            for: request.configuration,
            values: request.values,
            region: currentRegion()
        ) else {
            return LookupResult(artwork: nil, retryAfter: nil)
        }

        var urlRequest = URLRequest(url: url)
        urlRequest.timeoutInterval = 5
        urlRequest.cachePolicy = .reloadIgnoringLocalCacheData
        urlRequest.setValue("application/json", forHTTPHeaderField: "Accept")

        do {
            let (data, response) = try await session.data(for: urlRequest)
            guard data.count <= maximumResponseBytes,
                  let response = response as? HTTPURLResponse else {
                return LookupResult(artwork: nil, retryAfter: nil)
            }

            guard response.statusCode == 200 else {
                let retryAfter = response.statusCode == 429 ? retryInterval(from: response) : nil
                return LookupResult(artwork: nil, retryAfter: retryAfter)
            }

            let object = try JSONSerialization.jsonObject(with: data)
            guard let root = object as? [String: Any],
                  let rawRows = root[request.configuration.resultsKey] as? [[String: Any]] else {
                return LookupResult(artwork: nil, retryAfter: nil)
            }

            let rows = rawRows.map { row in
                row.compactMapValues { $0 as? String }
            }
            return LookupResult(
                artwork: await resolvedImageFallbacks(for: match(
                    configuration: request.configuration,
                    values: request.values,
                    rows: rows
                ), using: session),
                retryAfter: nil
            )
        } catch {
            return LookupResult(artwork: nil, retryAfter: nil)
        }
    }

    private static func rendered(
        _ template: String,
        values: [String: String],
        region: String?
    ) -> String? {
        var result = ""
        var cursor = template.startIndex

        while let openingBrace = template[cursor...].firstIndex(of: "{") {
            result += template[cursor..<openingBrace]
            guard let closingBrace = template[template.index(after: openingBrace)...].firstIndex(of: "}") else {
                return nil
            }
            let token = String(template[template.index(after: openingBrace)..<closingBrace])
            guard !token.isEmpty else { return nil }
            let replacement = token == "region" ? region : values[token]
            guard let replacement else { return nil }
            result += replacement
            cursor = template.index(after: closingBrace)
        }

        let suffix = template[cursor...]
        guard !suffix.contains("}") else { return nil }
        result += suffix
        return result
    }

    private static func currentRegion() -> String? {
        Locale.current.region?.identifier
    }

    private static func retryInterval(from response: HTTPURLResponse) -> TimeInterval {
        guard let value = response.value(forHTTPHeaderField: "Retry-After"),
              let interval = TimeInterval(value) else {
            return 60
        }
        return min(max(interval, 5), 5 * 60)
    }

    private static func validatedURL(_ rawValue: String?, hostSuffix: String?) -> String? {
        guard let rawValue,
              rawValue.utf8.count <= 2_048,
              let components = URLComponents(string: rawValue),
              components.scheme?.lowercased() == "https",
              let host = components.host?.lowercased(),
              !host.isEmpty,
              components.user == nil,
              components.password == nil,
              components.url != nil else {
            return nil
        }

        if let hostSuffix {
            let suffix = hostSuffix.lowercased()
            guard host == suffix || host.hasSuffix(".\(suffix)") else {
                return nil
            }
        }
        return components.url?.absoluteString
    }

    private static func resizedImageURL(_ rawValue: String, size: Int, hostSuffix: String?) -> String? {
        guard let hostSuffix,
              let components = URLComponents(string: rawValue),
              let host = components.host?.lowercased(),
              host == hostSuffix.lowercased() || host.hasSuffix(".\(hostSuffix.lowercased())") else {
            return nil
        }

        let path = components.percentEncodedPath
        guard let slash = path.lastIndex(of: "/") else { return nil }
        let tokenStart = path.index(after: slash)
        let token = String(path[tokenStart...])
        guard let match = token.range(
            of: #"^[0-9]+x[0-9]+bb(?:-[0-9]+)?\.(jpg|jpeg|png)$"#,
            options: .regularExpression
        ), match == token.startIndex..<token.endIndex,
              let marker = token.range(of: "bb", options: .backwards),
              let extensionStart = token.range(of: ".", options: .backwards)?.lowerBound else {
            return nil
        }

        let suffix = token[marker.lowerBound..<extensionStart]
        let fileExtension = token[extensionStart...]
        var updated = components
        updated.percentEncodedPath = String(path[..<tokenStart]) + "\(size)x\(size)\(suffix)\(fileExtension)"
        return updated.url?.absoluteString
    }

    private static func resolvedImageFallbacks(
        for artwork: PresenceArtwork?,
        using session: URLSession
    ) async -> PresenceArtwork? {
        guard let artwork,
              let fallback = artwork.fallbackImageURL,
              let url = URL(string: artwork.imageURL) else {
            return artwork
        }

        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.timeoutInterval = 3
        request.cachePolicy = .reloadIgnoringLocalCacheData

        var imageIsAvailable = false
        do {
            let (_, response) = try await session.data(for: request)
            imageIsAvailable = (response as? HTTPURLResponse).map {
                $0.statusCode == 200
                    && $0.value(forHTTPHeaderField: "Content-Type")?.lowercased().hasPrefix("image/") == true
            } ?? false
        } catch {}

        guard !imageIsAvailable else { return artwork }
        return PresenceArtwork(
            imageURL: fallback,
            linkURL: artwork.linkURL,
            artistURL: artwork.artistURL,
            imageLinkURL: artwork.imageLinkURL
        )
    }

    private static func normalized(_ value: String) -> String {
        let folded = value.folding(
            options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
            locale: Locale(identifier: "en_US_POSIX")
        )
        var scalars = String.UnicodeScalarView()
        for scalar in folded.unicodeScalars {
            if CharacterSet.punctuationCharacters.contains(scalar) {
                scalars.append(" ")
            } else {
                scalars.append(scalar)
            }
        }
        return String(scalars).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
