#if os(Linux)
import XCTest
@testable import VervellumKit

final class LinuxPanelTests: XCTestCase {

    /// The shared text-scale preference reaches the GTK thread through one CSS rule.
    func testTheStylesheetScalesTheThread() {
        XCTAssertTrue(LinuxPanel.stylesheet(textScale: 1.0).contains(".thread { font-size: 1.00em; }"))
        XCTAssertTrue(LinuxPanel.stylesheet(textScale: 1.25).contains(".thread { font-size: 1.25em; }"))
        // The rest of the sheet survives the scaling rule.
        XCTAssertTrue(LinuxPanel.stylesheet(textScale: 1.0).contains(".composer {"))
    }

    /// `/copy` copies the last real question's transcript, never the notice a
    /// previous command printed — a notice turn has no question.
    func testCopyTakesTheLastRealAnswerNotAPanelNotice() {
        var answered = ResearchTurn(question: "What is the state?")
        answered.stage = .complete
        answered.answer = "Settled [1]."
        var notice = ResearchTurn(question: "")
        notice.stage = .complete
        notice.answer = "Copied the answer."
        var thread = ResearchThread()
        thread.turns = [answered, notice]

        XCTAssertEqual(LinuxPanel.turnToCopy(in: thread)?.answer, "Settled [1].")
        XCTAssertNil(LinuxPanel.turnToCopy(in: ResearchThread()))
    }

    func testSuggestionsOfferWhatTheHelpTeaches() {
        XCTAssertEqual(LinuxPanel.suggestions(for: "/mo").map(\.name), ["model"])
        XCTAssertFalse(LinuxPanel.suggestions(for: "/").map(\.name).contains("settings"))
        XCTAssertTrue(LinuxPanel.suggestions(for: "/model fast").isEmpty, "an argument closes the list")
        XCTAssertTrue(LinuxPanel.suggestions(for: "what is /model").isEmpty)
    }

    /// A stopped turn that searched nothing and wrote no reading still draws its
    /// trail, because the trail is where "Stopped" is said; its partial paragraph
    /// otherwise reads as a complete answer that ended mid-sentence.
    func testAStoppedTurnAlwaysShowsItsTrail() {
        var stopped = ResearchTurn(question: "Stopped early")
        stopped.stage = .cancelled
        stopped.answer = "The Schmidt Pain Index was developed by"
        XCTAssertTrue(LinuxPanel.showsTrail(for: stopped, preference: true))

        var finished = ResearchTurn(question: "Answered directly")
        finished.stage = .complete
        finished.answer = "No search was needed."
        XCTAssertFalse(LinuxPanel.showsTrail(for: finished, preference: true),
                       "a finished turn with nothing to say says nothing")
        XCTAssertFalse(LinuxPanel.showsTrail(for: stopped, preference: false),
                       "the preference is honoured for every stage")
    }

    func testPasteInterceptionUsesTheLayoutNeutralShortcutMatch() {
        XCTAssertTrue(GTK.shouldInterceptPaste(shortcutMatches: true,
                                               controlPressed: true,
                                               shiftPressed: false))
        XCTAssertFalse(GTK.shouldInterceptPaste(shortcutMatches: false,
                                                controlPressed: true,
                                                shiftPressed: false))
        XCTAssertFalse(GTK.shouldInterceptPaste(shortcutMatches: true,
                                                controlPressed: true,
                                                shiftPressed: true))
    }

    /// The in-place repaint admits exactly one shape of change — the same answer plus
    /// more of it — because everything else rebuilds a widget rather than retitling
    /// one. Pinned so a field added to the turn later cannot quietly widen it.
    func testAnswerGrowthIsTheOnlyInPlaceChange() {
        var old = ResearchTurn(question: "What is the state?")
        old.stage = .answering
        old.answer = "First "
        var live = old
        live.answer = "First part [1]."
        XCTAssertTrue(LinuxPanel.isAnswerGrowth(old, live))

        var staged = old
        staged.stage = .assessing
        staged.answer = "First part [1]."
        XCTAssertFalse(LinuxPanel.isAnswerGrowth(old, staged), "a stage move rebuilds")

        var rewritten = old
        rewritten.answer = "Rewritten from scratch."
        XCTAssertFalse(LinuxPanel.isAnswerGrowth(old, rewritten), "a rewrite is not growth")

        var empty = old
        empty.answer = ""
        XCTAssertFalse(LinuxPanel.isAnswerGrowth(empty, live), "the caret step rebuilds")

        var sourced = live
        sourced.sources = [Source(number: 1, url: "https://a.example/1", title: "A", snippet: "")]
        XCTAssertFalse(LinuxPanel.isAnswerGrowth(old, sourced), "a landing source rebuilds")

        // A render with nothing changed (the run ending, a panel-only toggle) must not
        // take the in-place path, which would leave the status line and button stale.
        XCTAssertFalse(LinuxPanel.isAnswerGrowth(live, live), "an unchanged turn rebuilds")
    }

