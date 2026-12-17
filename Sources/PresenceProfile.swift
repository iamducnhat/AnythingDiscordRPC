import Foundation

enum PresenceSource: String, Codable, CaseIterable, Identifiable {
    case `static`
    case automation
    case localState

    var id: String { rawValue }
}

enum PresenceActivityType: String, Codable, CaseIterable, Identifiable {
    case playing
    case listening
    case watching
    case competing

    var id: String { rawValue }

    var discordValue: Int {
        switch self {
        case .playing: 0
        case .listening: 2
        case .watching: 3
        case .competing: 5
        }
    }
}

enum PresenceStatusDisplay: String, Codable, CaseIterable, Identifiable {
    case name
    case state
    case details

    var id: String { rawValue }

    var discordValue: Int {
        switch self {
        case .name: 0
        case .state: 1
        case .details: 2
        }
    }
}

enum PresencePauseBehavior: String, Codable, CaseIterable, Identifiable {
    case clear
    case showPaused

    var id: String { rawValue }
}

struct PresenceButton: Codable, Equatable, Identifiable {
    var label: String
    var url: String

    var id: String { "\(label)|\(url)" }
}

enum PresenceConfigurationError: LocalizedError, Equatable {
    case unsupportedVersion(Int)
    case invalidApplicationID
    case invalidProfileName
    case profileTooLarge
    case invalidField(String)
    case invalidTemplate(String)
    case invalidButton(String)
    case invalidActivityURL(String)
    case conflictingImages(String)
    case missingAutomation
    case missingLocalState
    case invalidURLRoute
    case invalidPackageOption(String)

    var errorDescription: String? {
        switch self {
        case .unsupportedVersion(let version):
            "This profile uses config version \(version), which this version of AnythingDiscordRPC cannot read."
        case .invalidApplicationID:
            "Enter the numeric Application ID from the Discord Developer Portal."
        case .invalidProfileName:
            "A profile name is required and must be 80 characters or fewer."
        case .profileTooLarge:
            "The profile file is larger than the 256 KB import limit."
        case .invalidField(let field):
            "The \(field) field must be 128 characters or fewer."
        case .invalidTemplate(let token):
            "The template contains an unknown placeholder {\(token)}."
        case .invalidButton(let reason):
            "Invalid presence button: \(reason)"
        case .invalidActivityURL(let field):
            "The \(field) field must be a valid HTTPS URL between 2 and 256 UTF-8 bytes."
        case .conflictingImages(let size):
            "Choose either \(size)ImageKey or \(size)ImageURL for this image."
        case .missingAutomation:
            "An automation source requires an automation configuration in the RPC package."
        case .missingLocalState:
            "A local state source requires a localState configuration in the RPC package."
        case .invalidURLRoute:
            "The URL route needs an automation URL field, an allowed host, and a default activity label."
        case .invalidPackageOption(let reason):
            "The RPC package option is invalid. \(reason)"
        }
    }
}

struct PresenceConfiguration: Codable, Equatable, Identifiable {
    static let currentVersion = 2
    private static let maximumFileSize = 256 * 1024

    var version: Int
    var name: String
    var applicationID: String
    var source: PresenceSource
    var activityType: PresenceActivityType
    var statusDisplay: PresenceStatusDisplay?
    var displayName: String?
    var details: String?
    var state: String?
    var detailsURL: String?
    var stateURL: String?
    var largeImageKey: String?
    var largeImageURL: String?
    var largeImageText: String?
    var smallImageKey: String?
    var smallImageURL: String?
    var smallImageText: String?
    var includeTrackTimestamps: Bool
    var automation: AutomationSourceConfiguration?
    var localState: LocalPresenceSource?
    var urlRoute: URLActivityRoute?
    var artworkLookup: ArtworkLookupConfiguration?
    var pauseBehavior: PresencePauseBehavior
    var buttons: [PresenceButton]
    var options: [RPCPackageOption]

    var id: String { name }

