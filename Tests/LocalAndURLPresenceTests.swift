import XCTest
@testable import AnythingDiscordRPC

final class LocalAndURLPresenceTests: XCTestCase {
    func testCodexPackageUsesItsNameAsTheTitleAndPublishesStatusSeparately() throws {
        let profile = try examplePackage("Codex")
        let startedAt: TimeInterval = 1_800_000_000
        let snapshot = LivePresenceSnapshot(
            values: [
                "status": "thinking", "detail": "Thinking", "summary": "GPT-6 · 2.3k tokens",
                "totalSummary": "3.5k tokens",
            ],
            duration: nil,
            position: nil,
            isActive: true,
            startedAt: startedAt
        )
        let activity = try XCTUnwrap(profile.makeActivity(using: snapshot, now: Date(timeIntervalSince1970: startedAt + 5)))
        XCTAssertEqual(activity.displayName, "Codex")
        XCTAssertEqual(activity.details, "Thinking")
        XCTAssertEqual(activity.state, "GPT-6 · 2.3k tokens")
        XCTAssertEqual(activity.statusDisplayType, 0)
        XCTAssertEqual(activity.activityType, 3)
        XCTAssertEqual(activity.largeImageText, "Codex · 3.5k tokens total")
        XCTAssertEqual(activity.startTimestamp, Int64(startedAt))
    }

    func testBuiltInCodexReaderAcceptsOnlyStatusAndDetail() throws {
        let data = Data("""
        {
          "version":1, "name":"Codex", "applicationID":"1522026697908813864", "source":"localState",
          "details":"{detail}",
          "localState":{"reader":"codexRollout","fields":["status","detail"]}
        }
        """.utf8)
        let profile = try JSONDecoder().decode(PresenceConfiguration.self, from: data)
        try profile.validate()
        XCTAssertEqual(profile.localState?.reader, .codexRollout)

        let withFile = LocalPresenceSource(
            file: "codex.json", fields: ["detail"], maximumAgeSeconds: nil, reader: .codexRollout
        )
        XCTAssertThrowsError(try withFile.validate())
        let withPrompt = LocalPresenceSource(
            file: nil, fields: ["prompt"], maximumAgeSeconds: nil, reader: .codexRollout
        )
        XCTAssertThrowsError(try withPrompt.validate())
    }

    func testLocalStateUsesAllowedFieldsAndRejectsStaleFile() throws {
        let data = Data("""
        {
          "version": 1,
          "name": "Writing assistant",
          "applicationID": "123456789012345678",
          "source": "localState",
          "details": "{status}",
          "state": "{detail}",
          "includeTrackTimestamps": true,
          "localState": {"file":"status.json","fields":["status","detail"],"maximumAgeSeconds":30}
        }
        """.utf8)
        let profile = try JSONDecoder().decode(PresenceConfiguration.self, from: data)
        let source = try XCTUnwrap(profile.localState)
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "status.json")
        let now = Date()
        let startedAt = floor(now.timeIntervalSince1970 - 40)
        try JSONSerialization.data(withJSONObject: [
            "status": "Working", "detail": "Using a tool", "startedAt": startedAt, "prompt": "private"
        ]).write(to: file, options: .atomic)

        let snapshot = try XCTUnwrap(source.snapshot(in: directory, now: now))
        XCTAssertNil(snapshot.values["prompt"])
        let activity = try XCTUnwrap(profile.makeActivity(using: snapshot, now: now))
        XCTAssertEqual(activity.details, "Working")
        XCTAssertEqual(activity.state, "Using a tool")
        XCTAssertEqual(activity.startTimestamp, Int64(startedAt))
        XCTAssertNil(activity.endTimestamp)

