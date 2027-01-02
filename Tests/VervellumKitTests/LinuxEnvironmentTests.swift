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

    /// Deleting a thread is not complete while its bytes are still sitting beside the
    /// library. The deletion is flushed first, so the sweep cannot outrun the debounced
    /// write and leave a resurrected thread pointing at missing attachments.
    func testDeletingAThreadSweepsOnlyAttachmentsNothingElseNames() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("VervellumDeleteSweep-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let threadsFile = directory.appendingPathComponent("threads.json")
        let environment = LinuxEnvironment(
            settingsFile: directory.appendingPathComponent("settings.json"),
            threadsFile: threadsFile,
            secrets: EphemeralSecretStore())

        func attachment(named name: String) -> Attachment {
            Attachment(kind: .image, name: name, mediaType: "image/png", byteCount: 1)
        }
        let doomedAttachment = attachment(named: "doomed.png")
        let survivingAttachment = attachment(named: "surviving.png")
        for item in [doomedAttachment, survivingAttachment] {
            try environment.attachments.write(Data([1]), for: item)
            let file = AttachmentStore.directory(besideThreadFile: threadsFile)
                .appendingPathComponent(item.id.uuidString)
            try FileManager.default.setAttributes(
                [.modificationDate: Date().addingTimeInterval(-600)],
                ofItemAtPath: file.path)
        }

        var doomedTurn = ResearchTurn(question: "Delete this")
        doomedTurn.attachments = [doomedAttachment]
        var doomed = ResearchThread()
        doomed.turns = [doomedTurn]
        var survivingTurn = ResearchTurn(question: "Keep this")
        survivingTurn.attachments = [survivingAttachment]
        var surviving = ResearchThread()
        surviving.turns = [survivingTurn]
        environment.archive.save(doomed)
        environment.archive.save(surviving)
        environment.archive.flush()

        environment.deleteThread(id: doomed.id)

        XCTAssertFalse(environment.archive.library.threads.contains { $0.id == doomed.id })
        XCTAssertFalse(environment.attachments.exists(doomedAttachment),
                       "the deleted thread's unshared bytes should be swept")
        XCTAssertTrue(environment.attachments.exists(survivingAttachment),
                      "another thread's attachment is still referenced")
        let stored = try String(contentsOf: threadsFile, encoding: .utf8)
        XCTAssertFalse(stored.contains(doomed.id.uuidString),
                       "the delete must reach disk before the sweep is allowed")
    }
}
#endif
