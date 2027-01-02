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
}
#endif
