//
//  ThawFocusModeStoreTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

/// Resolves Focus Filter profiles against a real manifest in a temporary
/// profiles directory.
///
/// The test host is not sandboxed, so the store's default directory is the
/// user's own `~/Library/Application Support/Thaw/Profiles`. Each test points
/// the store at a directory of its own through
/// ``ThawFocusModeStore/profilesDirectoryOverride``; writing or removing the
/// default one would overwrite or delete the user's profiles.
///
/// ``ThawFocusModeStore`` caches the manifest by modification date, so tests
/// set explicit dates to drive cache hits and misses. The static cache and
/// Defaults are process-wide, hence `.serialized`.
@Suite("Thaw Focus mode store", .serialized)
@MainActor
struct ThawFocusModeStoreTests {
    /// Swift Testing makes a fresh suite instance per test, so every test
    /// gets its own directory.
    private let scratchRoot = FileManager.default.temporaryDirectory
        .appendingPathComponent("ThawFocusModeStoreTests-\(UUID().uuidString)", isDirectory: true)

    private var profilesDirectory: URL {
        scratchRoot.appendingPathComponent("Thaw/Profiles", isDirectory: true)
    }

    /// Runs `body` with scratch defaults and the store reading this test's
    /// own profiles directory, then removes that directory.
    private func withIsolatedProfiles(_ body: () throws -> Void) throws {
        defer { try? FileManager.default.removeItem(at: scratchRoot) }
        try ThawFocusModeStore.$profilesDirectoryOverride.withValue(profilesDirectory) {
            try withScratchDefaults { _ in try body() }
        }
    }

    /// Writes a manifest with an explicit modification date to drive the cache.
    private func writeManifest(_ profiles: [ProfileMetadata], modifiedAt: Date) throws {
        try FileManager.default.createDirectory(at: profilesDirectory, withIntermediateDirectories: true)

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(profiles)
        try data.write(to: ThawFocusModeStore.manifestURL!, options: .atomic)
        try FileManager.default.setAttributes(
            [.modificationDate: modifiedAt],
            ofItemAtPath: ThawFocusModeStore.manifestURL!.path
        )
    }

    private func removeManifest() {
        try? FileManager.default.removeItem(at: profilesDirectory)
    }

    private func metadata(id: UUID, name: String) -> ProfileMetadata {
        ProfileMetadata(
            id: id,
            name: name,
            createdAt: Date(timeIntervalSince1970: 0),
            modifiedAt: Date(timeIntervalSince1970: 0),
            associatedDisplayUUID: nil,
            associatedDisplayName: nil,
            associatedSpaceKey: nil,
            associatedSpaceName: nil
        )
    }

    @Test("The manifest URL points at Thaw/Profiles/profiles.json")
    func manifestURLShape() {
        let url = ThawFocusModeStore.manifestURL
        #expect(url?.lastPathComponent == "profiles.json")
        #expect(url?.path.hasSuffix("Thaw/Profiles/profiles.json") == true)
    }

    @Test("An override directory moves the manifest there")
    func overrideMovesTheManifest() throws {
        try withIsolatedProfiles {
            let url = try #require(ThawFocusModeStore.manifestURL)
            #expect(url == profilesDirectory.appendingPathComponent("profiles.json"))
            #expect(url.path.hasPrefix(scratchRoot.path))
        }
        // Outside the override, the store is back on Application Support.
        #expect(ThawFocusModeStore.manifestURL?.path.hasPrefix(scratchRoot.path) == false)
    }

    @Test("Moving the manifest is a cache miss even when the dates match")
    func cacheIsKeyedByLocation() throws {
        let id = UUID()
        let sameDate = Date(timeIntervalSince1970: 4000)
        try withIsolatedProfiles {
            try writeManifest([metadata(id: id, name: "First Location")], modifiedAt: sameDate)
            Defaults.set(id.uuidString, forKey: .focusFilterRequestedProfileID)
            #expect(ThawFocusModeStore.activeMode == "First Location")
        }
        // A second directory whose manifest carries the very same date.
        let other = ThawFocusModeStoreTests()
        try other.withIsolatedProfiles {
            try other.writeManifest([metadata(id: id, name: "Second Location")], modifiedAt: sameDate)
            Defaults.set(id.uuidString, forKey: .focusFilterRequestedProfileID)
            #expect(ThawFocusModeStore.activeMode == "Second Location")
        }
    }