    init(
        version: Int = currentVersion,
        name: String,
        applicationID: String,
        source: PresenceSource,
        activityType: PresenceActivityType? = nil,
        statusDisplay: PresenceStatusDisplay? = nil,
        displayName: String? = nil,
        details: String? = nil,
        state: String? = nil,
        detailsURL: String? = nil,
        stateURL: String? = nil,
        largeImageKey: String? = nil,
        largeImageURL: String? = nil,
        largeImageText: String? = nil,
        smallImageKey: String? = nil,
        smallImageURL: String? = nil,
        smallImageText: String? = nil,
        includeTrackTimestamps: Bool? = nil,
        automation: AutomationSourceConfiguration? = nil,
        localState: LocalPresenceSource? = nil,
        urlRoute: URLActivityRoute? = nil,
        artworkLookup: ArtworkLookupConfiguration? = nil,
        pauseBehavior: PresencePauseBehavior = .clear,
        buttons: [PresenceButton] = [],
        options: [RPCPackageOption] = []
    ) {
        self.version = version
        self.name = name
        self.applicationID = applicationID
        self.source = source
        self.activityType = activityType ?? .playing
        self.statusDisplay = statusDisplay
        self.displayName = displayName
        self.details = details
        self.state = state
        self.detailsURL = detailsURL
        self.stateURL = stateURL
        self.largeImageKey = largeImageKey
        self.largeImageURL = largeImageURL
        self.largeImageText = largeImageText
        self.smallImageKey = smallImageKey
        self.smallImageURL = smallImageURL
        self.smallImageText = smallImageText
        self.includeTrackTimestamps = includeTrackTimestamps ?? (automation?.duration != nil && automation?.position != nil)
        self.automation = automation
        self.localState = localState
        self.urlRoute = urlRoute
        self.artworkLookup = artworkLookup
        self.pauseBehavior = pauseBehavior
        self.buttons = buttons
        self.options = options
    }

    private enum CodingKeys: String, CodingKey {
        case version
        case name
        case applicationID
        case source
        case activityType
        case statusDisplay
        case displayName
        case details
        case state
        case detailsURL
        case stateURL
        case largeImageKey
        case largeImageURL
        case largeImageText
        case smallImageKey
        case smallImageURL
        case smallImageText
        case includeTrackTimestamps
        case automation
        case localState
        case urlRoute
        case artworkLookup
        case pauseBehavior
        case buttons
        case options
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let version = try container.decode(Int.self, forKey: .version)
        guard (1...Self.currentVersion).contains(version) else {
            throw PresenceConfigurationError.unsupportedVersion(version)
        }
        let source = try container.decode(PresenceSource.self, forKey: .source)
        self.init(
            version: version,
            name: try container.decode(String.self, forKey: .name),
            applicationID: try container.decode(String.self, forKey: .applicationID),
            source: source,
            activityType: try container.decodeIfPresent(PresenceActivityType.self, forKey: .activityType),
            statusDisplay: try container.decodeIfPresent(PresenceStatusDisplay.self, forKey: .statusDisplay),
            displayName: try container.decodeIfPresent(String.self, forKey: .displayName),
            details: try container.decodeIfPresent(String.self, forKey: .details),
            state: try container.decodeIfPresent(String.self, forKey: .state),
            detailsURL: try container.decodeIfPresent(String.self, forKey: .detailsURL),
            stateURL: try container.decodeIfPresent(String.self, forKey: .stateURL),
            largeImageKey: try container.decodeIfPresent(String.self, forKey: .largeImageKey),
            largeImageURL: try container.decodeIfPresent(String.self, forKey: .largeImageURL),
            largeImageText: try container.decodeIfPresent(String.self, forKey: .largeImageText),
            smallImageKey: try container.decodeIfPresent(String.self, forKey: .smallImageKey),
            smallImageURL: try container.decodeIfPresent(String.self, forKey: .smallImageURL),
            smallImageText: try container.decodeIfPresent(String.self, forKey: .smallImageText),
            includeTrackTimestamps: try container.decodeIfPresent(Bool.self, forKey: .includeTrackTimestamps),
            automation: try container.decodeIfPresent(AutomationSourceConfiguration.self, forKey: .automation),
            localState: try container.decodeIfPresent(LocalPresenceSource.self, forKey: .localState),
            urlRoute: try container.decodeIfPresent(URLActivityRoute.self, forKey: .urlRoute),
            artworkLookup: try container.decodeIfPresent(ArtworkLookupConfiguration.self, forKey: .artworkLookup),
            pauseBehavior: try container.decodeIfPresent(PresencePauseBehavior.self, forKey: .pauseBehavior) ?? .clear,
            buttons: try container.decodeIfPresent([PresenceButton].self, forKey: .buttons) ?? [],
            options: try container.decodeIfPresent([RPCPackageOption].self, forKey: .options) ?? []
        )
    }

    static func load(from url: URL) throws -> Self {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }

