import XCTest
@testable import AnythingDiscordRPC

final class PresenceProfileTests: XCTestCase {
    private let applicationID = "123456789012345678"

    func testStudioModesChangesTheCardAndShortStatusIndependently() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(
            forResource: "Studio-Modes", withExtension: "discordrpc", subdirectory: "Examples"
        ))
        let template = try String(contentsOf: url, encoding: .utf8)
        let json = template.replacingOccurrences(of: "PASTE_YOUR_DISCORD_APPLICATION_ID_HERE", with: applicationID)
        let profile = try JSONDecoder().decode(PresenceConfiguration.self, from: Data(json.utf8))
        try profile.validate()
        var library = ProfileLibrary()
        library.saveProfile(profile)
        let scenes = [
            ("draw", 0, "Studio", "Drawing a village in code", "Adding lights to the windows"),
            ("screen", 3, "Animation preview", "The last train home", "Loop 03"),
            ("mix", 2, "Field recordings", "Rain on a tin roof", "Take 04"),
            ("jam", 5, "Weekend game jam", "A game about getting lost", "Building the first level")
        ]
        for (scene, type, title, line1, line2) in scenes {
            _ = library.setOption("scene", choice: scene, for: profile)
            for (key, status) in [("name", 0), ("details", 2), ("state", 1)] {
                _ = library.setOption("short-status", choice: key, for: profile)
                let active = library.activeConfiguration(for: profile)
                let card = try XCTUnwrap(active.makeActivity(using: nil))
                XCTAssertEqual(card.activityType, type)
                XCTAssertEqual(card.displayName, title)
                XCTAssertEqual(card.details, line1)
                XCTAssertEqual(card.state, line2)
                XCTAssertEqual(card.statusDisplayType, status)
                let data = try library.exportConfiguration(for: profile).encoded()
                let copy = try JSONDecoder().decode(PresenceConfiguration.self, from: data)
                XCTAssertEqual(copy.options.map(\.defaultChoice), [scene, key])
                XCTAssertEqual(copy.options.map { $0.choices.count }, [4, 3])
                XCTAssertEqual(try copy.makeActivity(using: nil), card)
                XCTAssertTrue(library.activeProfiles.isEmpty)
            }
        }
    }

    func testFirstLaunchIgnoresEnabledPackagesFromAnOlderBuild() throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try files.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: root) }
        var old = ProfileLibrary()
        let saved = PresenceConfiguration(name: "Studio", applicationID: applicationID, source: .static)
        old.saveProfile(saved)
        old.setSharing(true, profile: saved)
        let legacy = root.appending(path: "Profiles.json")
        let original = try JSONEncoder().encode(old)
        try original.write(to: legacy)

        let store = ProfileStore(root: root, bundleID: "test.clean-install")
        var library = try store.load()
        XCTAssertTrue(library.profiles.isEmpty)
        XCTAssertNil(library.selected)
        XCTAssertTrue(library.activeProfiles.isEmpty)
        XCTAssertFalse(files.fileExists(atPath: store.libraryURL.path))
        library.saveProfile(saved)
        try store.save(library)
        XCTAssertEqual(try store.load().profiles.map(\.name), ["Studio"])
        XCTAssertTrue(try store.load().activeProfiles.isEmpty)
        XCTAssertEqual(try Data(contentsOf: legacy), original)
    }

    func testOnlyTheSameBundleResumesPreviouslyEnabledPackages() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        let personal = ProfileStore(root: root, bundleID: "test.personal")
        let other = ProfileStore(root: root, bundleID: "test.public")
        var library = try personal.load()
        let profile = PresenceConfiguration(name: "Studio", applicationID: applicationID, source: .static)
        library.saveProfile(profile)
        library.setSharing(true, profile: profile)
        try personal.save(library)

        XCTAssertEqual(try personal.load().activeProfiles.map(\.name), ["Studio"])
        XCTAssertTrue(try other.load().profiles.isEmpty)
        XCTAssertTrue(try other.load().activeProfiles.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: other.libraryURL.path))
    }

    func testLegacySharingMigratesAndMultipleProfilesStayEnabledAfterReload() throws {
        let legacyData = Data("""
        {
          "profiles": [
            {"version":1,"name":"Music","applicationID":"123456789012345678","source":"static"},
            {"version":1,"name":"Chess","applicationID":"123456789012345679","source":"static"}
          ],
          "sharing": true,
          "selectedName": "Music"
        }
        """.utf8)
        var library = try JSONDecoder().decode(ProfileLibrary.self, from: legacyData)
        XCTAssertEqual(library.activeProfileNames, ["Music"])

        let chess = try XCTUnwrap(library.profiles.last)
        library.selectedName = chess.name
        library.setSharing(true, profile: chess)
        let saved = try JSONEncoder().encode(library)
        var restored = try JSONDecoder().decode(ProfileLibrary.self, from: saved)
        XCTAssertEqual(restored.activeProfiles.map(\.name), ["Music", "Chess"])

        restored.setSharing(false, profile: chess)
        XCTAssertEqual(restored.activeProfileNames, ["Music"])
        XCTAssertEqual(restored.selectedName, "Chess")
    }

    func testSharingAnotherProfileForSameApplicationReplacesOnlyThatApplication() {
        let first = PresenceConfiguration(name: "Safari", applicationID: applicationID, source: .static)
        let second = PresenceConfiguration(name: "Chrome", applicationID: applicationID, source: .static)
        let other = PresenceConfiguration(name: "Music", applicationID: "123456789012345679", source: .static)
        var library = ProfileLibrary()
        library.profiles = [first, second, other]
        library.setSharing(true, profile: first)
        library.setSharing(true, profile: other)
        library.setSharing(true, profile: second)
        XCTAssertEqual(library.activeProfileNames, ["Chrome", "Music"])
        XCTAssertEqual(library.activeProfiles.map(\.name), ["Chrome", "Music"])
    }

    func testAppleMusicOptionChangesCompactStatusAndSurvivesExportAndReload() throws {
        let profile = try configurableMusicPackage()
        let option = try XCTUnwrap(profile.options.first)
        let sample = LivePresenceSnapshot(
            values: ["title": "Midnight City", "artist": "M83", "album": "Hurry Up, We're Dreaming"],
            duration: 240, position: 45, isActive: true
        )
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        var library = ProfileLibrary()
        library.saveProfile(profile)

        XCTAssertEqual(profile.version, 2)
        XCTAssertEqual(library.selection(for: option, in: profile), "song")
        let song = try XCTUnwrap(profile.makeActivity(using: sample, now: now))
        XCTAssertEqual(song.statusDisplayType, 2)

        XCTAssertFalse(library.setOption(option.id, choice: "missing", for: profile))
        XCTAssertTrue(library.setOption(option.id, choice: "artist", for: profile))
        XCTAssertTrue(library.activeProfiles.isEmpty)
        library.setSharing(true, profile: profile)
        let saved = try JSONEncoder().encode(library)
        let reloaded = try JSONDecoder().decode(ProfileLibrary.self, from: saved)
        XCTAssertEqual(reloaded.selection(for: option, in: profile), "artist")

        let active = try XCTUnwrap(reloaded.activeProfiles.first)
        var artist = try XCTUnwrap(active.makeActivity(using: sample, now: now))
        XCTAssertEqual(artist.statusDisplayType, 1)
        artist.statusDisplayType = song.statusDisplayType
        XCTAssertEqual(artist, song)

        let exported = try JSONDecoder().decode(PresenceConfiguration.self, from: library.exportConfiguration(for: profile).encoded())
        XCTAssertEqual(exported.options.first?.defaultChoice, "artist")
        XCTAssertEqual(try exported.makeActivity(using: sample, now: now)?.statusDisplayType, 1)

        library.saveProfile(profile)
        XCTAssertEqual(library.activeProfiles.first?.statusDisplay, .state)
        library.removeProfile(named: profile.name)
        library.saveProfile(profile)
        XCTAssertEqual(library.selection(for: option, in: profile), "song")
        XCTAssertTrue(library.activeProfiles.isEmpty)
    }

    func testPackageOptionsValidateEveryChoiceAndRequireVersionTwo() throws {
        let profile = try configurableMusicPackage()
        var invalid = profile
        invalid.version = 1
        XCTAssertThrowsError(try invalid.validate())

        invalid = profile
        invalid.options[0].defaultChoice = "unknown"
        XCTAssertThrowsError(try invalid.validate())

        invalid = profile
        invalid.options[0].choices[1].changes.details = "{unknown}"
        XCTAssertThrowsError(try invalid.validate()) { error in
            XCTAssertEqual(error as? PresenceConfigurationError, .invalidTemplate("unknown"))
        }

        invalid = profile
        var conflictingOption = invalid.options[0]
        conflictingOption.id = "another-compact-status"
        invalid.options.append(conflictingOption)
        XCTAssertThrowsError(try invalid.validate())
    }

    func testPackageRoundTripRendersFieldsAndTimestamps() throws {
        let profile = try musicFixture()
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let profileURL = directory.appending(path: "apple-music.discordrpc")
        try profile.encoded().write(to: profileURL)

        let loaded = try PresenceConfiguration.load(from: profileURL)
        let sample = LivePresenceSnapshot(
            values: ["title": "Midnight City", "artist": "M83", "album": "Hurry Up, We're Dreaming"],
            duration: 240,
            position: 45,
            isActive: true
        )
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let activity = try XCTUnwrap(loaded.makeActivity(using: sample, now: now))

        XCTAssertEqual(loaded, profile)
        XCTAssertEqual(activity.displayName, "Apple Music")
        XCTAssertEqual(activity.details, "Midnight City")
        XCTAssertEqual(activity.state, "M83")
        XCTAssertEqual(activity.activityType, 2)
        XCTAssertEqual(activity.statusDisplayType, 2)
        XCTAssertEqual(activity.startTimestamp, 1_699_999_955)
        XCTAssertEqual(activity.endTimestamp, 1_700_000_195)
    }

    func testPackagedFixtureDeclaresItsSourceAndArtwork() throws {
        let profile = try musicFixture()
        XCTAssertEqual(profile.name, "Apple Music (test)")
        XCTAssertEqual(profile.source, .automation)
        XCTAssertEqual(profile.automation?.bundleIdentifier, "com.apple.Music")
        XCTAssertEqual(profile.artworkLookup?.matches["collectionName"], "album")
    }

    func testArtworkAndTrackLinkComeFromDeclaredLookup() throws {
        var profile = try musicFixture()
        let sample = LivePresenceSnapshot(
            values: ["title": "Midnight City", "artist": "M83", "album": "Hurry Up, We're Dreaming"],
            duration: 240,
            position: 20,
            isActive: true
        )
        let artwork = PresenceArtwork(
            imageURL: "https://is1-ssl.mzstatic.com/image/thumb/Music/100x100bb.jpg",
            linkURL: "https://music.apple.com/us/album/midnight-city/123?i=456",
            artistURL: "https://music.apple.com/us/artist/m83/1234",
            imageLinkURL: "https://music.apple.com/us/album/hurry-up-were-dreaming/123"
        )

        let waiting = try XCTUnwrap(profile.makeActivity(using: sample))
        XCTAssertNil(waiting.largeImageKey)
        XCTAssertNil(waiting.largeImageText)

        let enriched = try XCTUnwrap(profile.makeActivity(using: sample, artwork: artwork))
        XCTAssertEqual(enriched.largeImageKey, artwork.imageURL)
        XCTAssertEqual(enriched.largeImageText, sample.values["album"])
        XCTAssertEqual(enriched.largeImageLinkURL, artwork.imageLinkURL)
        XCTAssertEqual(enriched.detailsURL, artwork.linkURL)
        XCTAssertEqual(enriched.stateURL, artwork.artistURL)
        XCTAssertEqual(enriched.buttons, [
            DiscordActivityButton(label: "Open in Apple Music", url: try XCTUnwrap(artwork.linkURL))
        ])

        let missingArtist = PresenceArtwork(imageURL: artwork.imageURL, linkURL: artwork.linkURL)
        let withOneButton = try XCTUnwrap(profile.makeActivity(using: sample, artwork: missingArtist))
        XCTAssertEqual(withOneButton.buttons?.map(\.label), ["Open in Apple Music"])

        profile.artworkLookup = nil
        let withoutLookup = try XCTUnwrap(profile.makeActivity(using: sample, artwork: artwork))
        XCTAssertNil(withoutLookup.largeImageKey)
        XCTAssertNil(withoutLookup.detailsURL)
    }

    func testAppleMusicTitleAndArtistStatusPackagesShareTheSameDiscordIdentity() throws {
        let titleStatus = try musicFixture()
        let artistStatus = try artistStatusMusicFixture()

        XCTAssertEqual(titleStatus.applicationID, artistStatus.applicationID)
        XCTAssertEqual(titleStatus.displayName, "Apple Music")
        XCTAssertEqual(artistStatus.displayName, "Apple Music")
        XCTAssertEqual(titleStatus.statusDisplay, .details)
        XCTAssertEqual(artistStatus.statusDisplay, .state)
        XCTAssertEqual(titleStatus.details, artistStatus.details)
        XCTAssertEqual(titleStatus.state, artistStatus.state)
    }

    func testInactiveSourceClearsUnlessConfiguredToRemainVisible() throws {
        var profile = try musicFixture()
        let sample = LivePresenceSnapshot(
            values: ["title": "A Song", "artist": "An Artist", "album": "An Album"],
            duration: 180,
            position: 90,
            isActive: false
        )

        XCTAssertNil(try profile.makeActivity(using: sample))

        profile.pauseBehavior = .showPaused
        profile.details = "{title} · {status}"
        let activity = try XCTUnwrap(profile.makeActivity(using: sample))
        XCTAssertEqual(activity.details, "A Song · Paused")
        XCTAssertEqual(activity.state, "An Artist")
        XCTAssertNil(activity.startTimestamp)
        XCTAssertNil(activity.endTimestamp)
    }

    func testAutomationTemplatesUseThePackagesDeclaredFields() throws {
        let configuration = Data("""
        {
          "source": "automation",
          "version": 1,
          "name": "Workspace",
          "applicationID": "123456789012345678",
          "details": "Editing {workspace}",
          "automation": {
            "bundleIdentifier": "org.example.editor",
            "fields": {"workspace": {"code": "pnam"}}
          }
        }
        """.utf8)
        let profile = try JSONDecoder().decode(PresenceConfiguration.self, from: configuration)
        let sample = LivePresenceSnapshot(
            values: ["workspace": "Project notes"],
            duration: nil,
            position: nil,
            isActive: true
        )
        let activity = try XCTUnwrap(profile.makeActivity(using: sample))
        XCTAssertEqual(activity.details, "Editing Project notes")
        XCTAssertNil(activity.startTimestamp)
    }

    func testStaticProfileUsesLiteralValuesAndValidatesApplicationID() throws {
        let profile = PresenceConfiguration(
            name: "Focus",
            applicationID: applicationID,
            source: .static,
            details: "Working on AnythingDiscordRPC",
            state: "Available"
        )
        let activity = try XCTUnwrap(profile.makeActivity(using: nil))

        XCTAssertEqual(activity.details, "Working on AnythingDiscordRPC")
        XCTAssertEqual(activity.state, "Available")
        XCTAssertEqual(activity.activityType, 0)
        XCTAssertNil(activity.startTimestamp)

        var invalid = profile
        invalid.applicationID = "１２３４５６７８９０１２３４５６７８"
        XCTAssertThrowsError(try invalid.validate()) { error in
            XCTAssertEqual(error as? PresenceConfigurationError, .invalidApplicationID)
        }
    }

    func testUnknownTemplateIsRejected() throws {
        var profile = try musicFixture()
        profile.details = "{title} {notSupported}"

        XCTAssertThrowsError(try profile.validate()) { error in
            XCTAssertEqual(error as? PresenceConfigurationError, .invalidTemplate("notSupported"))
        }
    }

    private func musicFixture() throws -> PresenceConfiguration {
        let bundle = Bundle(for: Self.self)
        let url = try XCTUnwrap(bundle.url(forResource: "Apple Music", withExtension: "discordrpc"))
        return try PresenceConfiguration.load(from: url)
    }

    private func configurableMusicPackage() throws -> PresenceConfiguration {
        let bundle = Bundle(for: Self.self)
        let url = try XCTUnwrap(bundle.url(forResource: "Apple Music", withExtension: "discordrpc", subdirectory: "Examples"))
        return try PresenceConfiguration.load(from: url)
    }

    private func artistStatusMusicFixture() throws -> PresenceConfiguration {
        let bundle = Bundle(for: Self.self)
        let url = try XCTUnwrap(bundle.url(forResource: "Apple Music - Artist Status", withExtension: "discordrpc"))
        return try PresenceConfiguration.load(from: url)
    }
}
