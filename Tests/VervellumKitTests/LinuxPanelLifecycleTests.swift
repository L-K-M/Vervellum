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

        XCTAssertEqual(String(cString: gtk_button_get_icon_name(vv_button(button))), "window-close-symbolic")
        XCTAssertEqual(vv_test_accessible_label_matches(button, "Remove report.pdf attachment"), 1,
                       "the ✕ button should announce which file it removes")
    }

    func testInsertedPasteReplacesTheSelectionAtTheCaret() throws {
        guard try requireDisplay() else { return }

        let view = GTK.textView()
        _ = g_object_ref_sink(view)
        defer { g_object_unref(view) }
        let buffer = gtk_text_view_get_buffer(vv_text_view(view))

        gtk_text_buffer_set_text(buffer, "abcdef", -1)
        var start = GtkTextIter()
        var end = GtkTextIter()
        gtk_text_buffer_get_iter_at_offset(buffer, &start, 1)
        gtk_text_buffer_get_iter_at_offset(buffer, &end, 4)
        gtk_text_buffer_select_range(buffer, &start, &end)

        GTK.insertText(view, "X")
        XCTAssertEqual(GTK.text(of: view), "aXef",
                       "a paste replaces the selection rather than bracketing it")

        gtk_text_buffer_get_iter_at_offset(buffer, &end, 3)
        gtk_text_buffer_place_cursor(buffer, &end)
        GTK.insertText(view, "Y")
        XCTAssertEqual(GTK.text(of: view), "aXeYf",
                       "with no selection a paste lands at the caret")
    }

    /// A clipboard answer can arrive after the reader has typed or selected something
    /// else. The guard must then lose the paste, never the newer composer state.
    func testDelayedPasteGuardRefusesChangedComposer() throws {
        guard try requireDisplay() else { return }

        let view = GTK.textView()
        _ = g_object_ref_sink(view)
        defer { g_object_unref(view) }
        let buffer = gtk_text_view_get_buffer(vv_text_view(view))
        var start = GtkTextIter()
        var end = GtkTextIter()

        gtk_text_buffer_set_text(buffer, "abcdef", -1)
        gtk_text_buffer_get_iter_at_offset(buffer, &start, 1)
        gtk_text_buffer_get_iter_at_offset(buffer, &end, 4)
        gtk_text_buffer_select_range(buffer, &start, &end)
        let unchanged = GTK.composerSnapshot(view)
        XCTAssertTrue(GTK.insertTextIfUnchanged(view, "X", expected: unchanged))
        XCTAssertEqual(GTK.text(of: view), "aXef",
                       "an unchanged composer is the paste's original target")

        gtk_text_buffer_set_text(buffer, "abcdef", -1)
        gtk_text_buffer_get_iter_at_offset(buffer, &start, 1)
        gtk_text_buffer_get_iter_at_offset(buffer, &end, 4)
        gtk_text_buffer_select_range(buffer, &start, &end)
        let beforeSelectionChange = GTK.composerSnapshot(view)
        gtk_text_buffer_get_iter_at_offset(buffer, &start, 2)
        gtk_text_buffer_get_iter_at_offset(buffer, &end, 5)
        gtk_text_buffer_select_range(buffer, &start, &end)
        XCTAssertFalse(GTK.insertTextIfUnchanged(view, "X", expected: beforeSelectionChange))
        XCTAssertEqual(GTK.text(of: view), "abcdef",
                       "a newer selection must not be deleted by the older paste")

        gtk_text_buffer_get_iter_at_offset(buffer, &start, 1)
        gtk_text_buffer_get_iter_at_offset(buffer, &end, 4)
        gtk_text_buffer_select_range(buffer, &start, &end)
        let beforeEdit = GTK.composerSnapshot(view)
        gtk_text_buffer_set_text(buffer, "abcxef", -1)
        XCTAssertFalse(GTK.insertTextIfUnchanged(view, "X", expected: beforeEdit))
        XCTAssertEqual(GTK.text(of: view), "abcxef",
                       "even a same-length edit makes the delayed paste stale")
    }

    func testHistoryKeepsKeyboardFocusWhenABackgroundTurnReordersRows() throws {
        guard try requireDisplay() else { return }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let archive = ThreadArchive(fileURL: directory.appendingPathComponent("threads.json"))
        var first = ResearchThread()
        first.turns = [ResearchTurn(question: "Tides")]
        var second = ResearchThread()
        second.turns = [ResearchTurn(question: "Clouds")]
        archive.save(first)
        archive.save(second)
        defer { archive.flush() }
        let history = LinuxHistoryView(archive: archive, onOpen: { _ in XCTFail() },
                                       onDelete: { _ in XCTFail() }, onDeleteAll: {}, onBack: {})
        let window = try XCTUnwrap(gtk_window_new())
        gtk_window_set_child(vv_window(window), history.widget)
        defer { gtk_window_destroy(vv_window(window)) }
        history.show()
        XCTAssertEqual(vv_test_accessible_label_matches(history.search, "Search questions, answers and sources"), 1)
        let row = try XCTUnwrap(gtk_widget_get_first_child(history.rows))
        let delete = try XCTUnwrap(gtk_widget_get_last_child(row))
        XCTAssertEqual(vv_test_accessible_label_matches(delete, "Delete thread: Clouds"), 1)
        gtk_widget_grab_focus(delete)
        XCTAssertEqual(gtk_window_get_focus(vv_window(window)), delete)

        // While the window is inactive has_focus is false even for the
        // control GTK intends to focus when the reader comes back.
        first.turns.append(ResearchTurn(question: "New turn"))
        archive.save(first)
        history.refresh()
        let updated = try XCTUnwrap(gtk_widget_get_last_child(history.rows))
        let restored = try XCTUnwrap(gtk_widget_get_last_child(updated))
        XCTAssertEqual(vv_test_accessible_label_matches(restored, "Delete thread: Clouds"), 1)
        XCTAssertEqual(gtk_window_get_focus(vv_window(window)), restored)
    }

    func testHistoryUsesTheCurrentFilteredThreadAndAsksBeforeDeletion() throws {
        guard try requireDisplay() else { return }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let archive = ThreadArchive(fileURL: directory.appendingPathComponent("threads.json"))
        var match = ResearchThread()
        match.turns = [ResearchTurn(question: "Tidal drift")]
        var other = ResearchThread()
        other.turns = [ResearchTurn(question: "Sunspots")]
        archive.save(match)
        archive.save(other)
        var opened: ResearchThread?
        var requested: UUID?
        let view = LinuxHistoryView(archive: archive, onOpen: { opened = $0 },
                                    onDelete: { requested = $0 }, onDeleteAll: { XCTFail() }, onBack: {})
        let window = try XCTUnwrap(gtk_window_new())
        gtk_window_set_child(vv_window(window), view.widget)
        defer { gtk_window_destroy(vv_window(window)) }
        view.show()
        GTK.setEntryText(view.search, "drift")
        view.refresh()
        let row = try XCTUnwrap(gtk_widget_get_first_child(view.rows))
        XCTAssertNil(gtk_widget_get_next_sibling(row))
        let open = try XCTUnwrap(gtk_widget_get_first_child(row))
        let delete = try XCTUnwrap(gtk_widget_get_next_sibling(open))
        match.turns[0].answer = "A new answer"
        archive.save(match)
        view.refresh()
        XCTAssertEqual(gtk_widget_get_first_child(view.rows), row)
        vv_test_click(open)
        XCTAssertEqual(opened?.turns.first?.answer, "A new answer")
        vv_test_click(delete)
        XCTAssertEqual(requested, match.id)
        XCTAssertEqual(archive.library.threads.count, 2)
        XCTAssertTrue(view.handleEscape())
        XCTAssertFalse(view.handleEscape())
        XCTAssertEqual(GTK.entryText(view.search), "")
        archive.flush()
    }

    private func withPanel(_ body: (LinuxPanel, LinuxEnvironment, UnsafeMutablePointer<GtkWindow>) throws -> Void) throws {
        guard try requireDisplay() else { return }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let environment = LinuxEnvironment(
            settingsFile: directory.appendingPathComponent("settings.json"),
            threadsFile: directory.appendingPathComponent("threads.json"),
            secrets: EphemeralSecretStore())
        let application = try XCTUnwrap(gtk_application_new("ch.lkmc.Vervellum.Test.t\(UUID().uuidString)", G_APPLICATION_NON_UNIQUE))
        defer { g_object_unref(application) }
        guard g_application_register(vv_gapp(application), nil, nil) != 0 else {
            return XCTFail("Could not register the isolated test application.")
        }
        let panel = LinuxPanel(application: application, environment: environment)
        panel.show()
        let window = try XCTUnwrap(gtk_application_get_active_window(application))
        defer { gtk_window_destroy(window) }
        try body(panel, environment, window)
    }

    func testCommandRowsKeepTheirIdentityAndAcceptArguments() throws {
        func suggestion(in widget: GTK.Widget) -> GTK.Widget? {
            if gtk_widget_has_css_class(widget, "suggestion") != 0 { return widget }
            var next = gtk_widget_get_first_child(widget)
            while let child = next {
                if let match = suggestion(in: child) { return match }
                next = gtk_widget_get_next_sibling(child)
            }
            return nil
        }

        try withPanel { _, _, window in
            let composer = try XCTUnwrap(gtk_window_get_focus(window))
            let root = try XCTUnwrap(gtk_window_get_child(window))
            GTK.setTextAndPlaceCursorAtEnd(composer, "/mo")
            let row = try XCTUnwrap(suggestion(in: root))
            _ = g_object_ref(row)
            defer { g_object_unref(row) }
            let entry = try XCTUnwrap(LinuxPanel.suggestions(for: "/mo").first)
            XCTAssertEqual(vv_test_accessible_label_matches(row, "/model, \(entry.summary), selected"), 1)
            gtk_text_buffer_insert_at_cursor(gtk_text_view_get_buffer(vv_text_view(composer)), "d", -1)
            let after = try XCTUnwrap(suggestion(in: root))
            XCTAssertEqual(row, after, "typing within the same match should retain the control")
            vv_test_click(after)
            XCTAssertEqual(GTK.text(of: composer), "/model ")
            XCTAssertNil(suggestion(in: root))
            XCTAssertEqual(gtk_window_get_focus(window), composer)
        }
    }

    func testClipboardReplyCannotFollowTheUserOutOfTheComposer() throws {
        // Never replace the desktop clipboard during an ordinary local test run.
        guard ProcessInfo.processInfo.environment["VERVELLUM_TEST_CLIPBOARD"] == "1" else {
            throw XCTSkip("Requires a private clipboard under Xvfb.")
        }
        try withPanel { panel, environment, window in
            let composer = try XCTUnwrap(gtk_window_get_focus(window))
            let clipboard = try XCTUnwrap(vv_widget_clipboard(composer))
            let text = "api_key=fakeexamplecredential"
            gdk_clipboard_set_text(clipboard, text)
            let redacted = SecretRedactor.redact(text)
            XCTAssertTrue(redacted.didRedact)
            func drainPaste() {
                // The local offer completes at default priority before idle work.
                var done = false
                GTK.onMainLoop { done = true }
                let deadline = Date().addingTimeInterval(2)
                while !done && Date() < deadline {
                    _ = g_main_context_iteration(nil, 0)
                }
                XCTAssertTrue(done)
            }

            vv_test_paste(composer)
            gtk_window_close(window)
            panel.show()
            drainPaste()
            XCTAssertEqual(GTK.text(of: composer), "", "a hidden panel lost its paste destination")
            GTK.setText(composer, "")
            vv_test_paste(composer)
            gtk_window_set_focus(window, nil)
            drainPaste()
            XCTAssertEqual(GTK.text(of: composer), "", "moving focus cancels a pending paste")
            gtk_widget_grab_focus(composer)
            GTK.setText(composer, "")
            vv_test_paste(composer)
            environment.preferences.redactSecrets = false
            drainPaste()
            XCTAssertEqual(GTK.text(of: composer), redacted.text, "the original privacy choice still applies")
        }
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
        let application = try XCTUnwrap(gtk_application_new("ch.lkmc.Vervellum.Test.t\(UUID().uuidString)", G_APPLICATION_NON_UNIQUE))
        defer { g_object_unref(application) }
        guard g_application_register(vv_gapp(application), nil, nil) != 0 else {
            XCTFail("Could not register the isolated test application.")
            return
        }

        let panel = LinuxPanel(application: application, environment: environment)
        panel.show()
        let window = try XCTUnwrap(gtk_application_get_active_window(application))
        XCTAssertNotNil(gtk_window_get_titlebar(window))
        let composer = try XCTUnwrap(gtk_window_get_focus(window))
        XCTAssertEqual(vv_test_accessible_label_matches(composer, "Question"), 1)
        XCTAssertEqual(gtk_text_view_get_accepts_tab(vv_text_view(composer)), 0)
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
        let application = try XCTUnwrap(gtk_application_new("ch.lkmc.Vervellum.Test.t\(UUID().uuidString)", G_APPLICATION_NON_UNIQUE))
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

    func requireDisplay() throws -> Bool {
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
