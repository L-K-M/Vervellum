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

    func testPreparedPasteUsesTheSharedRedactorOnlyWhenEnabled() {
        let secret = "API_KEY=syntheticvalue123456"
        let redacted = LinuxPanel.preparedPaste(secret, redact: true)
        XCTAssertEqual(redacted.redactionCount, 1)
        XCTAssertFalse(redacted.text.contains("syntheticvalue123456"))
        XCTAssertTrue(redacted.text.contains(SecretRedactor.placeholder))

        let plain = LinuxPanel.preparedPaste(secret, redact: false)
        XCTAssertEqual(plain.redactionCount, 0)
        XCTAssertEqual(plain.text, secret)

        let prose = "Why does the tide rise?"
        XCTAssertEqual(LinuxPanel.preparedPaste(prose, redact: true),
                       SecretRedactor.Result(text: prose, redactionCount: 0))
    }

    /// A delayed clipboard reply belongs to the thread, attachment row, and focused
    /// composer that existed when Ctrl-V was pressed. Every payload type, including a
    /// failed read that would otherwise produce a notice, stops at that guard.
    func testDelayedPasteCompletionRequiresTheOriginalDestination() {
        let threadID = UUID()
        let attachmentID = UUID()
        let state = GTK.TextState(text: "synthetic draft", selectionStart: 0,
                                  selectionEnd: 0, cursor: 15)
        let target = LinuxPanel.PasteTarget(
            threadID: threadID,
            attachmentIDs: [attachmentID],
            textState: state
        )
        let text = GTK.Dropped.text("API_KEY=syntheticvalue123456")
        let files = GTK.Dropped.files(["/tmp/synthetic-evidence.txt"])
        let image = GTK.Dropped.image(Data([0x89, 0x50, 0x4E, 0x47]))
        let replies: [GTK.Dropped?] = [text, files, image, nil]

        for reply in replies {
            XCTAssertNil(LinuxPanel.pasteCompletion(
                reply,
                redactSecrets: true,
                target: target,
                threadID: UUID(),
                attachmentIDs: [attachmentID],
                composerFocused: true
            ), "a reply must not cross into another thread")
            XCTAssertNil(LinuxPanel.pasteCompletion(
                reply,
                redactSecrets: true,
                target: target,
                threadID: threadID,
                attachmentIDs: [],
                composerFocused: true
            ), "a reply must not attach to a changed draft")
            XCTAssertNil(LinuxPanel.pasteCompletion(
                reply,
                redactSecrets: true,
                target: target,
                threadID: threadID,
                attachmentIDs: [attachmentID, UUID()],
                composerFocused: true
            ), "a reply must not attach to an expanded attachment list")
            XCTAssertNil(LinuxPanel.pasteCompletion(
                reply,
                redactSecrets: true,
                target: target,
                threadID: threadID,
                attachmentIDs: [attachmentID],
                composerFocused: false
            ), "a reply must not paste in the background or reclaim focus")
        }

        XCTAssertEqual(LinuxPanel.pasteCompletion(
            text,
            redactSecrets: true,
            target: target,
            threadID: threadID,
            attachmentIDs: [attachmentID],
            composerFocused: true
        ), .text("API_KEY=syntheticvalue123456", redactSecrets: true))
        XCTAssertEqual(LinuxPanel.pasteCompletion(
            text,
            redactSecrets: false,
            target: target,
            threadID: threadID,
            attachmentIDs: [attachmentID],
            composerFocused: true
        ), .text("API_KEY=syntheticvalue123456", redactSecrets: false))
        XCTAssertEqual(LinuxPanel.pasteCompletion(
            files,
            redactSecrets: true,
            target: target,
            threadID: threadID,
            attachmentIDs: [attachmentID],
            composerFocused: true
        ), .attachment(files))
        XCTAssertEqual(LinuxPanel.pasteCompletion(
            image,
            redactSecrets: true,
            target: target,
            threadID: threadID,
            attachmentIDs: [attachmentID],
            composerFocused: true
        ), .attachment(image))
        XCTAssertEqual(LinuxPanel.pasteCompletion(
            nil,
            redactSecrets: true,
            target: target,
            threadID: threadID,
            attachmentIDs: [attachmentID],
            composerFocused: true
        ), .unreadable)
    }
}
#endif
