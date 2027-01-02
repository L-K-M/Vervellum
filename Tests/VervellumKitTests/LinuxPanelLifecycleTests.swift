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

    func testNativeCloseFlushesPendingArchiveWrite() throws {
        guard try requireDisplay() else { return }

        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("VervellumFlushTest-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let threadsFile = directory.appendingPathComponent("threads.json")
        let environment = LinuxEnvironment(
            settingsFile: directory.appendingPathComponent("settings.json"),
            threadsFile: threadsFile,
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
        _ = g_object_ref(window)
        defer {
            gtk_window_destroy(window)
            g_object_unref(window)
        }

        var thread = ResearchThread()
        var turn = ResearchTurn(question: "Synthetic persistence check")
        turn.stage = .complete
        turn.answer = "The latest answer."
        thread.turns = [turn]
        environment.archive.save(thread)

        // Do not wait for the archive's one-second debounce. The close itself is the
        // durability boundary this regression test protects.
        gtk_window_close(window)

        let reloaded = ThreadArchive(fileURL: threadsFile)
        XCTAssertEqual(reloaded.library.threads.map(\.id), [thread.id])
        XCTAssertEqual(reloaded.library.threads.first?.turns.first?.answer, "The latest answer.")
    }

    private func requireDisplay() throws -> Bool {
        // The display is asked for as well as the init result, because the two
        // disagree on the second call in one process: a `gtk_init_check()` that
        // failed to open a display leaves GTK answering yes to the next one, so in
        // a serial run the first test skips and the second builds a window with no
        // display and dies with signal 11 inside libgtk, taking the whole run with
        // it. A nil default display is the fact the widget code needs, whatever the
        // init call says about it.
        guard gtk_init_check() != 0, gdk_display_get_default() != nil else {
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
