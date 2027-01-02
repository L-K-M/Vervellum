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

        try Data("{\"keptThreads\": \(limits.upperBound)}".utf8).write(to: settings)
        let restored = LinuxEnvironment(settingsFile: settings, threadsFile: threads,
                                        secrets: EphemeralSecretStore())
        XCTAssertEqual(restored.archive.library.threads.last?.turns.first?.attachments, [picture])
        XCTAssertNotNil(store.data(for: picture))
    }
}
#endif
