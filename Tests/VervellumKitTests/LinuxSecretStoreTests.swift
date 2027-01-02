#if os(Linux)
import Foundation
import XCTest
@testable import VervellumKit

final class LinuxSecretStoreTests: XCTestCase {
    private var directory: URL!
    private var file: URL { directory.appendingPathComponent("secrets.json") }
    private let account = SecretAccount.derived(from: .modelAPIKey, for: UUID())

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("VervellumSecretTest-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testUnconfirmedKeyringClearPreservesTheFileCopy() throws {
        let store = LinuxSecretStore(fileURL: file, toolPath: "/mock/secret-tool") {
            _, _, _ in nil
        }
        try store.set("synthetic-file-secret", for: account)
        XCTAssertEqual(store.value(for: account), "synthetic-file-secret")

        XCTAssertThrowsError(try store.delete(account)) { error in
            let research = error as? ResearchError
            XCTAssertTrue(research?.message.contains("file copy was left unchanged") == true)
        }
        XCTAssertEqual(store.value(for: account), "synthetic-file-secret")
    }

    func testConfirmedClearRemovesKeyringAndFileCopies() throws {
        let fileStore = LinuxSecretStore(fileURL: file, toolPath: nil) { _, _, _ in nil }
        try fileStore.set("synthetic-file-secret", for: account)
        var keyring: String? = "synthetic-keyring-secret"
        let store = LinuxSecretStore(fileURL: file, toolPath: "/mock/secret-tool") {
            _, arguments, _ in
            switch arguments.first {
            case "lookup": return keyring
            case "clear":
                keyring = nil
                return ""
            default: return nil
            }
        }

        try store.delete(account)

        XCTAssertNil(keyring)
        XCTAssertNil(store.value(for: account))
    }

    func testDeleteWithoutSecretToolIsIdempotent() throws {
        let store = LinuxSecretStore(fileURL: file, toolPath: nil) { _, _, _ in nil }
        try store.set("synthetic-file-secret", for: account)

        try store.delete(account)

        XCTAssertNil(store.value(for: account))
        XCTAssertNoThrow(try store.delete(account))
    }
}
#endif