        try FileManager.default.setAttributes([.modificationDate: now.addingTimeInterval(-40)], ofItemAtPath: file.path)
        XCTAssertNil(source.snapshot(in: directory, now: now))
    }

    func testBoardOnlyRouteWaitsForImageAndEmitsNoLabels() throws {
        let route = URLActivityRoute(
            field: "url",
            hosts: ["www.example.com"],
            defaultDetail: "Board",
            stripLocalePrefix: nil,
            rules: [],
            artwork: URLActivityRoute.Artwork(
                sourceParameter: "fen",
                endpoint: "https://image.example/b/{value}.png?theme=green",
                targetParameter: nil,
                allowedCharacters: "12345678/Kk",
                required: true,
                firstTokenOnly: true
            )
        )
        let profile = PresenceConfiguration(
            name: "Board", applicationID: "123456789012345678", source: .automation,
            displayName: "Board",
            automation: AutomationSourceConfiguration(
                bundleIdentifier: "org.example.browser", fields: ["url": AutomationProperty(code: "pURL")]
            ),
            urlRoute: route
        )
        func activity(for url: String) throws -> DiscordActivity? {
            try profile.makeActivity(using: LivePresenceSnapshot(
                values: ["url": url], duration: nil, position: nil, isActive: true
            ))
        }

        XCTAssertNil(try activity(for: "https://www.example.com/game/1"))
        XCTAssertNil(try activity(for: "https://www.example.com/analysis?fen=other-content"))
        let board = try XCTUnwrap(activity(for: "https://www.example.com/analysis?fen=K7/8/8/8/8/8/8/7k+b+-+a3+4+25"))
        let image = try XCTUnwrap(board.largeImageKey)
        let query = URLComponents(string: image)?.queryItems ?? []
        XCTAssertEqual(query.first(where: { $0.name == "theme" })?.value, "green")
        XCTAssertEqual(URLComponents(string: image)?.path, "/b/K7/8/8/8/8/8/8/7k.png")
        XCTAssertNil(query.first(where: { $0.name == "fen" }))
        XCTAssertNil(board.details)
        XCTAssertNil(board.state)
        XCTAssertNil(board.largeImageText)
        XCTAssertTrue(board.buttons?.isEmpty == true)
    }

    func testChessPackagesPublishRecognizedGamesWithOrWithoutABoard() throws {
        for name in ["Chess.com", "Chess.com - Chrome"] {
            let profile = try examplePackage(name)
            func activity(for url: String) throws -> DiscordActivity? {
                try profile.makeActivity(
                    using: LivePresenceSnapshot(values: ["url": url], duration: nil, position: nil, isActive: true),
                    safariBoardPosition: { _ in nil }
                )
            }

            let live = try XCTUnwrap(activity(for: "https://www.chess.com/vi/game/live/123?ref=private"))
            XCTAssertEqual(live.displayName, "Chess.com")
            XCTAssertEqual(live.activityType, 0)
            XCTAssertNil(live.details)
            XCTAssertNil(live.state)
            XCTAssertNil(live.startTimestamp)
            XCTAssertNil(live.largeImageKey)
            XCTAssertTrue(live.buttons?.isEmpty == true)
            XCTAssertNotNil(try activity(for: "https://www.chess.com/play/computer"))
            XCTAssertNil(try activity(for: "https://www.chess.com/game/live-news/123"))
            XCTAssertNil(try activity(for: "https://www.chess.com/news"))
            XCTAssertNil(try activity(for: "https://chess.com.example.org/game/live/123"))

            let preview = try XCTUnwrap(activity(for: "https://www.chess.com/analysis?fen=K7/8/8/8/8/8/8/7k+b+-+a3+4+25&ref=private"))
            let imageURL = try XCTUnwrap(preview.largeImageKey.flatMap { URLComponents(string: $0) })
            XCTAssertEqual(imageURL.host, "chessvg.com")
            XCTAssertEqual(imageURL.path, "/b/K7/8/8/8/8/8/8/7k.png")
            XCTAssertFalse(imageURL.queryItems?.contains(where: { $0.name == "ref" }) ?? false)
        }
    }

    func testChessPackagesIgnorePositionsOutsideSupportedPages() throws {
        let placement = "K7/8/8/8/8/8/8/7k"
        for name in ["Chess.com", "Chess.com - Chrome"] {
            let profile = try examplePackage(name)
            for url in [
                "https://www.chess.com/news?fen=K",
                "https://www.chess.com/vi/news?fen=\(placement)",
                "https://chess.com/?fen=\(placement)",
                "https://www.chess.com/game/live-news?fen=\(placement)",
                "https://chess.com:8443/analysis?fen=\(placement)",
            ] {
                let snapshot = LivePresenceSnapshot(values: ["url": url], duration: nil, position: nil, isActive: true)
                let activity = try profile.makeActivity(using: snapshot) { _ in
                    XCTFail("Should not read the board on \(url)")
                    return placement
                }
                XCTAssertNil(activity, "\(name) accepted \(url)")
            }
        }
    }

    func testCustomChessTemplateWithoutFallbackPathsStillAcceptsAPosition() throws {
        let route = URLActivityRoute(
            field: "url", hosts: ["www.chess.com"], defaultDetail: "Study", stripLocalePrefix: false,
            rules: [], artwork: .init(
                sourceParameter: "fen", endpoint: "https://images.example.org/{value}.png",
                targetParameter: nil, allowedCharacters: "Kk12345678/", required: false, firstTokenOnly: true
            )
        )
        let position = "K7/8/8/8/8/8/8/7k"
        let url = "https://www.chess.com/analysis?fen=\(position)"
        let snapshot = LivePresenceSnapshot(values: ["url": url], duration: nil, position: nil, isActive: true)
        let (_, art) = try XCTUnwrap(route.resolve(snapshot))
        XCTAssertEqual(art?.imageURL, "https://images.example.org/\(position).png")
    }

    func testChessPackagesKeepTheNameButDropMalformedPositions() throws {
        for name in ["Chess.com", "Chess.com - Chrome"] {
            let profile = try examplePackage(name)
            for fen in ["K", "K7/8/8/8/8/8/7k", "K7/8/8/8/8/8/8/6k", "K7/8/8/8/8/8/8/8k",
                        "K7/44/8/8/8/8/8/7k", "K7/8/8/8/8/8/8/7k&fen=K"] {
                let url = "https://chess.com/analysis?fen=\(fen)"
                let snapshot = LivePresenceSnapshot(values: ["url": url], duration: nil, position: nil, isActive: true)
                let activity = try XCTUnwrap(profile.makeActivity(using: snapshot, safariBoardPosition: { _ in nil }))
                XCTAssertEqual(activity.displayName, "Chess.com")
                XCTAssertNil(activity.largeImageKey, "\(name) used \(fen)")
            }
        }
    }

    func testOnlySafariUsesTheVisibleBoardBeforeTheURLPosition() throws {
        let visible = "k7/8/8/4P3/8/8/8/7K"
        let query = "K7/8/8/8/8/8/8/7k"
        let url = "https://chess.com:443/en/analysis?fen=\(query)%20b%20-%20-%204%2025&ref=private"
        let snapshot = LivePresenceSnapshot(values: ["url": url], duration: nil, position: nil, isActive: true)
        for name in ["Chess.com", "Chess.com - Chrome"] {
            let profile = try examplePackage(name)
            let activity = try XCTUnwrap(profile.makeActivity(using: snapshot) { _ in
                XCTAssertEqual(name, "Chess.com")
                return visible
            })
            let position = name == "Chess.com" ? visible : query
            let image = try XCTUnwrap(activity.largeImageKey.flatMap(URL.init(string:)))
            XCTAssertEqual(image.path, "/b/\(position).png")
            XCTAssertFalse(image.absoluteString.contains("private"))
        }
    }

    func testSafariChessBoardUsesTheCurrentPositionWithoutIncludingThePageURL() throws {
        let profile = try examplePackage("Chess.com")
        let route = try XCTUnwrap(profile.urlRoute)
        let gameURL = "https://www.chess.com/game/live/123?ref=private"
        let snapshot = LivePresenceSnapshot(values: ["url": gameURL], duration: nil, position: nil, isActive: true)
        let board = "k7/8/8/4P3/8/8/8/7K"
        let (adapted, art) = try XCTUnwrap(route.resolve(snapshot) { url in
            XCTAssertEqual(url.absoluteString, gameURL)
            return board
        })
        XCTAssertNil(adapted.values["url"])
        let imageURL = try XCTUnwrap(art.flatMap { URLComponents(string: $0.imageURL) })
        XCTAssertEqual(imageURL.path, "/b/\(board).png")
        XCTAssertFalse(imageURL.queryItems?.contains(where: { $0.name == "ref" }) ?? false)

        XCTAssertTrue(SafariBoardSnapshot.isPiecePlacement(board))
        XCTAssertFalse(SafariBoardSnapshot.isPiecePlacement("8/8/8/8/8/8/8/9"))
        XCTAssertFalse(SafariBoardSnapshot.isPiecePlacement("8/8/8/8/8/8/8/K6K1"))
        XCTAssertNil(SafariBoardSnapshot.pageIdentity(for: try XCTUnwrap(URL(string: "https://www.chess.com.invalid/game/live/123"))))
        XCTAssertNotEqual(
            SafariBoardSnapshot.pageIdentity(for: try XCTUnwrap(URL(string: gameURL))),
            SafariBoardSnapshot.pageIdentity(for: try XCTUnwrap(URL(string: "https://www.chess.com/game/live/124")))
        )
    }

    func testURLRouteMatchesExactHostsAndBuildsImageOnlyForAllowedQuery() throws {
        let data = Data("""
        {
          "version": 1,
          "name": "Board site",
          "applicationID": "123456789012345678",
          "source": "automation",
          "details": "{activity}",
          "automation": {"bundleIdentifier":"org.example.browser","fields":{"url":{"code":"pURL"}}},
          "urlRoute": {
            "field": "url",
            "hosts": ["www.example.com"],
            "defaultDetail": "Browsing",
            "rules": [{"path":"/analysis","detail":"Reading a board"}],
            "artwork": {
              "sourceParameter":"fen",
              "endpoint":"https://image.example/export",
              "targetParameter":"fen",
              "allowedCharacters":"prnbqkPRNBQKwacdefgh0123456789/ -+"
            }
          }
        }
        """.utf8)
        let profile = try JSONDecoder().decode(PresenceConfiguration.self, from: data)
        func publish(_ url: String) throws -> DiscordActivity? {
            try profile.makeActivity(using: LivePresenceSnapshot(
                values: ["url": url], duration: nil, position: nil, isActive: true
            ))
        }

        XCTAssertNil(try publish("https://www.example.com.attacker.example/analysis?fen=8"))
        XCTAssertNil(try publish("https://user@www.example.com/analysis?fen=8"))
        let withPosition = try XCTUnwrap(publish("https://www.example.com/analysis/?fen=8/8/8/8/8/8/8/8&secret=private"))
        XCTAssertEqual(withPosition.details, "Reading a board")
        let image = try XCTUnwrap(withPosition.largeImageKey)
        XCTAssertTrue(image.hasPrefix("https://image.example/export?fen="))
        XCTAssertFalse(image.contains("secret"))
        XCTAssertNil(try publish("https://www.example.com/analysis?fen=8&fen=8")?.largeImageKey)
        XCTAssertEqual(try publish("https://www.example.com/analysis-notes")?.details, "Browsing")
    }

    private func examplePackage(_ name: String) throws -> PresenceConfiguration {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "discordrpc", subdirectory: "Examples"))
        return try PresenceConfiguration.load(from: url)
    }
}
