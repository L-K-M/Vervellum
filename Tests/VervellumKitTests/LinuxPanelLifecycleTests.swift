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

    func testQueueAndHistoryButtonsNameTheirTargets() throws {
        guard try requireDisplay() else { return }

        let queue = LinuxPanel.queueRemovalButton(question: "Compare these sources") {}
        let thread = LinuxPanel.threadDeletionButton(named: "Earlier research") {}
        _ = g_object_ref_sink(queue)
        _ = g_object_ref_sink(thread)
        defer {
            g_object_unref(queue)
            g_object_unref(thread)
        }

        XCTAssertEqual(String(cString: gtk_button_get_label(vv_button(queue))), "✕")
        XCTAssertEqual(String(cString: gtk_button_get_label(vv_button(thread))), "✕")
        XCTAssertEqual(vv_test_accessible_label_matches(
            queue, "Remove queued question: Compare these sources"), 1)
        XCTAssertEqual(vv_test_accessible_label_matches(
            thread, "Delete thread: Earlier research"), 1)
        XCTAssertEqual(String(cString: try XCTUnwrap(gtk_widget_get_tooltip_text(queue))),
                       "Remove queued question: Compare these sources")
        XCTAssertEqual(String(cString: try XCTUnwrap(gtk_widget_get_tooltip_text(thread))),
                       "Delete thread: Earlier research")
    }

    func testThreadDeletionButtonBoundsEmptyAndLongNames() throws {
        guard try requireDisplay() else { return }

        let untitled = LinuxPanel.threadDeletionButton(named: "  ") {}
        let long = LinuxPanel.threadDeletionButton(named: String(repeating: "x", count: 120)) {}
        _ = g_object_ref_sink(untitled)
        _ = g_object_ref_sink(long)
        defer {
            g_object_unref(untitled)
            g_object_unref(long)
        }

        XCTAssertEqual(vv_test_accessible_label_matches(
            untitled, "Delete thread: untitled thread"), 1)
        XCTAssertEqual(vv_test_accessible_label_matches(
            long, "Delete thread: " + String(repeating: "x", count: 90)), 1)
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
