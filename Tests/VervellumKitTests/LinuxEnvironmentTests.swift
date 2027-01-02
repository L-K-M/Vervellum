#if os(Linux)
import Foundation
import XCTest
@testable import VervellumKit

final class LinuxEnvironmentTests: XCTestCase {

    func testReloadAppliesAnExternalProviderEditAndPreservesStateOnBadJSON() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("VervellumSettings-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let settings = directory.appendingPathComponent("settings.json")
        try Data("{\"modelEndpoint\":\"https://old.example/v1\",\"modelName\":\"old\"}".utf8)
            .write(to: settings)
        let environment = LinuxEnvironment(
            settingsFile: settings,
            threadsFile: directory.appendingPathComponent("threads.json"),
            secrets: EphemeralSecretStore())
        XCTAssertEqual(environment.preferences.providerSettings.modelName, "old")

        try Data(("{\"modelEndpoint\":\"https://new.example/v1\",\"modelName\":\"new\","
                  + "\"submitOnReturn\":false}").utf8)
            .write(to: settings)
        XCTAssertTrue(environment.reloadSettings())
        XCTAssertEqual(environment.preferences.providerSettings.modelName, "new")
        XCTAssertFalse(environment.preferences.submitOnReturn)

        try Data("{ unfinished".utf8).write(to: settings)
        XCTAssertFalse(environment.reloadSettings())
        XCTAssertEqual(environment.preferences.providerSettings.modelName, "new")
    }

    func testReloadDoesNotPruneHistoryForAHandEditedRetentionLimit() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("VervellumRetention-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let settings = directory.appendingPathComponent("settings.json")
        try Data("{\"keptThreads\":200}".utf8).write(to: settings)
        let environment = LinuxEnvironment(
            settingsFile: settings,
            threadsFile: directory.appendingPathComponent("threads.json"),
            secrets: EphemeralSecretStore())
        for index in 1...2 {
            var turn = ResearchTurn(question: "Question \(index)")
            turn.stage = .complete
            turn.answer = "Answer \(index)"
            var thread = ResearchThread()
            thread.turns = [turn]
            environment.archive.save(thread)
        }
        environment.archive.flush()
        XCTAssertEqual(environment.archive.library.threads.count, 2)

        try Data("{\"keptThreads\":10}".utf8).write(to: settings)
        XCTAssertTrue(environment.reloadSettings())
        environment.preferences.researchLevel = .deep
        XCTAssertEqual(environment.preferences.keptThreads, 10)
        XCTAssertEqual(environment.archive.keptThreads, 200,
                       "a hand edit must not take the destructive live-prune path")
        XCTAssertEqual(environment.archive.library.threads.count, 2)
    }

    func testReloadStillAppliesTheExplicitHistoryToggle() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("VervellumHistoryToggle-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let settings = directory.appendingPathComponent("settings.json")
        try Data("{\"historyEnabled\":true}".utf8).write(to: settings)
        let environment = LinuxEnvironment(
            settingsFile: settings,
            threadsFile: directory.appendingPathComponent("threads.json"),
            secrets: EphemeralSecretStore())
        XCTAssertTrue(environment.archive.isHistoryEnabled)

        try Data("{\"historyEnabled\":false}".utf8).write(to: settings)
        XCTAssertTrue(environment.reloadSettings())
        XCTAssertFalse(environment.archive.isHistoryEnabled)
    }

    /// A staged backup holds the same threads, so while one survives an erase the
    /// attachments it names must survive too.
    func testEveryCopyOfTheThreadFileCountsAsSurviving() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("VervellumErase-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let threads = directory.appendingPathComponent("threads.json")
        XCTAssertFalse(LinuxEnvironment.threadFileSurvives(threads))

        for name in ["threads.json", "threads.json.bak", "threads.json.bak.tmp"] {
            let copy = directory.appendingPathComponent(name)
            try Data("{}".utf8).write(to: copy)
            XCTAssertTrue(LinuxEnvironment.threadFileSurvives(threads), name)
            try FileManager.default.removeItem(at: copy)
        }
    }

