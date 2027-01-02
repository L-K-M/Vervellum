#if os(Linux)
import Foundation
import XCTest
@testable import VervellumKit

final class LinuxEnvironmentTests: XCTestCase {

    /// A thread deleted from History takes its screenshots with it, now, and
    /// leaves every other thread's alone.
    func testSweepingAfterARemovalDeletesOnlyTheRemovedThreadsBytes() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("VervellumSweep-\(UUID().uuidString)")
        let environment = LinuxEnvironment(
            settingsFile: directory.appendingPathComponent("settings.json"),
            threadsFile: directory.appendingPathComponent("threads.json"),
            secrets: EphemeralSecretStore())
        let store = environment.attachments

        var kept = ResearchThread()
        var keptTurn = ResearchTurn(question: "kept")
        let keptPicture = Attachment(kind: .image, name: "kept.png", mediaType: "image/png", byteCount: 3)
        try store.write(Data("png".utf8), for: keptPicture)
        keptTurn.attachments = [keptPicture]
        kept.turns = [keptTurn]
        var removed = ResearchThread()
        var removedTurn = ResearchTurn(question: "removed")
        let removedPicture = Attachment(kind: .image, name: "removed.png", mediaType: "image/png", byteCount: 3)
        try store.write(Data("png".utf8), for: removedPicture)
        removedTurn.attachments = [removedPicture]
        removed.turns = [removedTurn]
        environment.archive.save(kept)
        environment.archive.save(removed)
        environment.archive.flush()

        environment.archive.delete(id: removed.id)
        environment.removeAttachments(of: removed, keeping: [])

        XCTAssertFalse(store.exists(removedPicture), "the deleted thread's bytes go with it")
        XCTAssertTrue(store.exists(keptPicture), "a surviving thread keeps its bytes")
        XCTAssertEqual(environment.archive.library.threads.map(\.id), [kept.id])
    }

    /// The bytes go at once, not after the sweep's grace window, and a thread the
    /// panel still holds in memory keeps its own through somebody else's delete.
    func testRemovalIsImmediateAndKeepsWhatAHeldThreadNames() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("VervellumSweep-\(UUID().uuidString)")
        let environment = LinuxEnvironment(
            settingsFile: directory.appendingPathComponent("settings.json"),
            threadsFile: directory.appendingPathComponent("threads.json"),
            secrets: EphemeralSecretStore())
        var other = ResearchThread()
        var turn = ResearchTurn(question: "deleted")
        let picture = Attachment(kind: .image, name: "live.png", mediaType: "image/png", byteCount: 3)
        try environment.attachments.write(Data("png".utf8), for: picture)
        turn.attachments = [picture]
        other.turns = [turn]
        environment.archive.save(other)
        environment.archive.flush()
        environment.archive.delete(id: other.id)

        // Still named by a thread the panel holds: kept.
        environment.removeAttachments(of: other, keeping: LinuxPanel.retainedAttachmentIDs(
            in: [other], pending: []))
        XCTAssertTrue(environment.attachments.exists(picture))

        // Nothing holds it any more: removed now, though it is seconds old.
        environment.removeAttachments(of: other, keeping: [])
        XCTAssertFalse(environment.attachments.exists(picture))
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
