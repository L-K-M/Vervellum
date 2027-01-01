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

    func testDeletionConfirmationNamesAttachmentsAndRunningWork() {
        var first = ResearchTurn(question: "Research topic")
        first.attachments = [
            Attachment(kind: .image, name: "one.png", mediaType: "image/png", byteCount: 1),
            Attachment(kind: .text, name: "two.txt", mediaType: "text/plain", byteCount: 1),
        ]
        var thread = ResearchThread()
        thread.turns = [first]

        let copy = LinuxPanel.deletionConfirmation(for: thread, isRunning: true, queuedCount: 2)
        XCTAssertEqual(copy.primary, "Delete this thread?")
        XCTAssertTrue(copy.secondary.contains("2 stored attachments"))
        XCTAssertTrue(copy.secondary.contains("2 queued questions"))

        thread.turns = []
        let idle = LinuxPanel.deletionConfirmation(for: thread, isRunning: false, queuedCount: 0)
        XCTAssertFalse(idle.secondary.contains("attachment"))
        XCTAssertFalse(idle.secondary.contains("running turn"))
    }

    func testDeletionKeepsAttachmentsReferencedBySurvivingThreads() {
        let shared = UUID(), removedOnly = UUID(), survivingOnly = UUID()
        func turn(_ ids: [UUID]) -> ResearchTurn {
            var turn = ResearchTurn(question: "Question")
            turn.attachments = ids.map {
                Attachment(id: $0, kind: .image, name: "image.png",
                           mediaType: "image/png", byteCount: 1)
            }
            return turn
        }
        var removed = ResearchThread(), surviving = ResearchThread()
        removed.turns = [turn([shared, removedOnly])]
        surviving.turns = [turn([shared, survivingOnly])]

        XCTAssertEqual(LinuxPanel.unreferencedAttachmentIDs(removed: removed,
                                                            surviving: [surviving]), [removedOnly])
    }

    func testAttachmentCleanupWaitsForPrimaryAndBackup() {
        XCTAssertTrue(LinuxPanel.deletionWasSaved(readOnly: false, readFailure: nil,
                                                  eraseFailure: nil, libraryIsTrustworthy: true,
                                                  saveFailure: nil, backupFailure: nil))
        XCTAssertFalse(LinuxPanel.deletionWasSaved(readOnly: true, readFailure: nil,
                                                   eraseFailure: nil, libraryIsTrustworthy: true,
                                                   saveFailure: nil, backupFailure: nil))
        XCTAssertFalse(LinuxPanel.deletionWasSaved(readOnly: false, readFailure: "read",
                                                   eraseFailure: nil, libraryIsTrustworthy: true,
                                                   saveFailure: nil, backupFailure: nil))
        XCTAssertFalse(LinuxPanel.deletionWasSaved(readOnly: false, readFailure: nil,
                                                   eraseFailure: nil, libraryIsTrustworthy: true,
                                                   saveFailure: nil, backupFailure: "backup"))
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
}
#endif
