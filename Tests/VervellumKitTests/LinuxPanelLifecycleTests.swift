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

    func testClipboardTextIsReadOnlyWhenTheCallerOptsIn() throws {
        guard try requireDisplay() else { return }
        guard let display = gdk_display_get_default() else {
            XCTFail("A display must have a clipboard.")
            return
        }
        let clipboard = gdk_display_get_clipboard(display)
        let value = "API_KEY=syntheticvalue123456"
        gdk_clipboard_set_text(clipboard, value)

        let view = GTK.textView()
        _ = g_object_ref_sink(view)
        defer { g_object_unref(view) }

        XCTAssertFalse(GTK.readClipboard(view, includeText: false) { _ in
            XCTFail("Text must fall through to GTK when the caller did not opt in")
        })

        var result: GTK.Dropped?
        XCTAssertTrue(GTK.readClipboard(view, includeText: true) { result = $0 })
        let deadline = Date().addingTimeInterval(2)
        while result == nil, Date() < deadline {
            while g_main_context_iteration(nil, 0) != 0 {}
            Thread.sleep(forTimeInterval: 0.005)
        }
        XCTAssertEqual(result, .text(value))
    }

    func testPastedTextInsertsAtTheCaret() throws {
        guard try requireDisplay() else { return }
        let view = GTK.textView()
        _ = g_object_ref_sink(view)
        defer { g_object_unref(view) }
        GTK.setText(view, "before")
        let buffer = gtk_text_view_get_buffer(vv_text_view(view))
        var end = GtkTextIter()
        gtk_text_buffer_get_end_iter(buffer, &end)
        gtk_text_buffer_place_cursor(buffer, &end)

        GTK.insertText(" after", into: view)

        XCTAssertEqual(GTK.text(of: view), "before after")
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
