#if os(Linux)
import XCTest
@testable import VervellumKit

final class LinuxPanelTests: XCTestCase {

    /// The shared text-scale preference reaches the GTK thread through one CSS rule.
    func testHistorySummaryNamesFullAndFilteredResults() {
        XCTAssertEqual(LinuxHistoryView.historySummary(total: 0, matching: 0, query: ""),
                       "No saved threads yet. Ask something.")
        XCTAssertEqual(LinuxHistoryView.historySummary(total: 2, matching: 2, query: "   "),
                       "2 saved threads")
        XCTAssertEqual(LinuxHistoryView.historySummary(total: 1, matching: 1, query: ""),
                       "1 saved thread")
        XCTAssertEqual(LinuxHistoryView.historySummary(total: 2, matching: 1, query: "timeout"),
                       "1 of 2 threads")
        XCTAssertEqual(LinuxHistoryView.historySummary(total: 2, matching: 0, query: "timeout"),
                       "No threads match “timeout”.")
    }

    func testHistorySnapshotsChangeOnlyWhenARowWould() {
        var thread = ResearchThread()
        thread.turns = [ResearchTurn(question: "What changed?")]
        let before = LinuxHistoryView.historyRowSnapshots([thread])

        thread.updatedAt = thread.updatedAt.addingTimeInterval(0.2)
        XCTAssertEqual(LinuxHistoryView.historyRowSnapshots([thread]), before,
                       "a streaming save inside the same displayed age is not row-visible")

        thread.turns.append(ResearchTurn(question: "A follow-up"))
        XCTAssertNotEqual(LinuxHistoryView.historyRowSnapshots([thread]), before,
                          "a new turn changes the count the row draws")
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

    func testTheLevelSummarySeparatesItsTwoSentences() {
        for level in ResearchLevel.ordered {
            let text = LinuxPanel.levelSummaryText(level, settings: ProviderSettings())
            XCTAssertTrue(text.hasPrefix(level.summary + ". " + "Up to")
                          || text.contains(". One model call."), text)
            XCTAssertFalse(text.contains(" against it Up to "), text)
        }
    }

    func testIconOnlyRemoveActionsNameTheirTarget() {
        XCTAssertEqual(LinuxPanel.historyDeletionLabel(for: "What changed?"),
                       "Delete thread: What changed?")
        XCTAssertEqual(LinuxPanel.historyDeletionLabel(for: "  First\nsecond  "),
                       "Delete thread: First second")
        XCTAssertEqual(LinuxPanel.historyDeletionLabel(for: " \n "), "Delete thread")
        XCTAssertEqual(LinuxPanel.queuedQuestionRemovalLabel(for: "First line\nsecond   line"),
                       "Remove queued question: First line second line")
        XCTAssertEqual(LinuxPanel.queuedQuestionRemovalLabel(for: " \n "),
                       "Remove queued question")
        XCTAssertEqual(LinuxPanel.attachmentRemovalLabel(for: "report.pdf"),
                       "Remove report.pdf attachment")
    }

    func testQueueRemovalNameSignalsWhenItsTextWasClipped() {
        let long = String(repeating: "a", count: 100)
        XCTAssertEqual(LinuxPanel.queuedQuestionRemovalLabel(for: long),
                       "Remove queued question: " + long.prefix(89) + "…")
        XCTAssertEqual(LinuxPanel.attachmentRemovalLabel(for: "  "), "Remove attachment")
    }

    func testRetryControlTracksRunningState() {
        XCTAssertEqual(LinuxPanel.retryControlState(isRunning: false),
                       LinuxPanel.RetryControlState(sensitive: true,
                                                    tooltip: "Ask this question again"))
        let busy = LinuxPanel.retryControlState(isRunning: true)
        XCTAssertFalse(busy.sensitive)
        XCTAssertTrue(busy.tooltip.contains("current question"))
    }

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

    func testSettingsNoticeDistinguishesReloadFromRestart() {
        let message = LinuxPanel.settingsNotice(settingsFile: "~/custom/settings.json")
        XCTAssertTrue(message.contains("~/custom/settings.json"))
        XCTAssertTrue(message.contains("next question"))
        XCTAssertTrue(message.contains("Restart"))
        XCTAssertTrue(message.contains("text size"))
        XCTAssertTrue(message.contains("thread limit"))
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
                                             redactText: true), .text,
                       "a missing offer must never fall back to unredacted GTK insertion")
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

    func testRemovingAQueuedQuestionMovesFocusToItsReplacement() {
        XCTAssertEqual(LinuxPanel.queueFocusIndex(removedIndex: 0, remainingCount: 2), 0)
        XCTAssertEqual(LinuxPanel.queueFocusIndex(removedIndex: 1, remainingCount: 2), 1)
        XCTAssertEqual(LinuxPanel.queueFocusIndex(removedIndex: 2, remainingCount: 2), 1)
    }

    func testRemovingTheOnlyQueuedQuestionReturnsFocusToTheComposer() {
        XCTAssertNil(LinuxPanel.queueFocusIndex(removedIndex: 0, remainingCount: 0))
    }

    func testQueueReconciliationPrunesOnlyRemovedIDs() {
        let kept = UUID()
        let removed = UUID()
        XCTAssertEqual(LinuxPanel.staleQueueIDs(cached: [kept, removed], queued: [kept]), [removed])
        XCTAssertTrue(LinuxPanel.staleQueueIDs(cached: [kept], queued: [kept]).isEmpty)
        XCTAssertEqual(LinuxPanel.staleQueueIDs(cached: [kept], queued: []), [kept])
    }
}
#endif
