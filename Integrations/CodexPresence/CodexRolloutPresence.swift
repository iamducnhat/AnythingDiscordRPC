import AppKit
import CoreFoundation
import Foundation

/// Reads only the durable event tags and timestamps in Codex's local rollout logs.
/// The payload is reduced to generic public status labels before it leaves this actor.
actor CodexRolloutPresence {
    private struct Candidate {
        let url: URL
        let modifiedAt: Date
    }

    private struct Activity {
        var status: String
        var detail: String
        var lastEventAt: Date
        var terminal: Bool
    }

    private enum Provenance {
        case unknown
        case primary
        case subagent
    }

    private struct FileState {
        var offset: UInt64 = 0
        var partialLine = Data()
        var provenance: Provenance = .unknown
        var needsMetadataPrefixScan = true
        var model: ModelContext?
        var latestTokenSample: TokenSample?
        var sessionCreatedAt: Date?
        var tokenSamples: [TokenSample] = []
        var activity: Activity?
        var modifiedAt: Date?
    }

    private struct ModelContext {
        let label: String?
        let recordedAt: Date?
    }

    private struct ModelSignal {
        let label: String
        let recordedAt: Date
    }

    private struct TokenSample {
        let total: Int
        let recordedAt: Date?
        let modelLabel: String?
        var responseTokens: Int? = nil
    }

    private struct UsageCursor {
        var total: Int
        var recordedAt: Date?
        var hasResponseRecords = false
        var recentSamples: [TokenSample] = []
    }

    private static let sessionFolder = "sessions"
    private static let rolloutPrefix = "rollout-"
    private static let maximumScannedEntries = 16_384
    private static let maximumCandidates = 48
    private static let maximumPrefixBytes = 32 * 1_024
    private static let maximumInitialTailBytes = 128 * 1_024
    private static let maximumIncrementalReadBytes = 64 * 1_024
    private static let maximumModelRecoveryBytes = 4 * 1_024 * 1_024
    private static let maximumLineBytes = 64 * 1_024
    private static let rescanInterval: TimeInterval = 2
    private static let processCheckInterval: TimeInterval = 3
    private static let modelRotationInterval: TimeInterval = 6
    private static let activeFreshness: TimeInterval = 90
    private static let terminalFreshness: TimeInterval = 30
    private static let fractionalTimestamp = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    private static let wholeSecondTimestamp = Date.ISO8601FormatStyle()

    private let root: URL
    private let now: () -> Date
    private let processIsRunning: () -> Bool
    private var candidates: [Candidate] = []
    private var states: [String: FileState] = [:]
    private var lastScanAt: Date?
    private var lastProcessCheckAt: Date?
    private var cachedProcessIsRunning = false
    private var usageWindowOpenedAt: Date?
    private var usageCursors: [String: UsageCursor] = [:]
    private var accumulatedTokens = 0
    private var firstTokenAt: Date?
    private var modelTokens: [String: Int] = [:]
    private var latestModelSignal: ModelSignal?
    private var modelRotationStartedAt: Date?

    /// `root` is the Codex home directory containing `sessions`, not the sessions directory.
    /// Passing a root and process checker makes file fixtures testable without altering the
    /// machine's CODEX_HOME or requiring process access.
    init(
        root: URL? = nil,
        now: @escaping () -> Date = { Date() },
        processIsRunning: @escaping () -> Bool = CodexRolloutPresence.isCodexRunning
    ) {
        self.root = (root ?? Self.defaultCodexHome()).standardizedFileURL
        self.now = now
        self.processIsRunning = processIsRunning
    }

    func snapshot() -> LivePresenceSnapshot? {
        let currentTime = now()
        guard codexIsRunning(at: currentTime) else {
            resetUsageWindow()
            return nil
        }
        if usageWindowOpenedAt == nil {
            usageWindowOpenedAt = currentTime
        }

        if lastScanAt.map({ currentTime.timeIntervalSince($0) >= Self.rescanInterval }) ?? true {
            candidates = Self.findCandidates(root: root, now: currentTime)
            let candidatePaths = Set(candidates.map { $0.url.path })
            states = states.filter { candidatePaths.contains($0.key) }
            lastScanAt = currentTime
        }

        var primaryStates: [(Candidate, FileState)] = []
        for candidate in candidates {
            // A URL from the directory scan can still hold the file size from its previous read.
            let url = URL(fileURLWithPath: candidate.url.path)
            guard let metadata = try? url.resourceValues(forKeys: [
                .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey
            ]), metadata.isRegularFile == true, metadata.isSymbolicLink != true,
               let size = metadata.fileSize, size > 0,
               let modifiedAt = metadata.contentModificationDate else {
                states.removeValue(forKey: candidate.url.path)
                continue
            }

            var state = states[candidate.url.path] ?? FileState()
            Self.readMetadataPrefixIfNeeded(from: url, into: &state)
            if case .subagent = state.provenance {
                states[candidate.url.path] = state
                continue
            }
            Self.consumeNewEvents(
                from: url,
                size: UInt64(size),
                modifiedAt: modifiedAt,
                state: &state
            )
            Self.readMetadataPrefixIfNeeded(from: url, into: &state)
            if case .subagent = state.provenance {
                states[candidate.url.path] = state
                continue
            }
            states[candidate.url.path] = state
            if case .unknown = state.provenance { continue }
            if case .subagent = state.provenance { continue }
            if let usageWindowOpenedAt {
                observeUsage(
                    state.tokenSamples,
                    latestSample: state.latestTokenSample,
                    sessionCreatedAt: state.sessionCreatedAt,
                    path: candidate.url.path,
                    windowOpenedAt: usageWindowOpenedAt,
                    now: currentTime
                )
            }
            if let model = state.model, let label = model.label,
               let recordedAt = [model.recordedAt, state.activity?.lastEventAt].compactMap({ $0 }).max() {
                noteModelSignal(ModelSignal(label: label, recordedAt: recordedAt), observedAt: currentTime)
            }
            state.tokenSamples.removeAll(keepingCapacity: true)
            states[candidate.url.path] = state
            primaryStates.append((candidate, state))
        }

        let snapshotModel = modelForSnapshot(at: currentTime)
        let totalSummary = Self.compactTokenSummary(accumulatedTokens)
        guard let selected = primaryStates.max(by: { lhs, rhs in
            let lhsTime = lhs.1.activity?.lastEventAt ?? lhs.0.modifiedAt
            let rhsTime = rhs.1.activity?.lastEventAt ?? rhs.0.modifiedAt
            return lhsTime < rhsTime
        }), let activity = selected.1.activity,
           (-30...(activity.terminal ? Self.terminalFreshness : Self.activeFreshness))
            .contains(currentTime.timeIntervalSince(activity.lastEventAt)) else {
            return makeSnapshot(status: "idle", detail: "Ready", model: snapshotModel, totalSummary: totalSummary)
        }

        return makeSnapshot(
            status: activity.status,
            detail: activity.detail,
            model: snapshotModel,
            totalSummary: totalSummary
        )
    }

    private func resetUsageWindow() {
        usageWindowOpenedAt = nil
        usageCursors.removeAll(keepingCapacity: true)
        accumulatedTokens = 0
        firstTokenAt = nil
        modelTokens.removeAll(keepingCapacity: true)
        latestModelSignal = nil
        modelRotationStartedAt = nil
    }

    private func observeUsage(
        _ samples: [TokenSample],
        latestSample: TokenSample?,
        sessionCreatedAt: Date?,
        path: String,
        windowOpenedAt: Date,
        now: Date
    ) {
        let samples = samples.isEmpty ? latestSample.map { [$0] } ?? [] : samples
        guard let latest = latestSample ?? samples.last else { return }

        if var cursor = usageCursors[path] {
            for sample in samples { update(cursor: &cursor, with: sample, observedAt: now) }
            usageCursors[path] = cursor
            return
        }

        let isNewSession = sessionCreatedAt.map {
            $0 >= windowOpenedAt && $0 <= now.addingTimeInterval(30)
        } ?? false
        var cursor: UsageCursor
        if isNewSession {
            let first = samples[0]
            let initialTotal = first.responseTokens.map { first.total - $0 } ?? 0
            cursor = UsageCursor(total: initialTotal, recordedAt: nil)
            for sample in samples { update(cursor: &cursor, with: sample, observedAt: now) }
        } else if let baselineIndex = samples.lastIndex(where: {
            guard let recordedAt = $0.recordedAt else { return false }
            return recordedAt <= windowOpenedAt
        }) {
            let baseline = samples[baselineIndex]
            cursor = UsageCursor(total: baseline.total, recordedAt: baseline.recordedAt,
                                 hasResponseRecords: baseline.responseTokens != nil, recentSamples: [baseline])
            for sample in samples.dropFirst(baselineIndex + 1) {
                update(cursor: &cursor, with: sample, observedAt: now)
            }
        } else if let firstPostWindowIndex = samples.firstIndex(where: {
            guard let recordedAt = $0.recordedAt else { return false }
            return recordedAt > windowOpenedAt
        }) {
            // A response record gives the exact first increment even if the previous total is
            // outside the bounded tail. A legacy snapshot provides a baseline only.
            let first = samples[firstPostWindowIndex]
            let initialTotal = first.total - (first.responseTokens ?? 0)
            cursor = UsageCursor(total: initialTotal, recordedAt: first.recordedAt)
            for sample in samples.dropFirst(firstPostWindowIndex) {
                update(cursor: &cursor, with: sample, observedAt: now)
            }
        } else {
            cursor = UsageCursor(total: latest.total, recordedAt: latest.recordedAt)
        }
        usageCursors[path] = cursor
    }

    private func update(cursor: inout UsageCursor, with sample: TokenSample, observedAt: Date) {
        if cursor.hasResponseRecords, sample.responseTokens == nil { return }
        if cursor.recentSamples.contains(where: {
            $0.total == sample.total && $0.recordedAt == sample.recordedAt && $0.responseTokens == sample.responseTokens
        }) {
            return
        }
        if let recordedAt = sample.recordedAt,
           let previousAt = cursor.recordedAt,
           recordedAt < previousAt {
            // A log can be truncated and replayed. Ignore stale token_count records instead of
            // moving the cursor backwards and allowing old usage to be counted again.
            return
        }
        if sample.total > cursor.total {
            let delta = sample.total - cursor.total
            accumulatedTokens = Self.addingTokens(delta, to: accumulatedTokens)
            let openedAt = usageWindowOpenedAt ?? observedAt
            let tokenAt = min(max(sample.recordedAt ?? observedAt, openedAt), observedAt)
            firstTokenAt = min(firstTokenAt ?? tokenAt, tokenAt)
            if let label = sample.modelLabel {
                let modelDelta = min(delta, sample.responseTokens ?? delta)
                modelTokens[label] = Self.addingTokens(modelDelta, to: modelTokens[label, default: 0])
                noteModelSignal(ModelSignal(label: label, recordedAt: tokenAt), observedAt: observedAt)
            }
        }
        // A lower cumulative total starts a fresh upstream counter epoch. Keep the grand total,
        // and use the lower value as the baseline for its next positive delta.
        cursor.total = sample.total
        if sample.responseTokens != nil { cursor.hasResponseRecords = true }
        if let recordedAt = sample.recordedAt { cursor.recordedAt = recordedAt }
        cursor.recentSamples.append(sample)
        if cursor.recentSamples.count > 256 {
            cursor.recentSamples.removeFirst(cursor.recentSamples.count - 256)
        }
    }

    private static func addingTokens(_ amount: Int, to total: Int) -> Int {
        let (sum, overflow) = total.addingReportingOverflow(amount)
        return overflow ? Int.max : sum
    }

    private func noteModelSignal(_ signal: ModelSignal, observedAt: Date) {
        if let previous = latestModelSignal, signal.recordedAt <= previous.recordedAt { return }
        latestModelSignal = signal
        modelRotationStartedAt = observedAt
    }

    private func modelForSnapshot(at date: Date) -> String? {
        guard let preferred = latestModelSignal?.label else { return nil }
        let models = [preferred] + modelTokens.keys.filter { $0 != preferred }.sorted()
        guard models.count > 1, let startedAt = modelRotationStartedAt else { return preferred }
        let seconds = max(0, date.timeIntervalSince(startedAt))
        let cycle = Self.modelRotationInterval * Double(models.count)
        let slot = Int(seconds.truncatingRemainder(dividingBy: cycle) / Self.modelRotationInterval)
        return models[slot]
    }

    private func codexIsRunning(at date: Date) -> Bool {
        if let lastProcessCheckAt,
           date.timeIntervalSince(lastProcessCheckAt) < Self.processCheckInterval {
            return cachedProcessIsRunning
        }
        cachedProcessIsRunning = processIsRunning()
        lastProcessCheckAt = date
        return cachedProcessIsRunning
    }

    private func makeSnapshot(
        status: String,
        detail: String,
        model: String?,
        totalSummary: String
    ) -> LivePresenceSnapshot {
        let summary = model.map { "\($0) · \(Self.compactTokenSummary(modelTokens[$0, default: 0]))" }
            ?? totalSummary
        return LivePresenceSnapshot(
            values: [
                "status": status,
                "detail": detail,
                "summary": summary,
                "totalSummary": totalSummary,
                "statusLine": "\(detail) · \(summary)",
            ],
            duration: nil,
            position: nil,
            isActive: true,
            startedAt: firstTokenAt?.timeIntervalSince1970
        )
    }

    private static func defaultCodexHome() -> URL {
        if let configured = ProcessInfo.processInfo.environment["CODEX_HOME"],
           !configured.isEmpty, configured.hasPrefix("/") {
            return URL(fileURLWithPath: configured, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".codex", isDirectory: true)
    }

    private static func findCandidates(root: URL, now: Date) -> [Candidate] {
        let sessions = root.appendingPathComponent(sessionFolder, isDirectory: true)
        let resourceKeys: [URLResourceKey] = [
            .isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey,
        ]
        guard isDirectory(sessions),
              let enumerator = FileManager.default.enumerator(
                at: sessions, includingPropertiesForKeys: resourceKeys,
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
              ) else { return [] }

        var found: [Candidate] = []
        for _ in 0..<maximumScannedEntries {
            guard let url = enumerator.nextObject() as? URL else { break }
            let level = enumerator.level
            let name = url.lastPathComponent
            if level < 4 {
                let expectedDigits = level == 1 ? 4 : 2
                if name.utf8.count != expectedDigits || !name.utf8.allSatisfy({ (48...57).contains($0) }) {
                    enumerator.skipDescendants()
                }
                continue
            }

            enumerator.skipDescendants()
            guard level == 4, name.hasPrefix(rolloutPrefix), url.pathExtension == "jsonl",
                  let metadata = try? url.resourceValues(forKeys: Set(resourceKeys)),
                  metadata.isRegularFile == true, metadata.isSymbolicLink != true,
                  let size = metadata.fileSize, size > 0,
                  let modifiedAt = metadata.contentModificationDate,
                  (-30...activeFreshness).contains(now.timeIntervalSince(modifiedAt)) else { continue }
            found.append(Candidate(url: url, modifiedAt: modifiedAt))
        }

        return found.sorted { $0.modifiedAt > $1.modifiedAt }.prefix(maximumCandidates).map { $0 }
    }

    private static func isDirectory(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]) else {
            return false
        }
        return values.isDirectory == true && values.isSymbolicLink != true
    }

    private static func readMetadataPrefixIfNeeded(from url: URL, into state: inout FileState) {
        let provenanceUnknown: Bool
        if case .unknown = state.provenance {
            provenanceUnknown = true
        } else {
            provenanceUnknown = false
        }
        guard provenanceUnknown || state.needsMetadataPrefixScan else { return }
        guard let handle = try? FileHandle(forReadingFrom: url) else { return }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: maximumPrefixBytes), !data.isEmpty else { return }

        for line in completeLines(in: data) {
            guard line.count <= maximumLineBytes,
                  let event = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
                  let envelopeType = event["type"] as? String,
                  let payload = event["payload"] as? [String: Any] else { continue }

            if envelopeType == "session_meta" {
                state.provenance = isSubagentMetadata(payload) ? .subagent : .primary
                if state.sessionCreatedAt == nil {
                    state.sessionCreatedAt = parseTimestamp(event["timestamp"])
                }
            } else if let sample = tokenSample(type: envelopeType, payload: payload,
                                               at: parseTimestamp(event["timestamp"]), modelLabel: nil) {
                if state.latestTokenSample == nil ||
                   (sample.recordedAt ?? .distantPast) > (state.latestTokenSample?.recordedAt ?? .distantPast) {
                    state.latestTokenSample = sample
                }
            }
        }

        // Rollouts normally start with session_meta. A small legacy or truncated fixture may not.
        // Treat the absence of a marker as primary, while still excluding explicit subagent logs.
        if case .unknown = state.provenance {
            state.provenance = .primary
        }
        state.needsMetadataPrefixScan = false
    }

    private static func safeModelLabel(_ raw: String) -> String? {
        let model = raw.lowercased()
        guard model.hasPrefix("gpt-"), model.utf8.count <= 52 else { return nil }
        let suffix = model.dropFirst(4)
        guard let first = suffix.utf8.first, (48...57).contains(first),
              let last = suffix.utf8.last, isASCIIAlphaNumeric(last) else { return nil }
        var previousWasSeparator = false
        for byte in suffix.utf8 {
            if isASCIIAlphaNumeric(byte) {
                previousWasSeparator = false
            } else if byte == 0x2D || byte == 0x2E {
                guard !previousWasSeparator else { return nil }
                previousWasSeparator = true
            } else {
                return nil
            }
        }
        let components = suffix.split(separator: "-")
        guard let version = components.first else { return nil }
        let variants = components.dropFirst().map { component in
            component.prefix(1).uppercased() + component.dropFirst()
        }
        return (["GPT-\(version)"] + variants).joined(separator: " ")
    }

    private static func isASCIIAlphaNumeric(_ byte: UInt8) -> Bool {
        (48...57).contains(byte) || (97...122).contains(byte)
    }

    private static func tokenTotal(in value: Any?) -> Int? {
        guard let usage = value as? [String: Any],
              let number = usage["total_tokens"] as? NSNumber,
              CFGetTypeID(number) != CFBooleanGetTypeID(),
              let total = Int(number.stringValue), total >= 0 else { return nil }
        return total
    }

    private static func tokenSample(
        type: String,
        payload: [String: Any],
        at timestamp: Date?,
        modelLabel: String?
    ) -> TokenSample? {
        if type == "token_usage_record",
           let response = tokenTotal(in: payload["usage"]),
           let total = tokenTotal(in: payload["thread_token_usage"]), response <= total {
            return TokenSample(total: total, recordedAt: timestamp, modelLabel: modelLabel, responseTokens: response)
        }
        guard type == "token_count" || (type == "event_msg" && payload["type"] as? String == "token_count"),
              let info = payload["info"] as? [String: Any],
              let total = tokenTotal(in: info["total_token_usage"]) else { return nil }
        return TokenSample(total: total, recordedAt: timestamp, modelLabel: modelLabel)
    }

    private static func recordTokenSample(_ sample: TokenSample, state: inout FileState) {
        let isOlder = sample.recordedAt.flatMap { sampleTime in
            state.latestTokenSample?.recordedAt.map { sampleTime < $0 }
        } ?? false
        state.tokenSamples.append(sample)
        if state.tokenSamples.count > 4_096 {
            state.tokenSamples.removeFirst(state.tokenSamples.count - 4_096)
        }
        guard !isOlder else { return }
        state.latestTokenSample = sample
    }

    private static func compactTokenSummary(_ total: Int) -> String {
        guard total >= 1_000 else { return "\(total) tokens" }
        var divisor = total >= 1_000_000_000
            ? 1_000_000_000
            : (total >= 1_000_000 ? 1_000_000 : 1_000)
        var unit = divisor == 1_000_000_000 ? "B" : (divisor == 1_000_000 ? "M" : "k")
        var tenths = (total / divisor) * 10 + ((total % divisor) * 10 + divisor / 2) / divisor
        if tenths >= 10_000, divisor < 1_000_000_000 {
            if divisor == 1_000 {
                divisor = 1_000_000
                unit = "M"
            } else {
                divisor = 1_000_000_000
                unit = "B"
            }
            tenths = (total / divisor) * 10 + ((total % divisor) * 10 + divisor / 2) / divisor
        }
        let whole = tenths / 10
        let fraction = tenths % 10
        let value = fraction == 0 ? "\(whole)" : "\(whole).\(fraction)"
        return "\(value)\(unit) tokens"
    }

    private static func isSubagentMetadata(_ payload: [String: Any]) -> Bool {
        if let source = payload["source"] as? [String: Any], source.keys.contains("subagent") {
            return true
        }
        if let role = payload["agent_role"] as? String,
           ["subagent", "worker", "explorer", "heavy_executor", "delegate"].contains(role.lowercased()) {
            return true
        }
        return payload["agent_path"] is String
            || payload["parent_thread_id"] is String
            || payload["subagent_history_start_ordinal"] is NSNumber
    }

    private static func consumeNewEvents(
        from url: URL,
        size: UInt64,
        modifiedAt: Date,
        state: inout FileState
    ) {
        let changedWithoutGrowth = state.offset == size && state.modifiedAt != nil && state.modifiedAt != modifiedAt
        let truncated = size < state.offset
        guard state.offset == 0 || size > state.offset || changedWithoutGrowth || truncated else { return }
        guard let handle = try? FileHandle(forReadingFrom: url) else { return }
        defer { try? handle.close() }

        if state.offset == 0 || changedWithoutGrowth || truncated {
            state.offset = 0
            state.partialLine.removeAll(keepingCapacity: true)
            state.provenance = .unknown
            state.needsMetadataPrefixScan = true
            state.model = nil
            state.latestTokenSample = nil
            state.sessionCreatedAt = nil
            state.tokenSamples.removeAll(keepingCapacity: true)
            state.activity = nil
            let initialTailBytes = UInt64(maximumInitialTailBytes)
            let tailStart = size > initialTailBytes ? size - initialTailBytes : 0
            do {
                try handle.seek(toOffset: tailStart)
                var data = try handle.read(upToCount: Int(size - tailStart)) ?? Data()
                if tailStart > 0, let newline = data.firstIndex(of: 0x0A) {
                    let start = data.index(after: newline)
                    state.model = try precedingModel(in: handle, before: tailStart + UInt64(start))
                    data = Data(data[start...])
                }
                state.offset = size
                consumeLines(data, modifiedAt: modifiedAt, state: &state)
            } catch {
                return
            }
        } else {
            let remaining = size - state.offset
            do {
                let incrementalLimit = UInt64(maximumIncrementalReadBytes)
                if remaining > incrementalLimit {
                    let tailStart = size - incrementalLimit
                    try handle.seek(toOffset: tailStart)
                    var data = try handle.read(upToCount: maximumIncrementalReadBytes) ?? Data()
                    if let newline = data.firstIndex(of: 0x0A) {
                        let start = data.index(after: newline)
                        state.model = try precedingModel(in: handle, before: tailStart + UInt64(start))
                        data = Data(data[start...])
                    }
                    state.partialLine.removeAll(keepingCapacity: true)
                    state.offset = size
                    consumeLines(data, modifiedAt: modifiedAt, state: &state)
                } else {
                    try handle.seek(toOffset: state.offset)
                    let data = try handle.read(upToCount: Int(remaining)) ?? Data()
                    state.offset += UInt64(data.count)
                    consumeLines(data, modifiedAt: modifiedAt, state: &state)
                }
            } catch {
                return
            }
        }
        state.modifiedAt = modifiedAt
    }

    private static func precedingModel(in handle: FileHandle, before end: UInt64) throws -> ModelContext? {
        let length = min(end, UInt64(maximumModelRecoveryBytes))
        guard length > 0 else { return nil }
        try handle.seek(toOffset: end - length)
        let data = try handle.read(upToCount: Int(length)) ?? Data()
        var lineEnd = data.endIndex
        while lineEnd > data.startIndex {
            let contentEnd = data[lineEnd - 1] == 0x0A ? lineEnd - 1 : lineEnd
            let lineStart = data[..<contentEnd].lastIndex(of: 0x0A).map { $0 + 1 } ?? data.startIndex
            if contentEnd - lineStart <= maximumLineBytes,
               let event = (try? JSONSerialization.jsonObject(with: data[lineStart..<contentEnd])) as? [String: Any],
               let type = event["type"] as? String,
               let payload = event["payload"] as? [String: Any],
               let model = modelContext(type: type, payload: payload, timestamp: parseTimestamp(event["timestamp"])) {
                return model
            }
            lineEnd = lineStart
        }
        return nil
    }

    private static func modelContext(type: String, payload: [String: Any], timestamp: Date?) -> ModelContext? {
        let rawModel: String?
        if type == "turn_context" {
            rawModel = payload["model"] as? String
        } else if type == "event_msg", payload["type"] as? String == "thread_settings_applied",
                  let settings = payload["thread_settings"] as? [String: Any] {
            rawModel = settings["model"] as? String
        } else {
            return nil
        }
        guard let rawModel else { return nil }
        return ModelContext(label: safeModelLabel(rawModel), recordedAt: timestamp)
    }

    private static func consumeLines(
        _ data: Data,
        modifiedAt: Date,
        state: inout FileState
    ) {
        guard !data.isEmpty else { return }
        var buffer = state.partialLine
        if buffer.count + data.count > maximumLineBytes * 2 {
            buffer.removeAll(keepingCapacity: true)
        }
        buffer.append(data)

        var lineStart = buffer.startIndex
        while let newline = buffer[lineStart...].firstIndex(of: 0x0A) {
            let line = Data(buffer[lineStart..<newline])
            if line.count <= maximumLineBytes {
                consumeLine(line, modifiedAt: modifiedAt, state: &state)
            }
            lineStart = buffer.index(after: newline)
        }
        state.partialLine = Data(buffer[lineStart...].prefix(maximumLineBytes))
    }

    private static func completeLines(in data: Data) -> [Data] {
        var lines: [Data] = []
        var start = data.startIndex
        while let newline = data[start...].firstIndex(of: 0x0A) {
            lines.append(Data(data[start..<newline]))
            start = data.index(after: newline)
        }
        return lines
    }

    private static func consumeLine(
        _ line: Data,
        modifiedAt: Date,
        state: inout FileState
    ) {
        guard let event = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
              let envelopeType = event["type"] as? String else { return }
        let recordedAt = parseTimestamp(event["timestamp"])
        let timestamp = recordedAt ?? modifiedAt

        if envelopeType == "session_meta", let payload = event["payload"] as? [String: Any] {
            state.provenance = isSubagentMetadata(payload) ? .subagent : .primary
            if state.sessionCreatedAt == nil {
                state.sessionCreatedAt = recordedAt
            }
            return
        }

        if let payload = event["payload"] as? [String: Any] {
            if let model = modelContext(type: envelopeType, payload: payload, timestamp: timestamp) {
                state.model = model
            }
            if let sample = tokenSample(type: envelopeType, payload: payload, at: recordedAt, modelLabel: state.model?.label) {
                recordTokenSample(sample, state: &state)
            }
        }

        if envelopeType == "event_msg", let payload = event["payload"] as? [String: Any],
           let tag = payload["type"] as? String {
            switch tag {
            case "task_started", "turn_started":
                let planning = payload["collaboration_mode_kind"] as? String == "plan"
                setActivity(
                    status: planning ? "planning" : "thinking",
                    detail: planning ? "Planning" : "Thinking",
                    at: timestamp,
                    terminal: false,
                    allowAfterTerminal: true,
                    state: &state
                )
            case "task_complete", "turn_complete":
                setActivity(status: "finished", detail: "Finished", at: timestamp, terminal: true, state: &state)
            case "turn_aborted":
                setActivity(status: "interrupted", detail: "Interrupted", at: timestamp, terminal: true, state: &state)
            case "patch_apply_begin":
                setActivity(status: "coding", detail: "Writing code", at: timestamp, terminal: false, state: &state)
            case "patch_apply_end":
                setActivity(status: "thinking", detail: "Thinking", at: timestamp, terminal: false, state: &state)
            case "web_search_begin":
                setActivity(status: "searching", detail: "Searching", at: timestamp, terminal: false, state: &state)
            case "web_search_end":
                setActivity(status: "thinking", detail: "Thinking", at: timestamp, terminal: false, state: &state)
            case "mcp_tool_call_begin":
                setActivity(status: "working", detail: "Using a tool", at: timestamp, terminal: false, state: &state)
            case "mcp_tool_call_end":
                setActivity(status: "thinking", detail: "Thinking", at: timestamp, terminal: false, state: &state)
            case "error", "turn_error", "task_failed":
                setActivity(status: "error", detail: "Stopped", at: timestamp, terminal: true, state: &state)
            case "item_completed":
                if let item = payload["item"] as? [String: Any],
                   let itemType = item["type"] as? String {
                    classifyCompletedItem(itemType, at: timestamp, state: &state)
                } else {
                    refreshActivity(at: timestamp, state: &state)
                }
            case "token_count", "agent_message":
                refreshActivity(at: timestamp, state: &state)
            default:
                break
            }
            return
        }

        guard envelopeType == "response_item",
              let payload = event["payload"] as? [String: Any],
              let itemType = payload["type"] as? String else { return }
        switch itemType {
        case "reasoning":
            setActivity(status: "thinking", detail: "Thinking", at: timestamp, terminal: false, state: &state)
        case "function_call", "custom_tool_call":
            setActivity(status: "working", detail: "Using a tool", at: timestamp, terminal: false, state: &state)
        case "function_call_output", "custom_tool_call_output":
            setActivity(status: "thinking", detail: "Thinking", at: timestamp, terminal: false, state: &state)
        default:
            break
        }
    }

    private static func setActivity(
        status: String,
        detail: String,
        at timestamp: Date,
        terminal: Bool,
        allowAfterTerminal: Bool = false,
        state: inout FileState
    ) {
        if let existing = state.activity, existing.terminal, !allowAfterTerminal {
            guard terminal, timestamp >= existing.lastEventAt else { return }
        }
        state.activity = Activity(
            status: status,
            detail: detail,
            lastEventAt: timestamp,
            terminal: terminal
        )
    }

    private static func refreshActivity(at timestamp: Date, state: inout FileState) {
        guard var activity = state.activity, !activity.terminal else { return }
        activity.lastEventAt = timestamp
        state.activity = activity
    }

    private static func classifyCompletedItem(
        _ rawType: String,
        at timestamp: Date,
        state: inout FileState
    ) {
        switch rawType.lowercased() {
        case "reasoning":
            setActivity(status: "thinking", detail: "Thinking", at: timestamp, terminal: false, state: &state)
        case "commandexecution":
            setActivity(status: "working", detail: "Working", at: timestamp, terminal: false, state: &state)
        case "filechange":
            setActivity(status: "coding", detail: "Writing code", at: timestamp, terminal: false, state: &state)
        case "mcptoolcall", "collabagenttoolcall":
            setActivity(status: "working", detail: "Using a tool", at: timestamp, terminal: false, state: &state)
        case "subagentactivity":
            setActivity(status: "working", detail: "Working", at: timestamp, terminal: false, state: &state)
        default:
            refreshActivity(at: timestamp, state: &state)
        }
    }

    private static func parseTimestamp(_ value: Any?) -> Date? {
        if let seconds = value as? Double, seconds.isFinite, seconds > 0 {
            return Date(timeIntervalSince1970: seconds)
        }
        guard let text = value as? String else { return nil }
        return (try? fractionalTimestamp.parse(text)) ?? (try? wholeSecondTimestamp.parse(text))
    }

    /// The bundle identifier handles Codex Desktop, including ChatGPT.app. The CLI check reads
    /// only process names (`comm`), never command arguments or environment variables.
    static func isCodexRunning() -> Bool {
        if NSRunningApplication.runningApplications(withBundleIdentifier: "com.openai.codex")
            .contains(where: { !$0.isTerminated }) {
            return true
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-ax", "-o", "comm="]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0,
                  let listing = String(data: data, encoding: .utf8) else { return false }
            return listing.split(whereSeparator: \.isNewline).contains { line in
                URL(fileURLWithPath: String(line).trimmingCharacters(in: .whitespaces)).lastPathComponent == "codex"
            }
        } catch {
            return false
        }
    }
}
