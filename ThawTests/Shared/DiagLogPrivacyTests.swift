//
//  DiagLogPrivacyTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import OSLog
import Testing
@testable import Thaw

/// Covers what `DiagLog` hands to the unified log.
///
/// Messages carry other apps' menu bar item titles and process names, so a
/// redacting `DiagLog` must leave only `<private>` in the unified log, where
/// Console, `log stream` and a sysdiagnose would otherwise show them.
///
/// Each case logs a unique marker at the error level, which the unified log
/// always keeps, under a category of its own, then reads this process's
/// entries back through `OSLogStore`. The entry's format string records the
/// privacy each argument was logged with. Whether the reader then sees the text
/// depends on the process: xcodebuild sets `OS_ACTIVITY_DT_MODE` for the test
/// host, which shows private data, so the `<private>` check only runs outside
/// it. Nothing here touches the shared ``DiagnosticLogger``, so the suite runs
/// in parallel with the rest.
@Suite("DiagLog unified log privacy")
struct DiagLogPrivacyTests {
    @Test("A redacting DiagLog logs the message as private")
    func redactingHidesTheMessage() throws {
        let marker = "owner=\"Secret App\" title=\"\(UUID().uuidString)\""

        let entries = try unifiedLogEntries(loggedBy: { $0.error(marker) }, revealing: false)

        #expect(entries.map(\.formatString) == ["%{private}s"])
        if ProcessInfo.processInfo.environment["OS_ACTIVITY_DT_MODE"] == nil {
            #expect(entries.map(\.composedMessage) == ["<private>"])
        }
    }

    @Test("A revealing DiagLog writes the message in the clear")
    func revealingShowsTheMessage() throws {
        let marker = "owner=\"Some App\" title=\"\(UUID().uuidString)\""

        let entries = try unifiedLogEntries(loggedBy: { $0.error(marker) }, revealing: true)

        #expect(entries.map(\.formatString) == ["%{public}s"])
        #expect(entries.map(\.composedMessage) == [marker])
    }

    @Test("Release builds redact by default and debug builds reveal")
    func defaultFollowsTheBuildConfiguration() {
        #if DEBUG
            #expect(DiagLog.revealsMessagesInOSLogByDefault)
        #else
            #expect(!DiagLog.revealsMessagesInOSLogByDefault)
        #endif
    }

    // MARK: - Helpers

    /// Logs through a fresh `DiagLog` under a unique category and returns the
    /// entries the unified log recorded for that category.
    private func unifiedLogEntries(
        loggedBy body: (DiagLog) -> Void,
        revealing: Bool
    ) throws -> [OSLogEntryLog] {
        let subsystem = Bundle.main.bundleIdentifier ?? "com.stonerl.Thaw"
        let category = "DiagLogPrivacyTests-\(UUID().uuidString)"
        let log = DiagLog(
            category: category,
            osLog: OSLog(subsystem: subsystem, category: category),
            revealsMessagesInOSLog: revealing
        )
        let start = Date()

        body(log)

        let store = try OSLogStore(scope: .currentProcessIdentifier)
        let entries = try store.getEntries(
            at: store.position(date: start.addingTimeInterval(-1)),
            matching: NSPredicate(format: "category == %@", category)
        )
        return entries.compactMap { $0 as? OSLogEntryLog }
    }
}
