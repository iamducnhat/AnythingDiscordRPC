import Foundation
import XCTest
@testable import AnythingDiscordRPC

final class CodexRolloutPresenceTests: XCTestCase {
    func testLiveTurnUsesOnlyPublicStatusAndIgnoresSubagentRollouts() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        // A resumed turn can still append to a rollout in its original date folder.
        let directory = try makeCodexHome(for: now.addingTimeInterval(-30 * 86_400))
        defer { try? FileManager.default.removeItem(at: directory.home) }
        let primary = directory.logs.appendingPathComponent("rollout-primary.jsonl")
        try write([
            record(now.addingTimeInterval(-10), "session_meta", [
                "source": "vscode", "originator": "Codex Desktop", "cwd": "/private/project",
            ]),
            record(now.addingTimeInterval(-9), "turn_context", ["model": "gpt-6.2-sol"]),
            record(now.addingTimeInterval(-8), "event_msg", ["type": "task_started", "turn_id": "private-turn"]),
            record(now.addingTimeInterval(-2), "response_item", [
                "type": "reasoning", "summary": ["private reasoning"],
            ]),
            record(now.addingTimeInterval(-1), "event_msg", [
                "type": "token_count", "info": ["total_token_usage": ["total_tokens": 2_300]],
            ]),
        ], to: primary, modifiedAt: now.addingTimeInterval(-2))
        let partial = try FileHandle(forWritingTo: primary)
        try partial.seekToEnd()
        try partial.write(contentsOf: Data("{\"timestamp\":".utf8))
        try partial.close()
        try FileManager.default.setAttributes([.modificationDate: now.addingTimeInterval(-2)], ofItemAtPath: primary.path)
        try write([
            record(now.addingTimeInterval(-1), "session_meta", [
                "source": ["subagent": ["thread_spawn": [:]]], "originator": "Codex Desktop",
            ]),
            record(now, "event_msg", ["type": "task_complete", "last_agent_message": "private answer"]),
        ], to: directory.logs.appendingPathComponent("rollout-subagent.jsonl"), modifiedAt: now)

