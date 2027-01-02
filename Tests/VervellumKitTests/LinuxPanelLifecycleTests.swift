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

    func testHistoryDeleteControlsNameTheirActionAndScope() throws {
        guard try requireDisplay() else { return }

        let arm = LinuxPanel.historyDeleteButton(named: "Coastal flooding") {}
        _ = g_object_ref_sink(arm)
        defer { g_object_unref(arm) }
        XCTAssertEqual(String(cString: gtk_button_get_label(vv_button(arm))), "Delete")
        XCTAssertEqual(vv_test_accessible_label_matches(arm, "Delete thread Coastal flooding"), 1)

        let confirm = LinuxPanel.historyConfirmDeleteButton(named: "Coastal flooding") {}
        _ = g_object_ref_sink(confirm)
        defer { g_object_unref(confirm) }
        XCTAssertEqual(String(cString: gtk_button_get_label(vv_button(confirm))), "Delete")
        XCTAssertEqual(
            vv_test_accessible_label_matches(
                confirm, "Confirm delete thread Coastal flooding and any attachments"), 1)

        let cancel = LinuxPanel.historyCancelDeleteButton(named: "Coastal flooding") {}
        _ = g_object_ref_sink(cancel)
        defer { g_object_unref(cancel) }
        XCTAssertEqual(String(cString: gtk_button_get_label(vv_button(cancel))), "Cancel")
        XCTAssertEqual(vv_test_accessible_label_matches(cancel, "Keep thread Coastal flooding"), 1)
    }

    func testNativeCloseKeepsThePanelAvailableForTheShortcut() throws {
        guard try requireDisplay() else { return }

        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("VervellumPanelTest-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let environment = LinuxEnvironment(
            settingsFile: directory.appendingPathComponent("settings.json"),
            threadsFile: directory.appendingPathComponent("threads.json"),
            secrets: EphemeralSecretStore())
        let application = try XCTUnwrap(gtk_application_new(nil, G_APPLICATION_NON_UNIQUE))
        defer { g_object_unref(application) }
        guard g_application_register(vv_gapp(application), nil, nil) != 0 else {
            XCTFail("Could not register the isolated test application.")
            return
        }

        let panel = LinuxPanel(application: application, environment: environment)
        panel.show()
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
#endif
