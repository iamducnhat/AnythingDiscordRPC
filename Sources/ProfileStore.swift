import Foundation

struct ProfileLibrary: Codable {
    var profiles: [PresenceConfiguration] = []
    var selectedName: String?
    var activeProfileNames: Set<String> = []
    private var optionSelections: [String: [String: String]] = [:]

    private enum CodingKeys: String, CodingKey {
        case profiles, selectedName, activeProfileNames, sharing, optionSelections
    }

    var selected: PresenceConfiguration? {
        profiles.first { $0.name == selectedName }
    }

    var activeProfiles: [PresenceConfiguration] {
        var applicationIDs: Set<String> = []
        return profiles.filter {
            activeProfileNames.contains($0.name) && applicationIDs.insert($0.applicationID).inserted
        }.map(activeConfiguration(for:))
    }

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        profiles = try container.decode([PresenceConfiguration].self, forKey: .profiles)
        selectedName = try container.decodeIfPresent(String.self, forKey: .selectedName)
        if let names = try container.decodeIfPresent(Set<String>.self, forKey: .activeProfileNames) {
            activeProfileNames = names
        } else if try container.decodeIfPresent(Bool.self, forKey: .sharing) == true, let selectedName {
            activeProfileNames = [selectedName]
        }
        optionSelections = try container.decodeIfPresent([String: [String: String]].self, forKey: .optionSelections) ?? [:]
        let savedSelections = optionSelections
        optionSelections = [:]
        for profile in profiles {
            retainSelections(savedSelections[profile.name] ?? [:], for: profile)
        }
        activeProfileNames = Set(activeProfiles.map(\.name))
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(profiles, forKey: .profiles)
        try container.encodeIfPresent(selectedName, forKey: .selectedName)
        try container.encode(activeProfiles.map(\.name).sorted(), forKey: .activeProfileNames)
        if !optionSelections.isEmpty {
            try container.encode(optionSelections, forKey: .optionSelections)
        }
    }

    func selection(for option: RPCPackageOption, in profile: PresenceConfiguration) -> String {
        optionSelections[profile.name]?[option.id] ?? option.defaultChoice
    }

    func activeConfiguration(for profile: PresenceConfiguration) -> PresenceConfiguration {
        profile.resolved(with: optionSelections[profile.name] ?? [:])
    }

    func exportConfiguration(for profile: PresenceConfiguration) -> PresenceConfiguration {
        profile.usingOptionDefaults(optionSelections[profile.name] ?? [:])
    }

    mutating func setOption(_ optionID: String, choice choiceID: String, for profile: PresenceConfiguration) -> Bool {
        guard let option = profile.options.first(where: { $0.id == optionID }),
              option.choices.contains(where: { $0.id == choiceID }),
              choiceID != selection(for: option, in: profile) else { return false }
        optionSelections[profile.name, default: [:]][optionID] = choiceID
        return true
    }

    mutating func saveProfile(_ profile: PresenceConfiguration) {
        if let index = profiles.firstIndex(where: { $0.name == profile.name }) {
            profiles[index] = profile
        } else {
            profiles.append(profile)
        }
        retainSelections(optionSelections[profile.name] ?? [:], for: profile)
        if activeProfileNames.contains(profile.name) {
            setSharing(true, profile: profile)
        }
        selectedName = profile.name
    }

    mutating func removeProfile(named name: String) {
        profiles.removeAll { $0.name == name }
        activeProfileNames.remove(name)
        optionSelections.removeValue(forKey: name)
        if selectedName == name {
            selectedName = profiles.min(by: { $0.name.localizedStandardCompare($1.name) == .orderedAscending })?.name
        }
    }

    private mutating func retainSelections(_ choices: [String: String], for profile: PresenceConfiguration) {
        var valid: [String: String] = [:]
        for option in profile.options {
            if let choice = choices[option.id], option.choices.contains(where: { $0.id == choice }) {
                valid[option.id] = choice
            }
        }
        optionSelections[profile.name] = valid.isEmpty ? nil : valid
    }

    mutating func setSharing(_ sharing: Bool, profile: PresenceConfiguration) {
        if sharing {
            let duplicates = profiles.filter { $0.applicationID == profile.applicationID }
            activeProfileNames.subtract(duplicates.map(\.name))
            activeProfileNames.insert(profile.name)
        } else {
            activeProfileNames.remove(profile.name)
        }
    }
}

struct ProfileStore {
    static let folder = URL.applicationSupportDirectory
        .appending(path: "AnythingDiscordRPC", directoryHint: .isDirectory)

    static var inputsDirectory: URL {
        folder.appending(path: "Inputs", directoryHint: .isDirectory)
    }

    let libraryURL: URL

    // A new build must never inherit enabled packages from a different app.
    // Older builds wrote directly to the shared root. Leave that file alone.
    init(root: URL = ProfileStore.folder, bundleID: String? = Bundle.main.bundleIdentifier) {
        let id = bundleID.flatMap { $0.isEmpty ? nil : $0 } ?? "com.example.AnythingDiscordRPC"
        libraryURL = root
            .appending(path: "Libraries", directoryHint: .isDirectory)
            .appending(component: id, directoryHint: .isDirectory)
            .appending(path: "Profiles.json", directoryHint: .notDirectory)
    }

    func load() throws -> ProfileLibrary {
        guard FileManager.default.fileExists(atPath: libraryURL.path) else { return ProfileLibrary() }
        return try JSONDecoder().decode(ProfileLibrary.self, from: Data(contentsOf: libraryURL))
    }

    func save(_ library: ProfileLibrary) throws {
        try FileManager.default.createDirectory(at: libraryURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(library).write(to: libraryURL, options: .atomic)
    }
}
