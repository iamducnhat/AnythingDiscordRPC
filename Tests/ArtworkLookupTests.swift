import XCTest
@testable import AnythingDiscordRPC

final class ArtworkLookupTests: XCTestCase {
    private let values = [
        "title": "Café Lights",
        "artist": "The Example",
        "album": "First Signals"
    ]

    func testConfigurationValidationAndTemplateRendering() throws {
        let configuration = lookupConfiguration()

        XCTAssertNoThrow(try configuration.validate(fields: Set(values.keys)))

        let url = try XCTUnwrap(ArtworkLookup.requestURL(
            for: configuration,
            values: values,
            region: "VN"
        ))
        let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
        let query = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value) })

        XCTAssertEqual(query["q"], "Café Lights The Example")
        XCTAssertEqual(query["country"], "VN")
    }

    func testExactNormalizedTitleArtistAndAlbumMatchReturnsArtworkAndLink() {
        let result = ArtworkLookup.match(
            configuration: lookupConfiguration(),
            values: values,
            rows: [row()]
        )

        XCTAssertEqual(
            result,
            PresenceArtwork(
                imageURL: "https://cdn.images.example/cover.jpg",
                linkURL: "https://music.example/items/42"
            )
        )
    }

    func testAppleArtworkUsesTrustedLargeVariantAndResolvesArtistAndAlbumLinks() {
        let configuration = ArtworkLookupConfiguration(
            endpoint: "https://itunes.apple.com/search",
            parameters: ["term": "{title} {artist}"],
            resultsKey: "results",
            matches: [
                "trackName": "title",
                "artistName": "artist",
                "collectionName": "album"
            ],
            imageKey: "artworkUrl100",
            linkKey: "trackViewUrl",
            artistLinkKey: "artistViewUrl",
            artworkLinkKey: "collectionViewUrl",
            imageSize: 1_024,
            imageHostSuffix: "mzstatic.com",
            linkHostSuffix: "apple.com",
            artistLinkHostSuffix: "apple.com",
            artworkLinkHostSuffix: "apple.com"
        )
        let originalImage = "https://is1-ssl.mzstatic.com/image/thumb/Music221/v4/98/f0/dc/98f0dcff-559c-2910-c0b1-5ba6b66748d4/25UMGIM42096.rgb.jpg/100x100bb.jpg"
        let result = ArtworkLookup.match(
            configuration: configuration,
            values: values,
            rows: [[
                "trackName": "Cafe Lights",
                "artistName": "The Example",
                "collectionName": "First Signals",
                "artworkUrl100": originalImage,
                "trackViewUrl": "https://music.apple.com/us/album/song/42?i=43",
                "artistViewUrl": "https://music.apple.com/us/artist/example/44",
                "collectionViewUrl": "https://music.apple.com/us/album/release/42"
            ]]
        )

        XCTAssertEqual(
            result,
            PresenceArtwork(
                imageURL: originalImage.replacingOccurrences(of: "100x100bb.jpg", with: "1024x1024bb.jpg"),
                linkURL: "https://music.apple.com/us/album/song/42?i=43",
                artistURL: "https://music.apple.com/us/artist/example/44",
                imageLinkURL: "https://music.apple.com/us/album/release/42",
                fallbackImageURL: originalImage
            )
        )
    }

    func testMetadataMismatchAndUntrustedHostsDoNotProduceArtwork() {
        let configuration = lookupConfiguration()

        XCTAssertNil(ArtworkLookup.match(
            configuration: configuration,
            values: values,
            rows: [row(album: "Second Signals")]
        ))
        XCTAssertNil(ArtworkLookup.match(
            configuration: configuration,
            values: values,
            rows: [row(artist: "Another Creator")]
        ))
        XCTAssertNil(ArtworkLookup.match(
            configuration: configuration,
            values: values,
            rows: [row(image: "https://images.example.attacker.invalid/cover.jpg")]
        ))
    }

    func testConflictingExactResultsAreRejected() {
        let first = row()
        let second = row(image: "https://cdn.images.example/other-cover.jpg")

        XCTAssertNil(ArtworkLookup.match(
            configuration: lookupConfiguration(),
            values: values,
            rows: [first, second]
        ))
    }

    func testValidationRejectsUnknownFieldsAndUnsafeEndpoint() {
        let base = lookupConfiguration()
        let unknownField = ArtworkLookupConfiguration(
            endpoint: base.endpoint,
            parameters: ["q": "{missing}"],
            resultsKey: base.resultsKey,
            matches: base.matches,
            imageKey: base.imageKey,
            linkKey: base.linkKey,
            imageHostSuffix: base.imageHostSuffix,
            linkHostSuffix: base.linkHostSuffix,
            buttonLabel: base.buttonLabel
        )

        XCTAssertThrowsError(try unknownField.validate(fields: Set(values.keys))) { error in
            XCTAssertEqual(error as? ArtworkLookupConfigurationError, .unknownTemplateField("missing"))
        }

        let unsafeEndpoint = ArtworkLookupConfiguration(
            endpoint: "http://catalog.example/search",
            parameters: ["q": "{title}"],
            resultsKey: "items",
            matches: ["name": "title"],
            imageKey: "cover",
            linkKey: nil,
            imageHostSuffix: nil,
            linkHostSuffix: nil,
            buttonLabel: nil
        )
        XCTAssertThrowsError(try unsafeEndpoint.validate(fields: Set(values.keys))) { error in
            XCTAssertEqual(error as? ArtworkLookupConfigurationError, .invalidEndpoint)
        }
    }

    private func lookupConfiguration() -> ArtworkLookupConfiguration {
        ArtworkLookupConfiguration(
            endpoint: "https://catalog.example/search",
            parameters: [
                "q": "{title} {artist}",
                "country": "{region}"
            ],
            resultsKey: "items",
            matches: [
                "name": "title",
                "creator": "artist",
                "release": "album"
            ],
            imageKey: "cover",
            linkKey: "url",
            imageHostSuffix: "images.example",
            linkHostSuffix: "music.example",
            buttonLabel: "Open item"
        )
    }

    private func row(
        title: String = "Cafe Lights",
        artist: String = "the example",
        album: String = "First Signals",
        image: String = "https://cdn.images.example/cover.jpg",
        link: String = "https://music.example/items/42"
    ) -> [String: String] {
        [
            "name": title,
            "creator": artist,
            "release": album,
            "cover": image,
            "url": link
        ]
    }
}
