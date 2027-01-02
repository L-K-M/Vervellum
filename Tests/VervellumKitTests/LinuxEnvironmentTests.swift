#if os(Linux)
import Foundation
import XCTest
@testable import VervellumKit

final class LinuxEnvironmentTests: XCTestCase {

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

    /// Delete-all is a privacy promise about both halves of local history: the JSON
    /// that names the pictures and the pictures beside it.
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

        XCTAssertNil(environment.deleteAllThreads())

        XCTAssertTrue(environment.archive.library.threads.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: threadsFile.path))
        XCTAssertFalse(environment.attachments.exists(attachment))
    }
}
#endif
