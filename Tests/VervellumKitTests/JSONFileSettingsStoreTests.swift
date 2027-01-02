import XCTest
#if canImport(VervellumKit)
@testable import VervellumKit
#else
@testable import Vervellum
#endif

final class JSONFileSettingsStoreTests: XCTestCase {
    private var directory: URL!
    private var file: URL { directory.appendingPathComponent("settings.json") }

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: directory)
    }

    func testSingleKeyWritePreservesExternalChanges() throws {
        let running = JSONFileSettingsStore(url: file)
        running.setString("old", for: "modelName")
        let external = JSONFileSettingsStore(url: file)
        external.setString("new", for: "modelName")
        external.setString("https://local.example/v1", for: "modelEndpoint")

        running.setBool(true, for: "shortcutInstalled")

        let saved = JSONFileSettingsStore(url: file)
        XCTAssertEqual(saved.string(for: "modelName"), "new")
        XCTAssertEqual(saved.string(for: "modelEndpoint"), "https://local.example/v1")
        XCTAssertEqual(saved.bool(for: "shortcutInstalled"), true)
        XCTAssertEqual(running.string(for: "modelName"), "new")
    }

    func testMalformedExternalEditsAreNotOverwritten() throws {
        let running = JSONFileSettingsStore(url: file)
        running.setString("old", for: "modelName")
        for edited in ["{ unfinished", "[]"] {
            try Data(edited.utf8).write(to: file)
            running.setBool(true, for: "shortcutInstalled")
            XCTAssertEqual(running.bool(for: "shortcutInstalled"), true)
            XCTAssertEqual(try Data(contentsOf: file), Data(edited.utf8))
        }
    }

    /// Linux readers edit the file while the panel runs; reads were served from the
    /// copy taken at construction, so an edit reached nothing until a relaunch.
    func testReloadTakesAnExternalEdit() throws {
        let running = JSONFileSettingsStore(url: file)
        running.setString("old", for: "modelName")
        let external = JSONFileSettingsStore(url: file)
        external.setString("new", for: "modelName")

        XCTAssertEqual(running.string(for: "modelName"), "old")
        running.reload()
        XCTAssertEqual(running.string(for: "modelName"), "new")
    }

    /// A file that will not parse is left as it is and the working copy stays.
    func testReloadKeepsTheWorkingCopyWhenTheFileIsUnreadable() throws {
        let running = JSONFileSettingsStore(url: file)
        running.setString("old", for: "modelName")
        running.setBool(true, for: "historyEnabled")

        try Data("{ unfinished".utf8).write(to: file)
        running.reload()
        XCTAssertEqual(running.string(for: "modelName"), "old")
        XCTAssertEqual(running.bool(for: "historyEnabled"), true)

        try FileManager.default.removeItem(at: file)
        running.reload()
        XCTAssertEqual(running.string(for: "modelName"), "old", "a vanished file is not an empty one")
    }

    /// The credential transaction's durability barrier must not be the write that
    /// replaces a hand-damaged settings file the setters deliberately leave alone: it
    /// reports failure, so the transaction stops before deleting any key.
    func testTheDurabilityBarrierFailsClosedOverAnUnreadableFile() throws {
        let running = JSONFileSettingsStore(url: file)
        running.setString("old", for: "modelName")
        XCTAssertTrue(running.synchronize())

        try Data("{ unfinished".utf8).write(to: file)
        XCTAssertFalse(running.synchronize())
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "{ unfinished")
    }

    func testDeletingTheFileDoesNotResurrectCachedKeys() throws {
        let running = JSONFileSettingsStore(url: file)
        running.setString("old", for: "modelName")
        try FileManager.default.removeItem(at: file)
        running.setBool(true, for: "shortcutInstalled")
        XCTAssertNil(JSONFileSettingsStore(url: file).string(for: "modelName"))
    }

    func testKeyRemovalDoesNotRestoreExternallyRemovedKeys() {
        let running = JSONFileSettingsStore(url: file)
        running.setString("old", for: "removedExternally")
        running.setString("old", for: "removedLocally")
        let external = JSONFileSettingsStore(url: file)
        external.setString(nil, for: "removedExternally")

        running.setString(nil, for: "removedLocally")

        let saved = JSONFileSettingsStore(url: file)
        XCTAssertNil(saved.string(for: "removedExternally"))
        XCTAssertNil(saved.string(for: "removedLocally"))
    }
}
