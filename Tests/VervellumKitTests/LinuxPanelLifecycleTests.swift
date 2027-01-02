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

    func testDelayedClipboardPasteUsesRedactionChoiceCapturedAtShortcut() throws {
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

        let preferences = CorePreferences(store: MemorySettingsStore())
        XCTAssertTrue(preferences.redactSecrets)
        var completion: (dropped: GTK.Dropped?, redactSecrets: Bool)?
        XCTAssertTrue(LinuxPanel.readPasteClipboard(
            view,
            redactSecrets: preferences.redactSecrets
        ) { dropped, redactSecrets in
            completion = (dropped, redactSecrets)
        })

        // Another application may own the clipboard and answer after the settings
        // changed. The paste has to keep the policy that was active when Ctrl-V began.
        preferences.redactSecrets = false
        let deadline = Date().addingTimeInterval(2)
        while completion == nil, Date() < deadline {
            while g_main_context_iteration(nil, 0) != 0 {}
            Thread.sleep(forTimeInterval: 0.005)
        }

        let completed = try XCTUnwrap(completion)
        XCTAssertEqual(completed.dropped, .text(value))
        XCTAssertTrue(completed.redactSecrets)
        guard let dropped = completed.dropped,
              case .text(let text) = dropped else {
            return XCTFail("Expected clipboard text.")
        }
        let redacted = LinuxPanel.preparedPaste(text, redact: completed.redactSecrets)
        XCTAssertEqual(redacted.redactionCount, 1)
        XCTAssertFalse(redacted.text.contains("syntheticvalue123456"))

        // The reverse transition stays native too: turning redaction on after a
        // shortcut began must not retroactively reroute that paste.
        var lateCompletion = false
        XCTAssertFalse(LinuxPanel.readPasteClipboard(
            view,
            redactSecrets: preferences.redactSecrets
        ) { _, _ in
            lateCompletion = true
        })
        preferences.redactSecrets = true
        XCTAssertFalse(lateCompletion)
    }

    func testDelayedClipboardReplyLeavesANewerSelectionOrDraftUntouched() throws {
        guard try requireDisplay() else { return }
        guard let display = gdk_display_get_default() else {
            XCTFail("A display must have a clipboard.")
            return
        }
        let clipboard = gdk_display_get_clipboard(display)
        let secret = "API_KEY=syntheticvalue123456"
        gdk_clipboard_set_text(clipboard, secret)

        let view = GTK.textView()
        _ = g_object_ref_sink(view)
        defer { g_object_unref(view) }
        GTK.setText(view, "before after")
        select(0..<6, in: view)

        let preferences = CorePreferences(store: MemorySettingsStore())
        let threadID = UUID()
        let attachmentID = UUID()
        let target = LinuxPanel.PasteTarget(
            threadID: threadID,
            attachmentIDs: [attachmentID],
            textState: GTK.textState(of: view)
        )
        var completed: GTK.Dropped?
        XCTAssertTrue(LinuxPanel.readPasteClipboard(
            view,
            redactSecrets: preferences.redactSecrets
        ) { dropped, _ in
            completed = dropped
        })

        // The reader selects different words while the clipboard owner is answering.
        select(7..<12, in: view)
        let newerState = GTK.textState(of: view)
        preferences.redactSecrets = false
        let deadline = Date().addingTimeInterval(2)
        while completed == nil, Date() < deadline {
            while g_main_context_iteration(nil, 0) != 0 {}
            Thread.sleep(forTimeInterval: 0.005)
        }

        guard let dropped = completed,
              case .text(let text) = dropped else {
            return XCTFail("Expected the delayed clipboard text.")
        }
        let redacted = LinuxPanel.preparedPaste(text, redact: true)
        XCTAssertEqual(redacted.redactionCount, 1)

        XCTAssertFalse(LinuxPanel.insertPastedText(
            redacted.text,
            into: view,
            replacing: target,
            threadID: threadID,
            attachmentIDs: [attachmentID]
        ))
        XCTAssertEqual(GTK.textState(of: view), newerState,
                       "the newer selection must survive a stale reply")

        XCTAssertFalse(LinuxPanel.insertPastedText(
            redacted.text,
            into: view,
            replacing: target,
            threadID: UUID(),
            attachmentIDs: [attachmentID]
        ))
        XCTAssertEqual(GTK.textState(of: view), newerState,
                       "a reply must not cross into another thread")

        XCTAssertFalse(LinuxPanel.insertPastedText(
            redacted.text,
            into: view,
            replacing: target,
            threadID: threadID,
            attachmentIDs: []
        ))
        XCTAssertEqual(GTK.textState(of: view), newerState,
                       "a reply must not attach to a changed draft")

        GTK.setText(view, "replacement draft")
        let replacementState = GTK.textState(of: view)
        XCTAssertFalse(LinuxPanel.insertPastedText(
            redacted.text,
            into: view,
            replacing: target,
            threadID: threadID,
            attachmentIDs: [attachmentID]
        ))
        XCTAssertEqual(GTK.textState(of: view), replacementState,
                       "a stale reply must not modify replacement draft text")

        let retry = LinuxPanel.PasteTarget(
            threadID: threadID,
            attachmentIDs: [attachmentID],
            textState: replacementState
        )
        XCTAssertTrue(LinuxPanel.insertPastedText(
            redacted.text,
            into: view,
            replacing: retry,
            threadID: threadID,
            attachmentIDs: [attachmentID]
        ))
        XCTAssertFalse(GTK.text(of: view).contains("syntheticvalue123456"))
        XCTAssertTrue(GTK.text(of: view).contains(SecretRedactor.placeholder))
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

        let state = GTK.textState(of: view)
        XCTAssertTrue(GTK.insertText(" after", into: view, ifUnchangedSince: state))

        XCTAssertEqual(GTK.text(of: view), "before after")
    }

    private func select(_ range: Range<Int>, in view: GTK.Widget) {
        let buffer = gtk_text_view_get_buffer(vv_text_view(view))
        var start = GtkTextIter()
        var end = GtkTextIter()
        gtk_text_buffer_get_iter_at_offset(buffer, &start, Int32(range.lowerBound))
        gtk_text_buffer_get_iter_at_offset(buffer, &end, Int32(range.upperBound))
        gtk_text_buffer_select_range(buffer, &start, &end)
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
