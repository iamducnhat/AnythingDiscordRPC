import Foundation
import os

@MainActor
final class PresenceController {
    enum Status: Equatable {
        case stopped
        case waitingForSource
        case gettingSource
        case connecting
        case published
        case publishedWithoutArtwork
        case automationPermissionRequired
        case issue(String)

        var title: String {
            switch self {
            case .stopped: "Sharing is off"
            case .waitingForSource: "Waiting for source activity"
            case .gettingSource: "Checking activity source…"
            case .connecting: "Connecting to Discord…"
            case .published: "Sharing on Discord"
            case .publishedWithoutArtwork: "Sharing on Discord · image unavailable"
            case .automationPermissionRequired: "Automation permission required"
            case .issue(let detail): detail
            }
        }

        var isPublished: Bool {
            self == .published || self == .publishedWithoutArtwork
        }
    }

    var onStatusChange: (() -> Void)?
    private var sessions: [String: PresenceSession] = [:]

    func status(for name: String) -> Status {
        sessions.values.first { $0.profile?.name == name }?.status ?? .stopped
    }

    func use(_ profiles: [PresenceConfiguration]) {
        let enabledIDs = Set(profiles.map(\.applicationID))
        for (id, session) in sessions where !enabledIDs.contains(id) && session.profile != nil {
            retire(session, applicationID: id)
        }
        for profile in profiles {
            let id = profile.applicationID
            let session = sessions[id] ?? PresenceSession()
            sessions[id] = session
            session.onStatusChange = { [weak self] in self?.onStatusChange?() }
            session.use(profile)
        }
    }

    func retry(_ profile: PresenceConfiguration) {
        guard let session = sessions[profile.applicationID], session.profile == profile else { return }
        session.use(profile, force: true)
    }

    func stop() async {
        use([])
        let closing = sessions.values.compactMap(\.task)
        for task in closing { await task.value }
    }

    private func retire(_ session: PresenceSession, applicationID: String) {
        session.use(nil)
        let task = session.task
        let generation = session.generation
        Task { [weak self, weak session] in
            await task?.value
            guard let self, let session, self.sessions[applicationID] === session,
                  session.generation == generation else { return }
            self.sessions.removeValue(forKey: applicationID)
        }
    }
}

@MainActor
private final class PresenceSession {
    typealias Status = PresenceController.Status

    var onStatusChange: (() -> Void)?
    private(set) var status: Status = .stopped {
        didSet {
            if status != oldValue {
                Self.log.info("Presence status: \(self.status.title, privacy: .public)")
                onStatusChange?()
            }
        }
    }

    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "AnythingDiscordRPC", category: "Presence")
    private let source = AutomationSourceReader()
    private let artwork = ArtworkLookup()
    private(set) var task: Task<Void, Never>?
    private(set) var profile: PresenceConfiguration?
    private(set) var generation = 0

    func use(_ profile: PresenceConfiguration?, force: Bool = false) {
        guard force || self.profile != profile else { return }
        generation += 1
        let previousTask = task
        previousTask?.cancel()
        self.profile = profile
        status = switch profile?.source {
        case .automation, .localState: .gettingSource
        case nil: .stopped
        default: .connecting
        }
        task = Task { [weak self] in
            await previousTask?.value
            guard !Task.isCancelled, let self, let profile else { return }
            await self.publish(profile)
        }
    }

    private func publish(_ profile: PresenceConfiguration) async {
        let discord = DiscordRPCProcess()
        let codexRollout = profile.localState?.reader == .codexRollout ? CodexRolloutPresence() : nil
        let pollInterval: Duration
        if codexRollout != nil {
            pollInterval = .seconds(2)
        } else {
            pollInterval = profile.source == .static ? .seconds(5) : .seconds(3)
        }
        let clock = ContinuousClock()
        var connected = false
        var published: DiscordActivity?
        var nextAttempt = clock.now
        var retryDelay = 2

        while !Task.isCancelled {
            let activity: DiscordActivity?
            do {
                var snapshot: LivePresenceSnapshot?
                if let configuration = profile.automation, profile.source == .automation {
                    snapshot = try await source.snapshot(for: configuration)
                } else if let local = profile.localState, profile.source == .localState {
                    if let codexRollout {
                        snapshot = await codexRollout.snapshot()
                    } else {
                        snapshot = local.snapshot(in: ProfileStore.inputsDirectory)
                    }
                }
                let sampledAt = Date()
                try Task.checkCancellation()

                var resolvedArtwork: PresenceArtwork?
                if let snapshot, snapshot.isActive || profile.pauseBehavior == .showPaused,
                   let lookup = profile.artworkLookup {
                    resolvedArtwork = await artwork.artwork(for: lookup, values: snapshot.values)
                }

                try Task.checkCancellation()
                activity = try profile.makeActivity(using: snapshot, now: sampledAt, artwork: resolvedArtwork)
            } catch is CancellationError {
                break
            } catch AutomationSourceError.permissionDenied {
                if !Task.isCancelled { status = .automationPermissionRequired }
                break
            } catch {
                if connected {
                    if published != nil { try? await discord.clearActivity() }
                    await discord.disconnect()
                    connected = false
                    published = nil
                }
                guard !Task.isCancelled else { break }
                status = .issue(error.localizedDescription)
                try? await Task.sleep(for: .seconds(5))
                continue
            }

            if let activity {
                if clock.now >= nextAttempt {
                    do {
                        if !connected {
                            status = .connecting
                            try await discord.connect(applicationID: profile.applicationID)
                            connected = true
                        }
                        try Task.checkCancellation()
                        if published?.isEquivalent(to: activity) != true {
                            try await discord.setActivity(activity)
                            if (profile.artworkLookup != nil || profile.urlRoute?.artwork != nil), activity.largeImageKey != nil {
                                Self.log.info("Discord accepted an activity with cover artwork")
                            }
                            published = activity
                        } else {
                            try await discord.checkConnection()
                        }
                        try Task.checkCancellation()
                        retryDelay = 2
                        status = profile.urlRoute?.artwork?.required == true && activity.largeImageKey == nil
                            ? .publishedWithoutArtwork : .published
                    } catch is CancellationError {
                        break
                    } catch {
                        await discord.disconnect()
                        connected = false
                        published = nil
                        guard !Task.isCancelled else { break }
                        status = .issue(error.localizedDescription)
                        nextAttempt = clock.now.advanced(by: .seconds(retryDelay))
                        retryDelay = min(retryDelay * 2, 30)
                    }
                }
            } else {
                if connected {
                    if published != nil { try? await discord.clearActivity() }
                    await discord.disconnect()
                    connected = false
                    published = nil
                }
                guard !Task.isCancelled else { break }
                nextAttempt = clock.now
                retryDelay = 2
                status = .waitingForSource
            }

            try? await Task.sleep(for: pollInterval)
        }

        if connected, published != nil { try? await discord.clearActivity() }
        await discord.disconnect()
    }

}
