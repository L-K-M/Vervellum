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

    func testHistoryProjectionIgnoresStreamingAnswerGrowth() {
        let now = Date(timeIntervalSince1970: 1_700_000_300)
        var thread = ResearchThread()
        var turn = ResearchTurn(question: "What changed?")
        turn.answer = "Short."
        thread.turns = [turn]
        thread.updatedAt = now.addingTimeInterval(-30)
        let rows = LinuxPanel.historyRows([thread], now: now)

        XCTAssertTrue(LinuxPanel.historyMatches([thread], rows: rows))
        XCTAssertEqual(rows.first?.relativeAge, "just now")

        var streaming = thread
        streaming.turns[0].answer = "A much longer streamed answer."
        streaming.updatedAt = now.addingTimeInterval(-2)
        XCTAssertTrue(LinuxPanel.historyMatches([streaming], rows: rows),
                      "answer growth must not rebuild history widgets")
    }

    func testHistoryProjectionDetectsNewTurnsOrderAndTitle() {
        let now = Date(timeIntervalSince1970: 1_700_000_300)
        var first = ResearchThread()
        first.turns = [ResearchTurn(question: "First question")]
        first.updatedAt = now.addingTimeInterval(-300)
        var second = ResearchThread()
        second.turns = [ResearchTurn(question: "Second question")]
        second.updatedAt = now.addingTimeInterval(-10)
        let rows = LinuxPanel.historyRows([second, first], now: now)

        XCTAssertEqual(rows.map(\.relativeAge), ["just now", "5m ago"])
        XCTAssertTrue(LinuxPanel.historyMatches([second, first], rows: rows))
        XCTAssertFalse(LinuxPanel.historyMatches([first, second], rows: rows))

        var addedTurn = second
        addedTurn.turns.append(ResearchTurn(question: "Follow-up"))
        XCTAssertFalse(LinuxPanel.historyMatches([addedTurn, first], rows: rows))

        var renamed = second
        renamed.turns[0].question = "A different opening question"
        XCTAssertFalse(LinuxPanel.historyMatches([renamed, first], rows: rows))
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