        let reader = CodexRolloutPresence(root: directory.home, now: { now }, processIsRunning: { true })
        let observed = await reader.snapshot()
        let snapshot = try XCTUnwrap(observed)
        XCTAssertEqual(snapshot.values, [
            "status": "thinking",
            "detail": "Thinking",
            "summary": "GPT-6.2 Sol · 0 tokens",
            "totalSummary": "0 tokens",
            "statusLine": "Thinking · GPT-6.2 Sol · 0 tokens",
        ])
        XCTAssertNil(snapshot.startedAt)
    }

    func testOldTurnStartOutsideInitialTailDoesNotStartTheTokenTimer() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let directory = try makeCodexHome(for: now)
        defer { try? FileManager.default.removeItem(at: directory.home) }
        var records = [
            record(now.addingTimeInterval(-300), "event_msg", ["type": "task_started"]),
        ]
        for _ in 0..<700 {
            records.append(record(now.addingTimeInterval(-3), "event_msg", [
                "type": "agent_message", "message": String(repeating: "x", count: 320),
            ]))
        }
        records.append(record(now.addingTimeInterval(-2), "response_item", ["type": "reasoning"]))
        try write(records, to: directory.logs.appendingPathComponent("rollout-long-turn.jsonl"), modifiedAt: now)

        let reader = CodexRolloutPresence(root: directory.home, now: { now }, processIsRunning: { true })
        let observed = await reader.snapshot()
        let snapshot = try XCTUnwrap(observed)
        XCTAssertEqual(snapshot.values["status"], "thinking")
        XCTAssertEqual(snapshot.values["summary"], "0 tokens")
        XCTAssertEqual(snapshot.values["totalSummary"], "0 tokens")
        XCTAssertEqual(snapshot.values["statusLine"], "Thinking · 0 tokens")
        XCTAssertNil(snapshot.startedAt)
    }

    func testUntrustedModelAndMalformedTokenMetadataAreOmitted() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let directory = try makeCodexHome(for: now)
        defer { try? FileManager.default.removeItem(at: directory.home) }
        try write([
            record(now.addingTimeInterval(-5), "session_meta", ["source": "vscode"]),
            record(now.addingTimeInterval(-4), "turn_context", ["model": "gpt-../../private/project"]),
            record(now.addingTimeInterval(-3), "event_msg", [
                "type": "token_count", "info": ["total_token_usage": ["total_tokens": true]],
            ]),
            record(now.addingTimeInterval(-2), "response_item", ["type": "reasoning"]),
        ], to: directory.logs.appendingPathComponent("rollout-malformed.jsonl"), modifiedAt: now)

        let reader = CodexRolloutPresence(root: directory.home, now: { now }, processIsRunning: { true })
        let observed = await reader.snapshot()
        let snapshot = try XCTUnwrap(observed)
        XCTAssertNil(snapshot.startedAt)
        XCTAssertEqual(snapshot.values["summary"], "0 tokens")
        XCTAssertEqual(snapshot.values["totalSummary"], "0 tokens")
        XCTAssertEqual(snapshot.values["statusLine"], "Thinking · 0 tokens")
    }

    func testLiveTokenCounterExcludesHistoryAndSupportsBillions() async throws {
        let openedAt = Date(timeIntervalSince1970: 1_800_000_000)
        let clock = TestClock(openedAt)
        let directory = try makeCodexHome(for: openedAt)
        defer { try? FileManager.default.removeItem(at: directory.home) }
        let rollout = directory.logs.appendingPathComponent("rollout-primary.jsonl")
        let historicalTokens = 9_000_000_000
        try write([
            record(openedAt.addingTimeInterval(-5), "session_meta", ["source": "vscode"]),
            usage(at: openedAt.addingTimeInterval(-1), total: historicalTokens)
        ], to: rollout, modifiedAt: openedAt)

        let reader = CodexRolloutPresence(root: directory.home, now: clock.now, processIsRunning: { true })
        let initial = await reader.snapshot()
        XCTAssertEqual(initial?.values["summary"], "0 tokens")
        XCTAssertEqual(initial?.values["totalSummary"], "0 tokens")
        XCTAssertNil(initial?.startedAt)

        let cases: [(Int, String)] = [
            (999_900_000, "999.9M tokens"),
            (999_950_000, "1B tokens"),
            (1_240_000_000, "1.2B tokens")
        ]
        for (index, entry) in cases.enumerated() {
            let (newTokens, expected) = entry
            let recordedAt = openedAt.addingTimeInterval(Double(index + 1) * 5)
            try append([usage(at: recordedAt, total: historicalTokens + newTokens)], to: rollout, modifiedAt: recordedAt)
            clock.set(recordedAt)
            let snapshot = await reader.snapshot()
            XCTAssertEqual(snapshot?.values["summary"], expected)
            XCTAssertEqual(snapshot?.values["totalSummary"], expected)
            XCTAssertEqual(snapshot?.startedAt, openedAt.addingTimeInterval(5).timeIntervalSince1970)
        }
    }

    func testLiveTokenCounterSumsNewPrimaryRolloutsAndHandlesCounterReset() async throws {
        let openedAt = Date(timeIntervalSince1970: 1_800_000_000)
        let clock = TestClock(openedAt)
        let directory = try makeCodexHome(for: openedAt)
        defer { try? FileManager.default.removeItem(at: directory.home) }
        let primary = directory.logs.appendingPathComponent("rollout-primary.jsonl")
        try write([
            record(openedAt.addingTimeInterval(-8), "session_meta", ["source": "vscode"]),
            usage(at: openedAt.addingTimeInterval(-2), total: 40_000)
        ], to: primary, modifiedAt: openedAt)
        let reader = CodexRolloutPresence(root: directory.home, now: clock.now, processIsRunning: clock.isRunning)
        let initial = await reader.snapshot()
        XCTAssertEqual(initial?.values["summary"], "0 tokens")
        XCTAssertEqual(initial?.values["totalSummary"], "0 tokens")
        XCTAssertNil(initial?.startedAt)

        let observedAt = openedAt.addingTimeInterval(10)
        try append([
            usage(at: openedAt.addingTimeInterval(1), total: 41_000),
            usage(at: openedAt.addingTimeInterval(2), total: 41_000),
            usage(at: openedAt.addingTimeInterval(3), total: 50),
            usage(at: openedAt.addingTimeInterval(4), total: 150)
        ], to: primary, modifiedAt: observedAt)
        try write([
            record(openedAt.addingTimeInterval(5), "session_meta", ["source": "cli"]),
            usage(at: openedAt.addingTimeInterval(6), total: 500)
        ], to: directory.logs.appendingPathComponent("rollout-new.jsonl"), modifiedAt: observedAt)
        try write([
            record(openedAt.addingTimeInterval(5), "session_meta", ["source": ["subagent": [:]]]),
            usage(at: openedAt.addingTimeInterval(7), total: 5_000)
        ], to: directory.logs.appendingPathComponent("rollout-subagent.jsonl"), modifiedAt: observedAt)

        clock.set(observedAt)
        let updated = await reader.snapshot()
        XCTAssertEqual(updated?.values["summary"], "1.6k tokens")
        XCTAssertEqual(updated?.values["totalSummary"], "1.6k tokens")
        XCTAssertEqual(updated?.startedAt, openedAt.addingTimeInterval(1).timeIntervalSince1970)

        let reopened = CodexRolloutPresence(root: directory.home, now: clock.now, processIsRunning: { true })
        let newWindow = await reopened.snapshot()
        XCTAssertEqual(newWindow?.values["summary"], "0 tokens")
        XCTAssertEqual(newWindow?.values["totalSummary"], "0 tokens")
        XCTAssertNil(newWindow?.startedAt)

        clock.set(observedAt.addingTimeInterval(120))
        let idle = await reader.snapshot()
        XCTAssertEqual(idle?.values["detail"], "Ready")
        XCTAssertEqual(idle?.values["summary"], "1.6k tokens")
        XCTAssertEqual(idle?.values["totalSummary"], "1.6k tokens")
        XCTAssertEqual(idle?.startedAt, openedAt.addingTimeInterval(1).timeIntervalSince1970)

        let resumedAt = observedAt.addingTimeInterval(125)
        try append([usage(at: resumedAt, total: 450)], to: primary, modifiedAt: resumedAt)
        clock.set(resumedAt)
        let resumed = await reader.snapshot()
        XCTAssertEqual(resumed?.values["summary"], "1.9k tokens")
        XCTAssertEqual(resumed?.startedAt, openedAt.addingTimeInterval(1).timeIntervalSince1970)

        clock.set(resumedAt.addingTimeInterval(5), running: false)
        let closed = await reader.snapshot()
        XCTAssertNil(closed)

        clock.set(resumedAt.addingTimeInterval(10), running: true)
        let restarted = await reader.snapshot()
        XCTAssertEqual(restarted?.values["summary"], "0 tokens")
        XCTAssertEqual(restarted?.values["totalSummary"], "0 tokens")
        XCTAssertNil(restarted?.startedAt)

        let nextTokenAt = resumedAt.addingTimeInterval(15)
        try append([
            usage(at: resumedAt.addingTimeInterval(11), total: 250),
            usage(at: resumedAt.addingTimeInterval(12), total: 300)
        ], to: primary, modifiedAt: nextTokenAt)
        clock.set(nextTokenAt)
        let afterRestart = await reader.snapshot()
        XCTAssertEqual(afterRestart?.values["summary"], "50 tokens")
        XCTAssertEqual(afterRestart?.values["totalSummary"], "50 tokens")
        XCTAssertEqual(afterRestart?.startedAt, resumedAt.addingTimeInterval(12).timeIntervalSince1970)
    }

    func testLiveTokenCounterFindsBaselineWhenAnOlderRolloutResumes() async throws {
        let openedAt = Date(timeIntervalSince1970: 1_800_000_000)
        let clock = TestClock(openedAt)
        let directory = try makeCodexHome(for: openedAt)
        defer { try? FileManager.default.removeItem(at: directory.home) }
        let rollout = directory.logs.appendingPathComponent("rollout-resumed.jsonl")
        let lastActivity = openedAt.addingTimeInterval(-150)
        try write([
            record(lastActivity, "session_meta", ["source": "vscode"]),
            usage(at: lastActivity, total: 25_000)
        ], to: rollout, modifiedAt: lastActivity)
        let reader = CodexRolloutPresence(root: directory.home, now: clock.now, processIsRunning: { true })
        let initial = await reader.snapshot()
        XCTAssertEqual(initial?.values["summary"], "0 tokens")

        let resumedAt = openedAt.addingTimeInterval(10)
        try append([usage(at: resumedAt, total: 25_350)], to: rollout, modifiedAt: resumedAt)
        clock.set(resumedAt)
        let resumed = await reader.snapshot()
        XCTAssertEqual(resumed?.values["summary"], "350 tokens")
        XCTAssertEqual(resumed?.values["totalSummary"], "350 tokens")
        XCTAssertEqual(resumed?.startedAt, resumedAt.timeIntervalSince1970)
    }

    func testTokenTotalsAreTrackedAndRotatedPerModel() async throws {
        let openedAt = Date(timeIntervalSince1970: 1_800_000_000)
        let clock = TestClock(openedAt)
        let directory = try makeCodexHome(for: openedAt)
        defer { try? FileManager.default.removeItem(at: directory.home) }
        let rollout = directory.logs.appendingPathComponent("rollout-models.jsonl")
        try write([
            record(openedAt.addingTimeInterval(-8), "session_meta", ["source": "vscode"]),
            record(openedAt.addingTimeInterval(-7), "turn_context", ["model": "gpt-6.2-sol"]),
            usage(at: openedAt.addingTimeInterval(-1), total: 0),
            record(openedAt.addingTimeInterval(-1), "event_msg", ["type": "task_started"])
        ], to: rollout, modifiedAt: openedAt)
        let reader = CodexRolloutPresence(root: directory.home, now: clock.now, processIsRunning: { true })
        let initial = await reader.snapshot()
        XCTAssertEqual(initial?.values["summary"], "GPT-6.2 Sol · 0 tokens")
        XCTAssertEqual(initial?.values["totalSummary"], "0 tokens")
        XCTAssertNil(initial?.startedAt)

        let firstSolUsageAt = openedAt.addingTimeInterval(1)
        try append([
            responseUsage(at: firstSolUsageAt, response: 100, total: 100),
            usage(at: firstSolUsageAt, total: 100)
        ], to: rollout, modifiedAt: firstSolUsageAt)
        clock.set(firstSolUsageAt)
        let sol = await reader.snapshot()
        XCTAssertEqual(sol?.values["summary"], "GPT-6.2 Sol · 100 tokens")
        XCTAssertEqual(sol?.values["totalSummary"], "100 tokens")
        XCTAssertEqual(sol?.startedAt, firstSolUsageAt.timeIntervalSince1970)

        let astraAt = openedAt.addingTimeInterval(2)
        try append([record(astraAt, "turn_context", ["model": "gpt-6.2-astra"])], to: rollout, modifiedAt: astraAt)
        clock.set(astraAt)
        let astraBeforeUsage = await reader.snapshot()
        XCTAssertEqual(astraBeforeUsage?.values["summary"], "GPT-6.2 Astra · 0 tokens")
        XCTAssertEqual(astraBeforeUsage?.values["totalSummary"], "100 tokens")
        XCTAssertEqual(astraBeforeUsage?.startedAt, firstSolUsageAt.timeIntervalSince1970)

        let astraUsageAt = openedAt.addingTimeInterval(3)
        try append([
            responseUsage(at: astraUsageAt, response: 200, total: 300),
            usage(at: astraUsageAt, total: 300)
        ], to: rollout, modifiedAt: astraUsageAt)
        clock.set(astraUsageAt)
        let astra = await reader.snapshot()
        XCTAssertEqual(astra?.values["summary"], "GPT-6.2 Astra · 200 tokens")
        XCTAssertEqual(astra?.values["totalSummary"], "300 tokens")
        XCTAssertEqual(astra?.startedAt, firstSolUsageAt.timeIntervalSince1970)

        let firstRotationAt = astraUsageAt.addingTimeInterval(6)
        clock.set(firstRotationAt)
        let solRotation = await reader.snapshot()
        XCTAssertEqual(solRotation?.values["summary"], "GPT-6.2 Sol · 100 tokens")
        XCTAssertEqual(solRotation?.values["totalSummary"], "300 tokens")
        XCTAssertEqual(solRotation?.startedAt, firstSolUsageAt.timeIntervalSince1970)

        let secondRotationAt = firstRotationAt.addingTimeInterval(6)
        clock.set(secondRotationAt)
        let astraRotation = await reader.snapshot()
        XCTAssertEqual(astraRotation?.values["summary"], "GPT-6.2 Astra · 200 tokens")
        XCTAssertEqual(astraRotation?.startedAt, firstSolUsageAt.timeIntervalSince1970)

        let newSignalAt = secondRotationAt.addingTimeInterval(1)
        try append([
            record(newSignalAt, "turn_context", ["model": "gpt-6.2-sol"]),
            responseUsage(at: newSignalAt, response: 100, total: 400),
            usage(at: newSignalAt, total: 400)
        ], to: rollout, modifiedAt: newSignalAt)
        clock.set(newSignalAt)
        let interruptedRotation = await reader.snapshot()
        XCTAssertEqual(interruptedRotation?.values["summary"], "GPT-6.2 Sol · 200 tokens")
        XCTAssertEqual(interruptedRotation?.values["totalSummary"], "400 tokens")
        XCTAssertEqual(interruptedRotation?.startedAt, firstSolUsageAt.timeIntervalSince1970)
    }

    func testCodexExitClearsTheSourceEvenWithRecentEvents() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let directory = try makeCodexHome(for: now)
        defer { try? FileManager.default.removeItem(at: directory.home) }
        try write([
            record(now, "event_msg", ["type": "task_started"]),
        ], to: directory.logs.appendingPathComponent("rollout-recent.jsonl"), modifiedAt: now)

        let reader = CodexRolloutPresence(root: directory.home, now: { now }, processIsRunning: { false })
        let snapshot = await reader.snapshot()
        XCTAssertNil(snapshot)
    }

    private func makeCodexHome(for date: Date) throws -> (home: URL, logs: URL) {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let calendar = Calendar(identifier: .gregorian)
        let dateParts = calendar.dateComponents([.year, .month, .day], from: date)
        let dayPath = String(
            format: "%04d/%02d/%02d",
            try XCTUnwrap(dateParts.year),
            try XCTUnwrap(dateParts.month),
            try XCTUnwrap(dateParts.day)
        )
        let logs = home.appendingPathComponent("sessions").appendingPathComponent(dayPath)
        try FileManager.default.createDirectory(at: logs, withIntermediateDirectories: true)
        return (home, logs)
    }

    private func record(_ date: Date, _ type: String, _ payload: [String: Any]) -> [String: Any] {
        ["timestamp": ISO8601DateFormatter().string(from: date), "type": type, "payload": payload]
    }

    private func usage(at date: Date, total: Int) -> [String: Any] {
        record(date, "event_msg", [
            "type": "token_count", "info": ["total_token_usage": ["total_tokens": total]]
        ])
    }

    private func responseUsage(at date: Date, response: Int, total: Int) -> [String: Any] {
        record(date, "token_usage_record", [
            "usage": ["total_tokens": response],
            "thread_token_usage": ["total_tokens": total]
        ])
    }

    private func write(_ records: [[String: Any]], to file: URL, modifiedAt: Date) throws {
        try encoded(records).write(to: file)
        try FileManager.default.setAttributes([.modificationDate: modifiedAt], ofItemAtPath: file.path)
    }

    private func append(_ records: [[String: Any]], to file: URL, modifiedAt: Date) throws {
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: encoded(records))
        try FileManager.default.setAttributes([.modificationDate: modifiedAt], ofItemAtPath: file.path)
    }

    private func encoded(_ records: [[String: Any]]) throws -> Data {
        var data = Data()
        for record in records {
            data.append(try JSONSerialization.data(withJSONObject: record))
            data.append(0x0A)
        }
        return data
    }

    private final class TestClock: @unchecked Sendable {
        private let lock = NSLock()
        private var date: Date
        private var running = true

        init(_ date: Date) {
            self.date = date
        }

        func now() -> Date {
            lock.withLock { date }
        }

        func isRunning() -> Bool {
            lock.withLock { running }
        }

        func set(_ date: Date, running: Bool = true) {
            lock.withLock {
                self.date = date
                self.running = running
            }
        }
    }
}