    @Test("No requested profile id means no active mode")
    func noRequestMeansNoMode() throws {
        try withIsolatedProfiles {
            Defaults.removeObject(forKey: .focusFilterRequestedProfileID)
            #expect(ThawFocusModeStore.activeMode == nil)
        }
    }

    @Test("An empty requested id is treated as no request")
    func emptyRequestIsIgnored() throws {
        try withIsolatedProfiles {
            Defaults.set("", forKey: .focusFilterRequestedProfileID)
            #expect(ThawFocusModeStore.activeMode == nil)
        }
    }

    @Test("A missing manifest falls back to the raw profile id")
    func missingManifestPassesIdThrough() throws {
        try withIsolatedProfiles {
            removeManifest()
            Defaults.set("work-profile-id", forKey: .focusFilterRequestedProfileID)
            #expect(ThawFocusModeStore.activeMode == "work-profile-id")
        }
    }

    @Test("A manifest entry resolves the id to its profile name")
    func manifestResolvesTheName() throws {
        try withIsolatedProfiles {
            removeManifest()
            let id = UUID()
            try writeManifest(
                [metadata(id: id, name: "Work Layout")],
                modifiedAt: Date(timeIntervalSince1970: 1000)
            )
            Defaults.set(id.uuidString, forKey: .focusFilterRequestedProfileID)

            #expect(ThawFocusModeStore.activeMode == "Work Layout")
        }
    }

    @Test("An id absent from the manifest passes through unchanged")
    func unknownIdPassesThrough() throws {
        try withIsolatedProfiles {
            removeManifest()
            try writeManifest(
                [metadata(id: UUID(), name: "Work Layout")],
                modifiedAt: Date(timeIntervalSince1970: 1000)
            )
            Defaults.set(UUID().uuidString, forKey: .focusFilterRequestedProfileID)

            let active = ThawFocusModeStore.activeMode
            #expect(active != nil)
            #expect(active == Defaults.string(forKey: .focusFilterRequestedProfileID))
        }
    }

    @Test("The manifest is re-read only when its modification date changes")
    func cacheHonorsTheModificationDate() throws {
        try withIsolatedProfiles {
            removeManifest()
            let id = UUID()
            let originalDate = Date(timeIntervalSince1970: 2000)
            try writeManifest(
                [metadata(id: id, name: "Original Name")],
                modifiedAt: originalDate
            )
            Defaults.set(id.uuidString, forKey: .focusFilterRequestedProfileID)
            #expect(ThawFocusModeStore.activeMode == "Original Name")

            // Rewrite the content but restore the old modification date:
            // the store must keep answering from its cache.
            try writeManifest(
                [metadata(id: id, name: "Renamed While Mtime Held")],
                modifiedAt: originalDate
            )
            #expect(ThawFocusModeStore.activeMode == "Original Name")

            // A new modification date invalidates the cache.
            try writeManifest(
                [metadata(id: id, name: "Renamed For Real")],
                modifiedAt: Date(timeIntervalSince1970: 3000)
            )
            #expect(ThawFocusModeStore.activeMode == "Renamed For Real")
        }
    }

    @Test("A corrupted manifest yields the raw id rather than crashing")
    func corruptedManifestPassesIdThrough() throws {
        try withIsolatedProfiles {
            removeManifest()
            try FileManager.default.createDirectory(at: profilesDirectory, withIntermediateDirectories: true)
            let url = ThawFocusModeStore.manifestURL!
            try Data("not json at all".utf8).write(to: url)
            try FileManager.default.setAttributes(
                [.modificationDate: Date(timeIntervalSince1970: 5000)],
                ofItemAtPath: url.path
            )
            Defaults.set("some-profile-id", forKey: .focusFilterRequestedProfileID)

            #expect(ThawFocusModeStore.activeMode == "some-profile-id")
        }
    }
}