        var data = Data()
        while let chunk = try file.read(upToCount: 64 * 1024), !chunk.isEmpty {
            guard data.count + chunk.count <= maximumFileSize else {
                throw PresenceConfigurationError.profileTooLarge
            }
            data.append(chunk)
        }
        let configuration = try JSONDecoder().decode(Self.self, from: data)
        try configuration.validate()
        return configuration
    }

    func encoded() throws -> Data {
        try validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    func validate() throws {
        guard (1...Self.currentVersion).contains(version) else {
            throw PresenceConfigurationError.unsupportedVersion(version)
        }
        guard version >= 2 || options.isEmpty else {
            throw PresenceConfigurationError.invalidPackageOption("Options require package version 2 or newer.")
        }
        guard (17...20).contains(applicationID.utf8.count),
              applicationID.utf8.allSatisfy({ (48...57).contains($0) }) else {
            throw PresenceConfigurationError.invalidApplicationID
        }
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, name.count <= 80 else {
            throw PresenceConfigurationError.invalidProfileName
        }

        var knownTokens: Set<String> = []
        switch source {
        case .static:
            break
        case .automation:
            guard let automation else { throw PresenceConfigurationError.missingAutomation }
            try automation.validate()
            knownTokens = Set(automation.fields.keys)
            knownTokens.insert("status")
        case .localState:
            guard let localState else { throw PresenceConfigurationError.missingLocalState }
            try localState.validate()
            knownTokens = Set(localState.fields)
        }
        if let urlRoute {
            guard source == .automation, knownTokens.contains(urlRoute.field),
                  !urlRoute.hosts.isEmpty, urlRoute.hosts.allSatisfy({ !$0.isEmpty }),
                  !urlRoute.defaultDetail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  artworkLookup == nil else { throw PresenceConfigurationError.invalidURLRoute }
            if let artwork = urlRoute.artwork, artwork.useSafariBoard == true {
                let allowedHosts = Set(["chess.com", "www.chess.com"])
                let endpoint = URLComponents(string: artwork.endpoint)
                guard automation?.bundleIdentifier == "com.apple.Safari",
                      urlRoute.hosts.allSatisfy({ allowedHosts.contains($0.lowercased()) }),
                      endpoint?.scheme?.lowercased() == "https",
                      endpoint?.host?.lowercased() == "chessvg.com",
                      endpoint?.user == nil, endpoint?.password == nil, endpoint?.port == nil else {
                    throw PresenceConfigurationError.invalidURLRoute
                }
            }
            knownTokens.remove(urlRoute.field)
            knownTokens.insert("activity")
        }
        if source == .automation, urlRoute == nil {
            try artworkLookup?.validate(fields: Set(automation?.fields.keys.map { $0 } ?? []))
        }
        for (field, value) in [
            ("displayName", displayName),
            ("details", details),
            ("state", state),
            ("largeImageKey", largeImageKey),
            ("largeImageText", largeImageText),
            ("smallImageKey", smallImageKey),
            ("smallImageText", smallImageText)
        ] {
            try Self.validateTemplate(field, value, knownTokens: knownTokens)
        }
        for (size, key, url) in [("large", largeImageKey, largeImageURL), ("small", smallImageKey, smallImageURL)] {
            if key != nil && url != nil {
                throw PresenceConfigurationError.conflictingImages(size)
            }
        }
        for (field, value) in [
            ("detailsURL", detailsURL), ("stateURL", stateURL),
            ("largeImageURL", largeImageURL), ("smallImageURL", smallImageURL)
        ] {
            guard let value else { continue }
            let components = URLComponents(string: value)
            guard (2...256).contains(value.utf8.count),
                  components?.scheme?.lowercased() == "https",
                  let host = components?.host,
                  !host.isEmpty,
                  components?.user == nil, components?.password == nil,
                  components?.url != nil else {
                throw PresenceConfigurationError.invalidActivityURL(field)
            }
        }
        guard buttons.count <= 2 else {
            throw PresenceConfigurationError.invalidButton("Discord supports at most two buttons.")
        }
        for button in buttons {
            guard !button.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  button.label.count <= 32 else {
                throw PresenceConfigurationError.invalidButton("button labels must contain 1–32 characters.")
            }
            guard let url = URL(string: button.url), url.scheme?.lowercased() == "https", url.host != nil else {
                throw PresenceConfigurationError.invalidButton("button URLs must be valid HTTPS links.")
            }
        }
        try validateOptions(knownTokens: knownTokens)
    }

    private func validateOptions(knownTokens: Set<String>) throws {
        guard options.count <= 16 else {
            throw PresenceConfigurationError.invalidPackageOption("A package can define at most 16 options.")
        }

        var optionIDs = Set<String>()
        var controllingOptionByField: [String: String] = [:]
        for option in options {
            guard Self.isValidOptionIdentifier(option.id), optionIDs.insert(option.id).inserted else {
                throw PresenceConfigurationError.invalidPackageOption("Option IDs must be unique ASCII identifiers.")
            }
            guard !option.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  option.title.count <= 80,
                  option.help.map({ $0.count <= 256 }) ?? true else {
                throw PresenceConfigurationError.invalidPackageOption("Option titles must contain 1–80 characters and help text must not exceed 256 characters.")
            }
            guard (1...16).contains(option.choices.count) else {
                throw PresenceConfigurationError.invalidPackageOption("Each option must provide between 1 and 16 choices.")
            }
            var choiceIDs = Set<String>()
            guard option.choices.contains(where: { $0.id == option.defaultChoice }) else {
                throw PresenceConfigurationError.invalidPackageOption("Each option's default must match one of its choices.")
            }

            for choice in option.choices {
                guard Self.isValidOptionIdentifier(choice.id), choiceIDs.insert(choice.id).inserted else {
                    throw PresenceConfigurationError.invalidPackageOption("Choice IDs must be unique ASCII identifiers.")
                }
                guard !choice.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      choice.title.count <= 80 else {
                    throw PresenceConfigurationError.invalidPackageOption("Choice titles must contain 1–80 characters.")
                }
                let changedTemplates = [
                    ("displayName", choice.changes.displayName),
                    ("details", choice.changes.details),
                    ("state", choice.changes.state),
                ]
                let changedFields = changedTemplates.compactMap { $0.1 == nil ? nil : $0.0 }
                let presentationFields = changedFields
                    + (choice.changes.activityType == nil ? [] : ["activityType"])
                    + (choice.changes.statusDisplay == nil ? [] : ["statusDisplay"])
                    + (choice.changes.includeTrackTimestamps == nil ? [] : ["includeTrackTimestamps"])
                    + (choice.changes.pauseBehavior == nil ? [] : ["pauseBehavior"])
                guard !presentationFields.isEmpty else {
                    throw PresenceConfigurationError.invalidPackageOption("Each choice must change at least one presentation setting.")
                }
                for field in presentationFields {
                    if let controllingOption = controllingOptionByField[field], controllingOption != option.id {
                        throw PresenceConfigurationError.invalidPackageOption("Only one option can control each presentation field.")
                    }
                    controllingOptionByField[field] = option.id
                }
                for (field, value) in changedTemplates {
                    try Self.validateTemplate(field, value, knownTokens: knownTokens)
                }
            }
        }
    }

    private static func validateTemplate(_ field: String, _ value: String?, knownTokens: Set<String>) throws {
        guard let value else { return }
        if value.count > 128 { throw PresenceConfigurationError.invalidField(field) }
        for token in tokens(in: value) where !knownTokens.contains(token) {
            throw PresenceConfigurationError.invalidTemplate(token)
        }
    }

    private static func isValidOptionIdentifier(_ identifier: String) -> Bool {
        (1...64).contains(identifier.utf8.count)
            && identifier.utf8.allSatisfy {
                (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 0x2D || $0 == 0x5F
            }
    }

    func resolved(with selections: [String: String]) -> PresenceConfiguration {
        var profile = self
        for option in options {
            let selectedID = selections[option.id] ?? option.defaultChoice
            let choice = option.choices.first(where: { $0.id == selectedID })
                ?? option.choices.first(where: { $0.id == option.defaultChoice })
            guard let choice else { continue }
            profile.apply(choice.changes)
        }
        profile.options = []
        return profile
    }

    func usingOptionDefaults(_ selections: [String: String]) -> PresenceConfiguration {
        var profile = self
        for index in profile.options.indices {
            let option = profile.options[index]
            let selectedID = selections[option.id] ?? option.defaultChoice
            if option.choices.contains(where: { $0.id == selectedID }) {
                profile.options[index].defaultChoice = selectedID
            }
        }
        return profile
    }

    private mutating func apply(_ changes: RPCPackageOptionChanges) {
        if let value = changes.activityType { activityType = value }
        if let value = changes.statusDisplay { statusDisplay = value }
        if let value = changes.displayName { displayName = value }
        if let value = changes.details { details = value }
        if let value = changes.state { state = value }
        if let value = changes.includeTrackTimestamps { includeTrackTimestamps = value }
        if let value = changes.pauseBehavior { pauseBehavior = value }
    }

    func makeActivity(
        using sourceSnapshot: LivePresenceSnapshot?,
        now: Date = .now,
        artwork: PresenceArtwork? = nil,
        safariBoardPosition: (URL) -> String? = SafariBoardSnapshot.position(for:)
    ) throws -> DiscordActivity? {
        try validate()
        if !options.isEmpty {
            return try resolved(with: [:]).makeActivity(
                using: sourceSnapshot, now: now, artwork: artwork, safariBoardPosition: safariBoardPosition
            )
        }

        var snapshot = sourceSnapshot
        var resolvedArtwork = source == .automation && artworkLookup != nil ? artwork : nil
        if let urlRoute {
            guard let sourceSnapshot,
                  let (routed, image) = urlRoute.resolve(sourceSnapshot, safariBoardPosition: safariBoardPosition) else {
                return nil
            }
            snapshot = routed
            resolvedArtwork = image
        }

        var tokens: [String: String] = [:]
        var startTimestamp: Int64?
        var endTimestamp: Int64?
        if source != .static {
            guard let snapshot, snapshot.isActive || pauseBehavior == .showPaused else { return nil }
            tokens = snapshot.values
            if source == .automation { tokens["status"] = snapshot.isActive ? "Active" : "Paused" }
            if snapshot.isActive, includeTrackTimestamps {
                if let duration = snapshot.duration, duration.isFinite, duration > 0,
                   let position = snapshot.position, position.isFinite {
                    let start = now.timeIntervalSince1970 - min(max(position, 0), duration)
                    let end = start + duration
                    if start.isFinite, end.isFinite,
                       start >= Double(Int64.min), end < Double(Int64.max) {
                        startTimestamp = Int64(start)
                        endTimestamp = Int64(end)
                    }
                } else if let start = snapshot.startedAt, start.isFinite, start > 0, start < Double(Int64.max) {
                    startTimestamp = Int64(start)
                }
            }
        }

        let usesDynamicArtwork = source == .automation && (artworkLookup != nil || urlRoute?.artwork != nil)
        let largeImage = try resolvedArtwork?.imageURL ?? largeImageURL ?? render(largeImageKey, tokens: tokens)
        let largeText = usesDynamicArtwork && largeImage == nil ? nil : try render(largeImageText, tokens: tokens)
        var activityButtons = buttons.map { DiscordActivityButton(label: $0.label, url: $0.url) }
        if activityButtons.isEmpty, let resolvedArtwork, let artworkLookup {
            if let link = resolvedArtwork.linkURL, let label = artworkLookup.buttonLabel {
                activityButtons.append(DiscordActivityButton(label: label, url: link))
            }
            if let link = resolvedArtwork.artistURL, let label = artworkLookup.artistButtonLabel,
               !activityButtons.contains(where: { $0.url == link }) {
                activityButtons.append(DiscordActivityButton(label: label, url: link))
            }
        }

        return DiscordActivity(
            displayName: try render(displayName, tokens: tokens),
            details: try render(details, tokens: tokens),
            state: try render(state, tokens: tokens),
            activityType: activityType.discordValue,
            statusDisplayType: statusDisplay?.discordValue,
            detailsURL: detailsURL ?? resolvedArtwork?.linkURL,
            stateURL: stateURL ?? resolvedArtwork?.artistURL,
            startTimestamp: startTimestamp,
            endTimestamp: endTimestamp,
            largeImageKey: largeImage,
            largeImageText: largeText,
            largeImageLinkURL: resolvedArtwork?.imageLinkURL,
            smallImageKey: try smallImageURL ?? render(smallImageKey, tokens: tokens),
            smallImageText: try render(smallImageText, tokens: tokens),
            buttons: activityButtons
        )
    }

    private static func tokens(in template: String) -> [String] {
        let characters = Array(template)
        var found: [String] = []
        var index = 0
        while index < characters.count {
            guard characters[index] == "{" else {
                index += 1
                continue
            }
            let start = index + 1
            var end = start
            while end < characters.count, characters[end] != "}" { end += 1 }
            if end < characters.count {
                found.append(String(characters[start..<end]))
                index = end + 1
            } else {
                break
            }
        }
        return found
    }

    private func render(_ template: String?, tokens: [String: String]) throws -> String? {
        guard let template else { return nil }
        let characters = Array(template)
        var result = ""
        var index = 0
        while index < characters.count {
            guard characters[index] == "{" else {
                result.append(characters[index])
                index += 1
                continue
            }
            let start = index + 1
            var end = start
            while end < characters.count, characters[end] != "}" { end += 1 }
            guard end < characters.count else {
                result.append(contentsOf: characters[index...])
                break
            }
            let token = String(characters[start..<end])
            guard let replacement = tokens[token] else {
                throw PresenceConfigurationError.invalidTemplate(token)
            }
            result.append(contentsOf: replacement)
            index = end + 1
        }
        let trimmed = result.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return String(trimmed.prefix(128))
    }
}
