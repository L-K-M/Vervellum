#if os(Linux)
import CGtk
import Foundation
import XCTest
@testable import VervellumKit

final class LinuxPanelLifecycleTests: XCTestCase {

    func testAttachmentRemovalButtonNamesTheFileForAssistiveTechnology() throws {
        guard try requireDisplay() else { return }

        let button = LinuxPanel.attachmentRemovalButton(named: "report.pdf") {}
        _ = g_object_ref_sink(button)
        defer { g_object_unref(button) }

        XCTAssertEqual(String(cString: gtk_button_get_label(vv_button(button))), "✕",
                       "the compact visual treatment should stay unchanged")
        XCTAssertEqual(vv_test_accessible_label_matches(button, "Remove report.pdf attachment"), 1,
                       "the ✕ button should announce which file it removes")
    }

    func testNativeCloseKeepsThePanelAvailableAndReadinessCached() throws {
        guard try requireDisplay() else { return }

        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("VervellumPanelTest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let settingsFile = directory.appendingPathComponent("settings.json")
        let settings = """
            {"modelEndpoint":"https://api.example.com/v1","modelName":"demo-model",\
            "searchProvider":"mcp","searchEndpoint":"https://search.example.com/mcp"}
            """
        try Data(settings.utf8).write(to: settingsFile)

        let secrets = CountingSecretStore()
        let environment = LinuxEnvironment(
            settingsFile: settingsFile,
            threadsFile: directory.appendingPathComponent("threads.json"),
            secrets: secrets)
        let application = try XCTUnwrap(gtk_application_new(nil, G_APPLICATION_NON_UNIQUE))
        defer { g_object_unref(application) }
        guard g_application_register(vv_gapp(application), nil, nil) != 0 else {
            XCTFail("Could not register the isolated test application.")
            return
        }

        let panel = LinuxPanel(application: application, environment: environment)
        let readsAfterInit = secrets.reads
        XCTAssertGreaterThan(readsAfterInit, 0, "the initial empty state reads readiness")
        panel.show()
        XCTAssertEqual(secrets.reads, readsAfterInit,
                       "re-showing an unchanged empty panel must not relaunch secret-tool")
        let window = try XCTUnwrap(gtk_application_get_active_window(application))
        // Hold the object through the failing baseline's destruction, so this test
        // detects lost application ownership instead of dereferencing freed memory.
        _ = g_object_ref(window)
        defer {
            gtk_window_destroy(window)
            g_object_unref(window)
        }

        gtk_window_close(window)
        XCTAssertEqual(gtk_window_get_application(window), application)
        guard gtk_window_get_application(window) == application else { return }

        panel.toggle()
        XCTAssertEqual(gtk_application_get_active_window(application), window)
        gtk_window_close(window)
        XCTAssertEqual(gtk_window_get_application(window), application)
        panel.toggle()
        XCTAssertEqual(gtk_application_get_active_window(application), window)
    }

    private func requireDisplay() throws -> Bool {
        guard gtk_init_check() != 0 else {
            if ProcessInfo.processInfo.environment["VERVELLUM_REQUIRE_DISPLAY"] == "1" {
                XCTFail("The GTK smoke test requires a working display.")
                return false
            }
            throw XCTSkip("Requires a GTK display, such as Xvfb.")
        }
        return true
    }
}

private final class CountingSecretStore: SecretStore {
    private let backing = EphemeralSecretStore()
    private(set) var reads = 0

    var backendDescription: String { backing.backendDescription }

    func value(for account: SecretAccount) -> String? {
        reads += 1
        return backing.value(for: account)
    }

    func set(_ secret: String, for account: SecretAccount) throws {
        try backing.set(secret, for: account)
    }

    func delete(_ account: SecretAccount) throws {
        try backing.delete(account)
    }
}
#endif