    /// A lower limit in `settings.json` hides the older threads until it is raised again.
    /// Their attachments wait with them.
    func testThreadsHiddenAtLaunchKeepTheirAttachments() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("VervellumHidden-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let threads = directory.appendingPathComponent("threads.json")
        let settings = directory.appendingPathComponent("settings.json")
        let limits = ThreadLibrary.keptThreadsRange

        let store = AttachmentStore(directory: AttachmentStore.directory(besideThreadFile: threads))
        let bytes = Data([0x89, 0x50, 0x4E, 0x47])
        let picture = Attachment(kind: .image, name: "shot.png", mediaType: "image/png",
                                 byteCount: bytes.count)
        try store.write(bytes, for: picture)
        // Past the grace window a sweep leaves to files nothing names yet.
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSinceNow: -60 * 60 * 24)],
            ofItemAtPath: AttachmentStore.directory(besideThreadFile: threads)
                .appendingPathComponent(picture.id.uuidString).path)

        let writer = ThreadArchive(fileURL: threads, keptThreads: limits.upperBound, debounce: 0)
        for index in 0...limits.lowerBound {
            var turn = ResearchTurn(question: "q\(index)")
            turn.stage = .complete
            if index == 0 { turn.attachments = [picture] }
            var thread = ResearchThread()
            thread.turns = [turn]
            writer.save(thread)
        }
        writer.flush()

        try Data("{\"keptThreads\": \(limits.lowerBound)}".utf8).write(to: settings)
        let narrowed = LinuxEnvironment(settingsFile: settings, threadsFile: threads,
                                        secrets: EphemeralSecretStore())
        XCTAssertEqual(narrowed.archive.library.threads.count, limits.lowerBound)
        XCTAssertNotNil(store.data(for: picture), "the launch deleted it")
        let visible = Set(narrowed.archive.library.threads.map(\.id))
        XCTAssertNotNil(narrowed.deleteAllThreads(confirmedIDs: visible))
        XCTAssertEqual(Set(narrowed.archive.library.threads.map(\.id)), visible)

        try Data("{\"keptThreads\": \(limits.upperBound)}".utf8).write(to: settings)
        let restored = LinuxEnvironment(settingsFile: settings, threadsFile: threads,
                                        secrets: EphemeralSecretStore())
        XCTAssertEqual(restored.archive.library.threads.last?.turns.first?.attachments, [picture])
        XCTAssertNotNil(store.data(for: picture))
    }

    /// Delete-all is a privacy promise about both halves of local history: the JSON
    /// that names the pictures and the pictures beside it.
    func testLiveHistoryOffAlsoErasesTheAttachments() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("VervellumDeleteAll-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let threadsFile = directory.appendingPathComponent("threads.json")
        let environment = LinuxEnvironment(
            settingsFile: directory.appendingPathComponent("settings.json"),
            threadsFile: threadsFile,
            secrets: EphemeralSecretStore())
        let attachment = Attachment(kind: .image, name: "shot.png",
                                    mediaType: "image/png", byteCount: 1)
        try environment.attachments.write(Data([1]), for: attachment)
        var turn = ResearchTurn(question: "Delete everything")
        turn.attachments = [attachment]
        var thread = ResearchThread()
        thread.turns = [turn]
        environment.archive.save(thread)
        environment.archive.flush()

        let settings = directory.appendingPathComponent("settings.json")
        try Data("{\"historyEnabled\":false}".utf8).write(to: settings)
        XCTAssertTrue(environment.reloadSettings())

        XCTAssertTrue(environment.archive.library.threads.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: threadsFile.path))
        XCTAssertFalse(environment.attachments.exists(attachment))
    }

    func testBulkEraseDoesNotTouchANewerDocument() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("threads.json")
        let bytes = Data(#"{"version":999,"threads":[]}"#.utf8)
        try bytes.write(to: file)
        let environment = LinuxEnvironment(settingsFile: directory.appendingPathComponent("settings.json"),
                                           threadsFile: file, secrets: EphemeralSecretStore())
        XCTAssertTrue(environment.archive.isReadOnly)
        XCTAssertNotNil(environment.deleteAllThreads(confirmedIDs: []))
        XCTAssertEqual(try Data(contentsOf: file), bytes)
    }

    func testRetryEraseKeepsFilesCreatedAfterTheRequest() throws {
        final class LockedArchive: FileManager, @unchecked Sendable {
            var locked = true
            override func removeItem(at url: URL) throws {
                if locked && url.lastPathComponent == "threads.json" {
                    throw CocoaError(.fileWriteNoPermission)
                }
                try super.removeItem(at: url)
            }
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let manager = LockedArchive()
        let environment = LinuxEnvironment(settingsFile: directory.appendingPathComponent("settings.json"),
                                           threadsFile: directory.appendingPathComponent("threads.json"),
                                           secrets: EphemeralSecretStore(), fileManager: manager)
        func add(_ question: String) throws -> (UUID, Attachment) {
            let picture = Attachment(kind: .image, name: "test.png", mediaType: "image/png", byteCount: 1)
            try environment.attachments.write(Data([1]), for: picture)
            var turn = ResearchTurn(question: question)
            turn.attachments = [picture]
            var thread = ResearchThread()
            thread.turns = [turn]
            environment.archive.save(thread)
            environment.archive.flush()
            return (thread.id, picture)
        }
        let removed = try add("Remove")
        XCTAssertNotNil(environment.deleteAllThreads(confirmedIDs: [removed.0]))
        XCTAssertTrue(environment.attachments.exists(removed.1))
        let recent = try add("Keep")
        manager.locked = false
        environment.retryErase()
        environment.archive.flush()
        XCTAssertNil(environment.archive.eraseFailure)
        XCTAssertFalse(environment.attachments.exists(removed.1))
        XCTAssertTrue(environment.attachments.exists(recent.1))
        XCTAssertEqual(environment.archive.library.threads.map(\.id), [recent.0])
    }

    func testDeletingAllThreadsRemovesThreadAndAttachmentBytes() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("VervellumDeleteAll-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let threadsFile = directory.appendingPathComponent("threads.json")
        let environment = LinuxEnvironment(
            settingsFile: directory.appendingPathComponent("settings.json"),
            threadsFile: threadsFile,
            secrets: EphemeralSecretStore())
        let attachment = Attachment(kind: .image, name: "shot.png",
                                    mediaType: "image/png", byteCount: 1)
        try environment.attachments.write(Data([1]), for: attachment)
        var turn = ResearchTurn(question: "Delete everything")
        turn.attachments = [attachment]
        var thread = ResearchThread()
        thread.turns = [turn]
        environment.archive.save(thread)
        environment.archive.flush()

        XCTAssertNotNil(environment.deleteAllThreads(confirmedIDs: [UUID()]))
        XCTAssertEqual(environment.archive.library.threads.map(\.id), [thread.id])
        XCTAssertTrue(environment.attachments.exists(attachment))
        XCTAssertNil(environment.deleteAllThreads(confirmedIDs: [thread.id]))

        XCTAssertTrue(environment.archive.library.threads.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: threadsFile.path))
        XCTAssertFalse(environment.attachments.exists(attachment))
    }
}
#endif
