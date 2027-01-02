#if os(Linux)
import Foundation
import XCTest
@testable import VervellumKit

final class LinuxSecretStoreTests: XCTestCase {
    private var directory: URL!
    private var file: URL { directory.appendingPathComponent("secrets.json") }
    private let account = SecretAccount.derived(from: .modelAPIKey, for: UUID())
    private let unrelatedAccount = SecretAccount.derived(from: .searchAPIKey, for: UUID())

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("VervellumSecretTest-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testDamagedFileCannotConfirmDeletionOrBeOverwritten() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let bytes = Data("{invalid".utf8)
        try bytes.write(to: file)
        let store = LinuxSecretStore(fileURL: file, toolPath: nil, runCommand: { _,_,_ in nil })
        XCTAssertThrowsError(try store.delete(account))
        XCTAssertThrowsError(try store.set("synthetic", for: account))
        XCTAssertEqual(try Data(contentsOf: file), bytes)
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

    func testDeleteWithoutSecretToolIsIdempotentAndPreservesOtherAccounts() throws {
        let store = LinuxSecretStore(fileURL: file, toolPath: nil) { _, _, _ in nil }
        try store.set("synthetic-file-secret", for: account)
        try store.set("synthetic-unrelated-secret", for: unrelatedAccount)

        try store.delete(account)

        XCTAssertNil(store.value(for: account))
        XCTAssertEqual(store.value(for: unrelatedAccount), "synthetic-unrelated-secret")
        XCTAssertNoThrow(try store.delete(account))
        XCTAssertEqual(store.value(for: unrelatedAccount), "synthetic-unrelated-secret")
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        XCTAssertEqual(attributes[.posixPermissions] as? NSNumber, 0o600)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path),
                       ["secrets.json"])
    }

    func testFailedReplacementPreservesPriorFileAndOtherAccounts() throws {
        let working = LinuxSecretStore(fileURL: file, toolPath: nil) { _, _, _ in nil }
        try working.set("synthetic-file-secret", for: account)
        try working.set("synthetic-unrelated-secret", for: unrelatedAccount)
        let failing = LinuxSecretStore(fileURL: file, toolPath: nil,
                                       renameFile: { _, _ in -1 }) { _, _, _ in nil }

        XCTAssertThrowsError(try failing.delete(account))

        let reloaded = LinuxSecretStore(fileURL: file, toolPath: nil) { _, _, _ in nil }
        XCTAssertEqual(reloaded.value(for: account), "synthetic-file-secret")
        XCTAssertEqual(reloaded.value(for: unrelatedAccount), "synthetic-unrelated-secret")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path),
                       ["secrets.json"])
    }
}
#endif
