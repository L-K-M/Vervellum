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

    func testRowActionsNameTheirTargetAndUseTextLabels() throws {
        guard try requireDisplay() else { return }

        let delete = LinuxPanel.historyDeleteButton(named: "Coastal flooding") {}
        _ = g_object_ref_sink(delete)
        defer { g_object_unref(delete) }
        XCTAssertEqual(String(cString: gtk_button_get_label(vv_button(delete))), "Delete")
        XCTAssertEqual(vv_test_accessible_label_matches(delete, "Delete thread Coastal flooding"), 1)

        let remove = LinuxPanel.queuedQuestionRemovalButton(
            named: "  What changes\nat high tide?  ") {}
        _ = g_object_ref_sink(remove)
        defer { g_object_unref(remove) }
        XCTAssertEqual(String(cString: gtk_button_get_label(vv_button(remove))), "Remove")
        XCTAssertEqual(
            vv_test_accessible_label_matches(remove,
                "Remove queued question What changes at high tide?"), 1)
    }

    func testComposerCarriesLabelAndKeyDescriptionForAssistiveTechnology() throws {
        guard try requireDisplay() else { return }

        let view = GTK.textView()
        _ = g_object_ref_sink(view)
        defer { g_object_unref(view) }
        GTK.setAccessibleLabel("Question", on: view)
        let description = LinuxPanel.composerDescription(submitOnReturn: true)
        GTK.setAccessibleDescription(description, on: view)

        XCTAssertEqual(vv_test_accessible_label_matches(view, "Question"), 1)
        XCTAssertEqual(vv_test_accessible_description_matches(view, description), 1)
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