    func testStorageWarningsStayAbsentWhenTheArchiveIsHealthy() {
        XCTAssertNil(LinuxPanel.storageWarningMarkup(isReadOnly: false, readFailure: nil,
                                                     eraseFailure: nil, saveFailure: nil,
                                                     backupFailure: nil))
        XCTAssertFalse(LinuxPanel.storageWarningCanRetry(eraseFailure: nil, saveFailure: nil,
                                                         backupFailure: nil))
    }

    func testStorageWarningsNameEveryFailedOperation() {
        let markup = LinuxPanel.storageWarningMarkup(
            isReadOnly: false, readFailure: "Could not read threads.json.",
            eraseFailure: "Could not delete threads.json.",
            saveFailure: "Could not save threads.json.",
            backupFailure: "Could not keep a backup.")
        XCTAssertTrue(markup?.contains("Could not read") == true)
        XCTAssertTrue(markup?.contains("Could not delete") == true)
        XCTAssertTrue(markup?.contains("Could not save") == true)
        XCTAssertTrue(markup?.contains("Could not keep a backup") == true)
        XCTAssertTrue(LinuxPanel.storageWarningCanRetry(eraseFailure: "erase",
                                                        saveFailure: "save", backupFailure: nil))
    }

    func testReadOnlyHistoryExplainsWhyThereIsNoRetry() {
        let markup = LinuxPanel.storageWarningMarkup(isReadOnly: true, readFailure: nil,
                                                     eraseFailure: nil, saveFailure: nil,
                                                     backupFailure: nil)
        XCTAssertTrue(markup?.contains("read-only") == true)
        XCTAssertTrue(markup?.contains("newer Vervellum version") == true)
        XCTAssertFalse(LinuxPanel.storageWarningCanRetry(eraseFailure: nil, saveFailure: nil,
                                                         backupFailure: nil))
    }

    func testStorageFailureTextIsEscapedForMarkup() {
        let markup = LinuxPanel.storageWarningMarkup(isReadOnly: false,
            readFailure: "Could not read <threads> & backup.", eraseFailure: nil,
            saveFailure: nil, backupFailure: nil)
        XCTAssertTrue(markup?.contains("&lt;threads&gt; &amp; backup") == true)
        XCTAssertFalse(markup?.contains("<threads>") == true)
    }

    func testTheQueueSafeStorageSnapshotIncludesReadFailures() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("VervellumStorageTest-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("threads.json")
        try Data("{broken".utf8).write(to: file)
        let archive = ThreadArchive(fileURL: file)
        let failures = archive.storageFailureSnapshot()
        XCTAssertNotNil(failures.read)
        XCTAssertEqual(failures.read, archive.readFailure)
        XCTAssertNil(failures.erase)
        XCTAssertNil(failures.save)
        XCTAssertNil(failures.backup)
    }

    func testSuggestedFollowupNeverReplacesATypedDraft() {
        XCTAssertEqual(LinuxPanel.followupAction(typedDraft: "draft", hasAttachments: false),
                       .keepDraft)
        XCTAssertEqual(LinuxPanel.followupAction(typedDraft: " draft\n", hasAttachments: true),
                       .keepDraft)
        XCTAssertEqual(LinuxPanel.followupAction(typedDraft: "  \n\t ", hasAttachments: true),
                       .loadWithAttachments)
        XCTAssertEqual(LinuxPanel.followupAction(typedDraft: "", hasAttachments: false),
                       .ask)
        XCTAssertEqual(LinuxPanel.followupAction(typedDraft: "  \n", hasAttachments: false),
                       .ask)
    }
}
#endif
