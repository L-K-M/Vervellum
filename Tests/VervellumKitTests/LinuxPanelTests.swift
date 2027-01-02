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

    func testRedactionNoticeCountsWhatWasRemoved() {
        XCTAssertEqual(LinuxPanel.redactionNotice(count: 1),
                       "1 credential-shaped value removed from the text.")
        XCTAssertEqual(LinuxPanel.redactionNotice(count: 2),
                       "2 credential-shaped values removed from the text.")
    }

    /// Two drafts can have exactly the same text and caret — above all two empty ones —
    /// so a delayed clipboard answer must also belong to the thread that asked for it.
    func testDelayedPasteRequiresTheOriginalThread() {
        let first = UUID()
        XCTAssertTrue(LinuxPanel.delayedPasteApplies(expectedThread: first, currentThread: first))
        XCTAssertFalse(LinuxPanel.delayedPasteApplies(expectedThread: first, currentThread: UUID()))
    }

    /// An attachment paste has no caret snapshot to protect it, but it still belongs
    /// to one conversation and one generation of its attachment row. A thread switch
    /// or an edit before the clipboard answers makes the payload — and even its
    /// failure notice — stale.
    func testDelayedAttachmentPasteRequiresItsOriginalTarget() {
        let first = UUID()
        XCTAssertTrue(LinuxPanel.delayedAttachmentPasteApplies(
            expectedThread: first, currentThread: first,
            expectedRevision: 7, currentRevision: 7))
        XCTAssertFalse(LinuxPanel.delayedAttachmentPasteApplies(
            expectedThread: first, currentThread: UUID(),
            expectedRevision: 7, currentRevision: 7),
            "another conversation is never the paste's target")
        XCTAssertFalse(LinuxPanel.delayedAttachmentPasteApplies(
            expectedThread: first, currentThread: first,
            expectedRevision: 7, currentRevision: 8),
            "an attachment-row edit makes the delayed paste stale")
    }

    /// Files beat their text serialization, words beat an accompanying picture so the
    /// redactor can scan them, and turning redaction off leaves a text paste to GTK.
    func testPasteRouteKeepsFilesAndTextAheadOfImages() {
        XCTAssertEqual(LinuxPanel.pasteRoute(files: true, text: true, image: false,
                                             redactText: true), .attachment,
                       "a copied file must not paste as file:/// text")
        XCTAssertEqual(LinuxPanel.pasteRoute(files: false, text: true, image: true,
                                             redactText: true), .text,
                       "words copied with a page's picture are still words")
        XCTAssertEqual(LinuxPanel.pasteRoute(files: false, text: true, image: true,
                                             redactText: false), .none,
                       "the redaction preference's off state leaves text paste native")
        XCTAssertEqual(LinuxPanel.pasteRoute(files: false, text: false, image: true,
                                             redactText: false), .attachment,
                       "attachments are independent of text redaction")
        XCTAssertEqual(LinuxPanel.pasteRoute(files: false, text: false, image: false,
                                             redactText: true), .none)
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
