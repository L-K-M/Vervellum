#if os(Linux)
import Foundation
import CGtk
import Dispatch

/// The Linux research window.
///
/// ## What this is not
///
/// It is not the macOS panel. On GNOME Wayland — Ubuntu's default — a client cannot
/// position its own window, cannot keep it above other windows, and has no layer-shell
/// protocol to fall back on; `gtk_window_move`, `set_position` and `set_keep_above` do
/// not exist in GTK4 at all. So this is an ordinary window that the compositor places,
/// summoned and dismissed by a desktop shortcut. Pretending otherwise would mean
/// shipping an X11-only escape hatch on a backend GTK has already deprecated.
///
/// What *is* the same is everything behind it: the same `ResearchRunner`, the same
/// prompts, the same citation rules, the same verdict table, the same thread archive.
/// The window is a renderer.
///
/// Rendering rebuilds the thread box from scratch on each change rather than diffing.
/// A research thread is a handful of turns, GTK label construction is cheap at that
/// scale, and the alternative is a widget-reuse cache whose bugs would be invisible
/// until an answer rendered stale text.
final class LinuxPanel {

    private let environment: LinuxEnvironment
    private let window: GTK.Widget
    private let threadBox: GTK.Widget
    private let threadScroller: GTK.Widget
    /// Storage failures sit outside the transcript: they describe the archive, not the
    /// research, and must never become context sent to the model on the next turn.
    private let storageBox: GTK.Widget
    /// Keeps a growing answer in view while the reader is at its end.
    private let follower: ScrollFollower
    private let composer: GTK.Widget
    private let sendButton: GTK.Widget
    private let statusLabel: GTK.Widget
    /// One row per attached file, above the composer. Rebuilt rather than diffed, like
    /// the thread: there are at most four of them.
    private let attachmentBox: GTK.Widget
    /// One chip per question waiting behind a running turn, above the composer.
    /// Rebuilt rather than diffed, for the same reason as the attachment row: there
    /// are at most `ResearchSession.maxQueued` of them, and none of them is focusable
    /// from the reader's point of view except its remove button, which is activated
    /// from outside itself.
    private let queueBox: GTK.Widget
    /// The commands that match a `/` being typed, directly above the composer.
    private let suggestionBox = GTK.verticalBox()
    private lazy var suggestionScroller = GTK.scrolled(suggestionBox, maxHeight: 152)
    private var historyButton: GTK.Widget?
    /// Reuse the controls while typing or moving among the same matches.
    private var suggestionRows: [(entry: ComposerCommand.Entry, button: GTK.Widget)] = []
    /// The suggestion the arrow keys chose, or nil while none has been.
    private var chosenSuggestion: Int?
    /// Whether Escape closed the list. Typing opens it again.
    private var suggestionsDismissed = false
    /// The paste-redaction count, above the composer while the words it belongs to
    /// are still there. Hidden when there is nothing to say: an always-visible empty
    /// label still takes vertical space in GTK.
    private let redactionLabel: GTK.Widget
    /// Stable queue rows keep the focused Remove button alive when membership
    /// changes. Rebuilding these rows loses keyboard focus on every removal.
    private var queueRows: [UUID: (row: GTK.Widget, label: GTK.Widget, button: GTK.Widget)] = [:]
    private var queueLimitLabel: GTK.Widget?
    /// The row the four level buttons live in.
    private let levelBox: GTK.Widget
    /// The buttons themselves, in ladder order, built once and then pressed in
    /// place. See `markSelectedLevel` for why they are not rebuilt.
    private var levelButtons: [(level: ResearchLevel, button: GTK.Widget)] = []
    /// What the selected level does and what it may spend, under the buttons.
    ///
    /// Keep the cost visible for keyboard users without requiring a hover.
    private let levelSummary: GTK.Widget

    /// Every open thread's session, keyed by thread id. `/clear` detaches the current
    /// one rather than cancelling its run: the session keeps working in the map —
    /// and keeps persisting its thread — while the new one is on screen. The macOS
    /// `ResearchEngine` holds the same map; there is no `/history` here yet, so a
    /// detached session can only be revisited through a restart, but its run still
    /// completes and is stored.
    private var sessions: [UUID: ResearchSession] = [:]
    /// The thread on screen. A `lazy var` because building the first session needs
    /// `environment`, which `init` itself is what sets — the property is forced at the
    /// end of `init`, once everything it reads exists.
    private lazy var active: ResearchSession = makeSession(thread: ResearchThread())
    /// What is attached to the question being typed, bytes and all.
    ///
    /// Held here rather than written as it arrives: a question still being typed has no
    /// turn to refer to it, and the store is swept by reachability — see
    /// `PendingAttachment`. `ask` writes them at the moment a turn exists.
    private var pendingAttachments: [PendingAttachment] = []
    /// A generation count shared by text and attachment paste requests. The
    /// clipboard answers asynchronously, and an exact list snapshot cannot be the
    /// guard: two image pastes started back-to-back would otherwise invalidate each
    /// other when the first one landed. This advances only when the user or the
    /// session edits that state or the composer loses focus, so simultaneous
    /// pastes can land in order while a removal, submit, clear, or drop makes the
    /// rest stale.
    private var pasteTargetRevision = 0
    /// Set when a turn is appended, so the next render scrolls to it even if the reader
    /// had scrolled up: a question just asked is always the thing to look at.
    private var scrollToNewest = false
    /// Whether an input method is holding text in the composer that is not committed yet.
    private var isComposing = false
    private var draftRevision = 0
    /// Avoid repeating the same malformed-settings notice for every question.
    private var settingsReloadFailed = false
    /// The semantic markup palette resolved for the current GTK appearance.
    private var palette = PangoMarkup.Palette.light
    /// What the thread area says while there is no thread, and what a failure
    /// shown before the panel is configured says under it. Gathered once and
    /// kept until something it reads changes: the readiness check asks the
    /// secret store, which is a `secret-tool` process and, on a locked keyring,
    /// a prompt, and an empty-state redraw must not launch it again and again.
    private var cachedEmptyState: EmptyState? {
        didSet { if cachedEmptyState == nil { readinessID = nil } }
    }
    private var readinessID: UUID?

    /// The facts behind the empty thread area, gathered so the secret store is
    /// asked once rather than per redraw.
    struct EmptyState {
        /// Why a question cannot be answered yet, in the shared readiness check's
        /// words. Empty once the panel is configured.
        var problems: [String]
        var settingsPath: String
        var keysBackend: String
        /// Whether a summon shortcut is known to be bound.
        var shortcutInstalled: Bool
        /// Whether this install can bind one itself.
        var canInstallShortcut: Bool
        var introduction: String
        var keys: String
    }

    /// Whether a status-line ticker chain is already scheduled. Each tick re-arms
    /// itself, so starting a second chain — a queued question beginning its run
    /// inside the old chain's one-second window — would repaint twice a second, then
    /// three times, for as long as runs keep following each other.
    private var isStatusTickerArmed = false
    /// The answer view of each rendered turn, so streaming growth can repaint its last block
    /// instead of the whole thread. Cleared on every full rebuild: the widgets die with it
    /// (`gtk_box_remove` drops the last reference), and a stored view would point at them.
    private var answerViews: [UUID: AnswerView] = [:]
    /// What the last render drew. The diff against the next snapshot decides between
    /// the in-place answer update and a full rebuild.
    private var lastRenderedTurns: [ResearchTurn] = []

    /// Turns whose first draft is open. The window rebuilds from scratch, so this
    /// cannot live on the widget.
    private var expandedDrafts: Set<UUID> = []
    /// Turns whose uncited sources are listed too, kept here for the same reason.
    private var expandedTrails: Set<UUID> = []
    private var expandedSources: Set<UUID> = []
    /// Whether the thread area is showing the history list rather than the thread.
    /// Left by Escape, by opening a thread, or by asking a question.
    private var showsHistory = false
    private var historyVisible = false
    private lazy var history = LinuxHistoryView(
        archive: environment.archive,
        onOpen: { [weak self] in self?.openThread($0) },
        onDelete: { [weak self] in self?.confirmDeleteThread(id: $0) },
        onDeleteAll: { [weak self] in self?.confirmDeleteAll() },
        onBack: { [weak self] in self?.toggleHistory() })

    init(application: UnsafeMutablePointer<GtkApplication>,
         environment: LinuxEnvironment = .shared) {
        self.environment = environment

        window = gtk_application_window_new(application)!
        GTK.hideOnClose(window)
        gtk_window_set_title(vv_window(window), "Vervellum")
        gtk_window_set_default_size(vv_window(window), 560, 680)

        let root = GTK.verticalBox(spacing: 0)
        threadBox = GTK.verticalBox(spacing: 18)
        storageBox = GTK.verticalBox(spacing: 6)
        composer = GTK.textView()
        statusLabel = GTK.interfaceLabel("")
        attachmentBox = GTK.verticalBox(spacing: 4)
        queueBox = GTK.verticalBox(spacing: 4)
        redactionLabel = GTK.markupLabel("")
        levelBox = GTK.flowBox(spacing: 4)
        levelSummary = GTK.interfaceLabel("")
        // Created without a handler: `wireComposer` attaches the real one once `self`
        // is fully initialised. Connecting a placeholder here and another later would
        // leave *both* attached, and the placeholder would still fire.
        sendButton = gtk_button_new_with_label("Ask")!

        threadScroller = GTK.scrolled(threadBox)
        follower = ScrollFollower(threadScroller, turns: threadBox)

        gtk_window_set_child(vv_window(window), root)
        gtk_window_set_titlebar(vv_window(window), header())
        GTK.margins(threadBox, 16)
        GTK.append(root, threadScroller)
        GTK.append(root, history.widget)
        gtk_widget_set_visible(history.widget, 0)
        environment.archive.onChange = { [weak self] in
            GTK.onMainLoop { [weak self] in
                guard let self, self.showsHistory else { return }
                self.history.refresh()
            }
        }
        GTK.margins(storageBox, 16)
        GTK.append(root, storageBox)
        GTK.append(root, footer())

        GTK.addStyle(threadBox, "thread")
        GTK.applyStylesheet(Self.stylesheet(textScale: environment.preferences.textScale))
        wireComposer()
        GTK.observeAppearanceChange { [weak self] in
            guard let self else { return }
            // Let GTK finish recomputing widget colors before asking the resolved
            // appearance again on the next main-loop turn.
            GTK.onMainLoop { [weak self] in
                guard let self else { return }
                // Force a full rebuild: the in-place streaming path updates one answer
                // label, while every finding, source and notice also carries a colour.
                self.lastRenderedTurns = []
                self.answerViews = [:]
                self.render()
            }
        }
        // Draws the (empty) attachment row once, which is what hides it: GTK4 shows a
        // widget by default, and an empty box still takes its spacing.
        renderAttachments()
        wireSuggestions()
        buildLevelSelector()
        // Forced here, once `init` is done and `environment` exists — see the
        // property for why it is lazy. Registering is what retains a session after
        // it is detached: the map is the only strong owner of one nobody can see.
        wireWindowKeys()
        sessions[active.id] = active
        environment.archive.onFailureChanged = { [weak self] in
            guard let self else { return }
            // Archive callbacks can originate on its private write queue. Storage
            // failures are read through the queue-safe accessor on the GTK thread.
            GTK.onMainLoop { self.renderStorageWarnings() }
        }
        renderStorageWarnings()
        render()
        // Register only after every stored property exists: the closure captures self.
        GTK.onCloseRequest(window) { [weak self] in self?.flush() }
    }

    // MARK: Presentation

    /// The shortcut's action. A second press hides the window rather than raising it
    /// again, which is what "toggle" has to mean for a summoned panel.
    ///
    /// "Up" means visible *and* active. On macOS the panel floats above everything,
    /// so visible means on top; here the compositor owns stacking, and a window that
    /// is visible but buried behind the editor the user clicked into is, to them, not
    /// up. Hiding it would make the shortcut appear to do nothing and cost a second
    /// press; presenting it is what the shortcut means.
    func toggle() {
        if gtk_widget_get_visible(window) != 0, gtk_window_is_active(vv_window(window)) != 0 {
            hide()
        } else {
            show()
        }
    }

    /// Publishes the newest streamed snapshots before writing the archive's pending
    /// snapshot. Every session is flushed because a detached run can be the one that
    /// changed most recently. Both operations belong on the GLib loop: session callbacks
    /// publish there, and their archive saves must be visible to the following flush.
    func flush() {
        for session in sessions.values { session.flushProgress() }
        environment.archive.flush()
    }

    private func hide() {
        flush()
        gtk_widget_set_visible(window, 0)
    }

    func show() {
        // The empty state depends on provider/readiness settings, not on visibility.
        // Those changes invalidate the cache at their source; probing the keyring again
        // on every summon would put synchronous subprocess work back on the hot path.
        if active.thread.turns.isEmpty, !showsHistory { render() }
        gtk_window_present(vv_window(window))
        if showsHistory { history.focusSearch() }
        else { gtk_widget_grab_focus(composer) }
    }

    func confirmShortcut() {
        appendNotice("Bound **\(ShortcutInstaller.displayAccelerator(ShortcutInstaller.defaultAccelerator))** "
                     + "to Vervellum. Press it anywhere to open or close this window.")
        show()
    }

    /// Answers "Set Up Keyboard Shortcut" where Vervellum cannot do it: in a Flatpak, and
    /// on every desktop but GNOME.
    func explainShortcut() {
        appendNotice("Vervellum could not set up a keyboard shortcut here. In your desktop's "
                     + "keyboard settings, add one that runs this command:\n\n"
                     + "`\(ShortcutInstaller.command)`")
        show()
    }

    // MARK: Chrome

    private func header() -> GTK.Widget {
        // The window's own title bar, which shows the window title and a close button that
        // hides the panel (`hideOnClose`). A row of our own repeated both underneath it.
        let bar = gtk_header_bar_new()!

        let history = GTK.button("History") { [weak self] in self?.toggleHistory() }
        historyButton = history
        gtk_widget_set_tooltip_text(history, "Show or leave History (Ctrl-H)")
        let new = GTK.button("New") { [weak self] in self?.newThread() }
        GTK.setAccessibleLabel("New thread", on: new)
        gtk_widget_set_tooltip_text(new, "New thread (Ctrl-N)")
        gtk_header_bar_pack_start(vv_header_bar(bar), new)
        gtk_header_bar_pack_end(vv_header_bar(bar), history)
        return bar
    }

    private func footer() -> GTK.Widget {
        let footer = GTK.verticalBox(spacing: 4)
        GTK.margins(footer, 10)

        GTK.addStyle(statusLabel, "status")
        GTK.append(footer, statusLabel)
        GTK.append(footer, queueBox)
        GTK.append(footer, attachmentBox)
        gtk_widget_set_visible(redactionLabel, 0)
        gtk_label_set_xalign(vv_label(redactionLabel), 0)
        GTK.append(footer, redactionLabel)
        GTK.append(footer, levelBox)
        GTK.addStyle(levelSummary, "status")
        GTK.append(footer, levelSummary)
        GTK.append(footer, suggestionScroller)

        let row = GTK.horizontalBox(spacing: 8)
        // The composer grows with its content and then scrolls. Those two scrolled-window
        // properties are the entire supported recipe; a manual size-allocate handler is
        // the usual wrong answer.
        let composerScroller = GTK.scrolled(composer, maxHeight: 140)
        gtk_widget_set_hexpand(composerScroller, 1)
        GTK.addStyle(composerScroller, "composer")
        GTK.append(row, composerScroller)
        GTK.addStyle(sendButton, "suggested-action")
        GTK.append(row, sendButton)
        GTK.append(footer, row)
        return footer
    }

    /// Builds the row of level buttons, once.
    ///
    /// The separators are where `ResearchLevel.beginsGroup` says the scale stops — see
    /// that type for why those two places and not others.
    private func buildLevelSelector() {
        var linked = GTK.horizontalBox(spacing: 0)
        for level in ResearchLevel.ordered {
            if level.beginsGroup || levelButtons.isEmpty {
                if !levelButtons.isEmpty { linked = GTK.horizontalBox(spacing: 0) }
                GTK.addStyle(linked, "linked")
                GTK.appendFlow(levelBox, linked)
            }
            let button = GTK.choice(level.displayName, in: levelButtons.first?.button) { [weak self] in
                guard let self, self.environment.preferences.researchLevel != level else { return }
                self.environment.preferences.researchLevel = level
                self.markSelectedLevel()
                // Readiness depends on the level, so the cached empty state is stale.
                self.cachedEmptyState = nil
                if self.active.thread.turns.isEmpty { self.render() }
            }
            GTK.addStyle(button, "level")
            gtk_widget_set_tooltip_text(button, level.summary)
            GTK.append(linked, button)
            levelButtons.append((level, button))
        }
        markSelectedLevel()
    }

    /// Marks which level the next question will be asked at, and says what it spends.
    ///
    /// The buttons are changed where they stand rather than rebuilt: this runs inside one of
    /// their own handlers, and rebuilding would destroy the widget the keyboard is on.
    ///
    /// GTK draws the chosen one as pressed in every theme and tells a screen reader so.
    private func markSelectedLevel() {
        let selected = environment.preferences.researchLevel
        for (level, button) in levelButtons {
            if level == selected { GTK.choose(button) }
        }
        let settings = environment.preferences.providerSettings
        GTK.setMarkup(levelSummary, GTK.escape(Self.levelSummaryText(selected, settings: settings)))
        GTK.setAccessibleLabel("Question", on: composer)
        GTK.setAccessibleDescription(Self.composerDescription(
            submitOnReturn: environment.preferences.submitOnReturn), on: composer)
    }

    private func wireComposer() {
        GTK.onSignal(UnsafeMutableRawPointer(sendButton), "clicked") { [weak self] in
            self?.submitOrStop()
        }
        // A file or an image dropped on the window is an attachment: on the composer,
        // and anywhere else in it too. A drag carrying only text never reaches here —
        // the target asks for files and images alone — so dragging a selection into
        // the field still inserts it.
        // A single capture target also covers the composer. Registering two
        // targets can send a refused drop to the parent a second time.
        GTK.onDrop(window) { [weak self] dropped in
            self?.receive(dropped) ?? false
        }
        // The text view's keybinding signal is the paste boundary, not Ctrl-V itself:
        // it also covers Shift-Insert, a context-menu paste and a programmatic emission,
        // and stopping it before the default handler is what prevents an unredacted
        // copy from racing the asynchronous read below.
        GTK.onPreeditChanged(composer) { [weak self] text in self?.isComposing = !text.isEmpty }
        GTK.onPasteTargetLost(composer, in: window) { [weak self] in
            self?.notePasteTargetEdited()
        }
        GTK.onPasteClipboard(composer) { [weak self] in
            guard let self else { return false }
            return self.interceptClipboardPaste()
        }
        GTK.observeKeys(composer) { [weak self] keyval, modifiers in
            guard let self else { return false }
            // This handler sees a key before the input method does. While one is composing,
            // Return accepts a candidate and Escape drops it. Taking either here sent the
            // question without the word being written, or cleared the draft around it.
            guard !self.isComposing else { return false }
            if modifiers & gtk_accelerator_get_default_mod_mask().rawValue == 0,
               self.handleSuggestionKey(keyval) { return true }
            guard GTK.isReturn(keyval) else { return false }
            // Shift- and Alt-Return always break a line, whichever way the
            // preference points — it governs a bare Return only. The toggle used to
            // invert both keys, which left "Return inserts a newline" mode with no
            // way to break a line at all. Control-Return always sends, the way
            // Command-Return does on macOS, so that mode still has a key that asks.
            // Checked in this order so Ctrl-Shift-Return breaks a line too, matching
            // Cmd-Shift-Return on the macOS side.
            if GTK.hasShift(modifiers) || GTK.hasAlt(modifiers) { return false }
            let submitting = GTK.hasControl(modifiers)
                || self.environment.preferences.submitOnReturn
            guard submitting else { return false }   // let the text view insert a newline
            // Return never stops a run. A follow-up typed while the answer streams
            // is queued by `ask`, the way the macOS composer is live during a run;
            // a full queue keeps the text rather than swallowing it. Only the Stop
            // button cancels.
            self.submit()
            return true
        }
    }

    /// Claims one paste-clipboard emission when the clipboard's offer makes it ours.
    ///
    /// The route has to be chosen synchronously: claiming the signal is what suppresses
    /// GTK's own paste, while the contents themselves are read asynchronously afterwards.
    /// If the clipboard changes underneath that read, the paste is refused rather than
    /// handed back to GTK. That is deliberately stricter for text: the signal is already
    /// stopped, and a native retry of it would insert the words without the redactor.
    private func interceptClipboardPaste() -> Bool {
        let redact = environment.preferences.redactSecrets
        switch Self.pasteRoute(files: GTK.clipboardHasFiles(composer),
                               text: GTK.clipboardHasText(composer),
                               image: GTK.clipboardHasTexture(composer),
                               redactText: redact) {
        case .attachment:
            let expectedThread = active.id
            let expectedRevision = pasteTargetRevision
            let started = GTK.readClipboard(composer) { [weak self] dropped in
                guard let self else { return }
                // The target check comes before even a failure notice: notices are
                // turns in the active conversation, so a delayed one would otherwise
                // be written into whichever thread happens to be on screen. A changed
                // attachment state is likewise a newer user action; the old paste is
                // dropped rather than reordered after it.
                guard Self.delayedAttachmentPasteApplies(
                    expectedThread: expectedThread,
                    currentThread: self.active.id,
                    expectedRevision: expectedRevision,
                    currentRevision: self.pasteTargetRevision)
                else { return }
                guard let dropped else {
                    // The paste was taken — the clipboard said it was holding a file
                    // or a picture — and then the read produced nothing: it changed
                    // under us, or what it held could not be encoded. Said out loud,
                    // because a paste that does nothing at all is the worst outcome.
                    self.appendNotice("The clipboard's contents could not be read. "
                                      + "Try copying it again.")
                    return
                }
                self.receive(dropped, countsAsTargetEdit: false)
            }
            if !started { appendNotice("The clipboard changed. Try copying again.") }
            return true
        case .text:
            let revision = draftRevision
            let targetRevision = pasteTargetRevision
            let expectedComposer = GTK.composerSnapshot(composer)
            let expectedThread = active.id
            GTK.readClipboardText(composer) { [weak self] pasted in
                guard let self else { return }
                // Identical drafts — two empty composers especially — make the buffer
                // snapshot insufficient on its own. A paste belongs to the thread whose
                // draft was showing when the keybinding fired; after a switch there is
                // no correct place even for its failure notice, so it is dropped.
                guard revision == self.draftRevision,
                      targetRevision == self.pasteTargetRevision,
                      Self.delayedPasteApplies(expectedThread: expectedThread, currentThread: self.active.id)
                else { return }
                guard let pasted else {
                    self.appendNotice("The clipboard's text could not be read. "
                                      + "Try copying it again.")
                    return
                }
                // Redact before insertion, not before sending: the reader has to be
                // able to see what will leave the machine and correct a false positive.
                let result = SecretRedactor.redact(pasted)
                guard GTK.insertTextIfUnchanged(self.composer, result.text,
                                                expected: expectedComposer)
                else {
                    self.appendNotice("The composer changed before the paste arrived, "
                                      + "so nothing was inserted.")
                    return
                }
                if result.didRedact { self.showRedactionNotice(count: result.redactionCount) }
            }
            return true
        case .none:
            return false
        }
    }

    /// Which half of the clipboard a paste intercepts. Kept pure because the precedence
    /// is a privacy boundary as well as a usability rule: text can be redacted only if
    /// the text route wins over an accompanying image, and a copied file must never be
    /// mistaken for its `file://` serialization.
    enum PasteRoute {
        case attachment
        case text
        case none
    }

    /// Thread identity is part of a delayed paste's target because the composer is one
    /// shared widget: unlike the buffer snapshot, it cannot be coincidentally equal in
    /// two empty or identical drafts. Kept pure so that boundary stays testable.
    static func delayedPasteApplies(expectedThread: UUID, currentThread: UUID) -> Bool {
        expectedThread == currentThread
    }

    /// The target of an attachment paste is both the conversation and the composer
    /// state its count was read against. The revision rather than the attachment
    /// array itself leaves consecutive clipboard pastes composable — see the property
    /// above — while still making edits between offer and answer invalidate it.
    static func delayedAttachmentPasteApplies(expectedThread: UUID, currentThread: UUID,
                                              expectedRevision: Int, currentRevision: Int) -> Bool {
        delayedPasteApplies(expectedThread: expectedThread, currentThread: currentThread)
            && expectedRevision == currentRevision
    }

    static func pasteRoute(files: Bool, text: Bool, image: Bool, redactText: Bool) -> PasteRoute {
        if files { return .attachment }
        if text { return redactText ? .text : .none }
        if image { return .attachment }
        // Unknown formats can become plain text before GTK handles the signal.
        // When redacting, claim the signal even if the read ultimately fails.
        return redactText ? .text : .none
    }

    // MARK: Actions

    private func newThread() {
        // Detached, not cancelled: a run in flight on the old session keeps going —
        // the map holds it, and its finished thread is still saved to the archive.
        showsHistory = false
        activate(makeSession(thread: ResearchThread()))
        clearComposerAndAttachments()
        gtk_widget_grab_focus(composer)
    }

    private func clearComposerAndAttachments() {
        GTK.setText(composer, "")
        notePasteTargetEdited()
        pendingAttachments = []
        clearRedactionNotice()
        renderAttachments()
    }

    /// The button: Ask while idle, Stop while a run is in flight.
    private func submitOrStop() {
        if active.isRunning {
            active.cancel()
            return
        }
        submit()
    }

    private func submit() {
        let draft = GTK.text(of: composer)
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            // A dropped file with nothing asked about it was a Return that did nothing
            // whatsoever — the chip sitting there being, as far as the reader could
            // tell, what broke the key. The macOS panel says the same sentence, from the
            // same constant.
            if !pendingAttachments.isEmpty { appendNotice(AttachmentIntake.questionlessMessage) }
            return
        }
        // A slash word still being typed is a command being chosen, not a question.
        // The macOS composer declines to send one — `isHalfTypedCommand` is the rule,
        // tested in Core — and this front end had no counterpart: Return on `/`, `/de`
        // or any partial word spent a request asking the model that word, while the
        // empty state advertised "/ for commands". The same sentence is used; it is
        // not shared only because the macOS copy lives in the SwiftUI view.
        guard !ComposerCommand.isHalfTypedCommand(text) else {
            appendNotice("Finish the command name")
            return
        }

        // The words are leaving the composer now, so the caution that belonged to
        // typing them has done its job — whatever happens next, it must not follow
        // the next draft.
        clearRedactionNotice()
        switch ComposerCommand.parse(text) {
        case .none:
            return
        case .newThread:
            newThread()
        case .showHelp:
            clearComposerAndAttachments()
            appendNotice(ComposerCommand.helpText(
                legend: .linux(settingsFile: LinuxPaths.display(LinuxPaths.settingsFile))))
        case .openSettings:
            clearComposerAndAttachments()
            appendNotice(Self.settingsNotice(settingsFile: LinuxPaths.display(LinuxPaths.settingsFile)))
        case .openHistory:
            clearComposerAndAttachments()
            showsHistory = true
            render()
        case .copyLastAnswer:
            clearComposerAndAttachments()
            // The same text macOS puts on the pasteboard: the last turn's plain-text
            // transcript, not a selection the reader has no practical way to make in
            // a GTK label.
            guard let last = Self.turnToCopy(in: active.thread) else {
                appendNotice("There is no answer to copy yet.")
                return
            }
            GTK.setClipboardText(composer, last.transcript)
            appendNotice("Copied the answer.")
        case .selectModel(let name):
            clearComposerAndAttachments()
            selectModel(named: name)
        case .ask(let question, let level):
            if let message = AttachmentIntake.submissionNotice(for: pendingAttachments) {
                appendNotice(message)
                return
            }
            reloadSettings()
            // A typed level is this question's alone; the selector keeps whatever it was
            // set to, and nil means "whatever it says" — resolved inside `ask`. See
            // `ComposerCommand.ask`.
            //
            // The flag goes up *before* the call, like the retry button's: `ask`
            // appends the turn and publishes synchronously, so the render that runs
            // inside it must already know to follow. Nothing that did not start a turn
            // switches it on.
            //
            // The composer is emptied *before* the call for the same synchronous reason,
            // and restored when the question was not taken. A full queue keeps the
            // text, exactly as on macOS: emptying the field for a question that was
            // refused is how you lose one, and the chip row below says what to do
            // about it.
            let followWasOn = scrollToNewest
            scrollToNewest = true
            // A question asked from the history view is the reader leaving it — the
            // thread they were reading stays in the archive unchanged.
            let wasShowingHistory = showsHistory
            showsHistory = false
            let attachments = takePendingAttachments()
            GTK.setText(composer, "")
            switch active.ask(question, mode: level, attachments: attachments) {
            case .started:
                break
            case .queued:
                scrollToNewest = followWasOn
            case .queueFull, .ignored:
                // Words and attachments both go back: the question was not taken, so
                // nothing about it may be lost on the way to saying so.
                // Parsing strips the level. Retrying "/direct /help" as "/help"
                // would run a local command instead of asking the question.
                GTK.setText(composer, draft)
                notePasteTargetEdited()
                pendingAttachments = attachments
                renderAttachments()
                scrollToNewest = followWasOn
                if wasShowingHistory {
                    showsHistory = true
                    render()
                }
            }
        }
    }

    /// `/model` — list the configured providers, or switch to one.
    ///
    /// The switch is persisted rather than held for this window: `CorePreferences` is
    /// the same object the next run reads its environment from, and a selection that
    /// lived only in the panel would be forgotten by `vervellum --ask`.
    private func selectModel(named name: String) {
        var settings = environment.preferences.providerSettings
        guard !name.isEmpty else {
            appendNotice(ComposerCommand.modelListing(settings))
            return
        }
        guard settings.selectModel(named: name) else {
            appendNotice(ComposerCommand.unknownModel(name, in: settings))
            return
        }
        environment.preferences.providerSettings = settings
        cachedEmptyState = nil
        appendNotice(ComposerCommand.modelListing(settings))
    }

    static func settingsNotice(settingsFile: String) -> String {
        "Settings live in `\(settingsFile)`. "
            + "Edit it and the next question reloads provider and behavior settings. "
            + "Restart Vervellum to apply a new text size or saved thread limit."
    }

    /// Applies a hand-edited Linux settings file without requiring a relaunch. Appearance
    /// that is compiled into the stylesheet still needs a restart, but provider and
    /// behavior settings must affect the very next question the user asks.
    private func reloadSettings() {
        let preferences = environment.preferences
        let providers = preferences.providerSettings
        let level = preferences.researchLevel
        let submit = preferences.submitOnReturn
        let installed = ShortcutInstaller.isInstalled(preferences)
        let reloaded = environment.reloadSettings()
        if preferences.providerSettings != providers || preferences.researchLevel != level
            || preferences.submitOnReturn != submit || ShortcutInstaller.isInstalled(preferences) != installed {
            cachedEmptyState = nil
            markSelectedLevel()
        }
        renderStorageWarnings()
        if !reloaded, !settingsReloadFailed {
            appendNotice("Settings could not be reloaded because the file is unreadable or "
                         + "is not valid JSON. The last valid settings are still in use.")
        }
        settingsReloadFailed = !reloaded
    }

    /// Builds a session over one thread and wires its callbacks to this window.
    ///
    /// The callbacks do two different jobs, which is why `onChange` is not simply
    /// "repaint": every session persists its own thread — a detached run is still
    /// writing the thread it will be reopened as — while only the session on screen
    /// is drawn.
    private func makeSession(thread: ResearchThread) -> ResearchSession {
        let session = ResearchSession(
            thread: thread,
            preferences: environment.preferences,
            secrets: environment.secrets,
            logSink: StandardErrorLog(),
            attachmentStore: environment.attachments,
            deliver: { GTK.onMainLoop($0) },
            after: { GTK.after($0, $1) })
        session.onChange = { [weak self] session in
            guard let self else { return }
            // Saved whether or not the session is on screen: the archive upserts by
            // thread id, so a detached run writes its own thread and no other.
            self.environment.archive.save(session.persistableThread)
            guard session === self.active else { return }
            self.render()
        }
        session.onRunningChange = { [weak self] session in
            guard let self else { return }
            if !session.isRunning {
                // The debounced save above is for mid-stream; a run that has settled —
                // completed, failed or stopped — is written through to disk now, so a
                // detached session's last word survives the window being closed.
                self.environment.archive.save(session.persistableThread)
                self.environment.archive.flush()
            }
            guard session === self.active else { return }
            // Between snapshots the window would not repaint at all — a thirty-second
            // fetch looks frozen. The ticker repaints the status line each second,
            // which is the clock macOS's trail runs on (`TimelineView`).
            if session.isRunning { self.startStatusTicker() }
            self.render()
        }
        // A stopped or failed run hands its queue back, so a Stop is not the one
        // gesture that destroys a typed question. Words and attachments both travel:
        // the bytes of a pasted screenshot exist nowhere else. Appended to whatever
        // is in the composer, not replacing it — a reader who typed half a new
        // question and then stopped the run meant to keep both.
        session.onQueueReturned = { [weak self] session, questions in
            guard let self, session === self.active, !questions.isEmpty else { return }
            let returned = questions.map(\.question).joined(separator: "\n\n")
            let typed = GTK.text(of: self.composer).trimmingCharacters(in: .whitespacesAndNewlines)
            GTK.setText(self.composer, typed.isEmpty ? returned : typed + "\n\n" + returned)
            self.notePasteTargetEdited()
            self.pendingAttachments.append(contentsOf: questions.flatMap(\.attachments))
            self.renderAttachments()
        }
        return session
    }

    /// Puts a session on screen. The old one is left in the map untouched — that is
    /// the whole mechanism, not a step that forgot to cancel.
    private func activate(_ session: ResearchSession) {
        // Before the rebuild, which may destroy the row or label that has the focus. GTK
        // would move it to whatever text comes first and select that.
        gtk_widget_grab_focus(composer)
        if active.id != session.id {
            draftRevision &+= 1
            notePasteTargetEdited()
        }
        sessions[session.id] = session
        active = session
        // A settled session stays in the map so the history list can reopen its
        // thread — but only while that thread is still openable. Anything else (an
        // abandoned empty thread, a thread the archive has since evicted) is dropped
        // here, so the map tracks the archive rather than outliving the window.
        pruneSessions(keeping: session)
        // A session brought back while its run is still going needs the clock too.
        if session.isRunning { startStatusTicker() }
        render()
    }

    /// Keeps only the sessions the reader can still reach: the one on screen, any
    /// still running, and any whose thread is still in the archive.
    private func pruneSessions(keeping session: ResearchSession) {
        let archived = Set(environment.archive.library.threads.map(\.id))
        sessions = sessions.filter {
            archived.contains($0.key) || $0.value === session || $0.value.isRunning
        }
    }

    /// The keys that work wherever the focus is, also after a click on a button or an answer.
    ///
    /// `/help` lists them from `ComposerCommand.KeyLegend.linux`; keep the two in step.
    private func wireWindowKeys() {
        let control = GDK_CONTROL_MASK
        GTK.onShortcut(window, GDK_KEY_n, control) { [weak self] in self?.newThread(); return true }
        GTK.onShortcut(window, GDK_KEY_h, control) { [weak self] in self?.toggleHistory(); return true }
        GTK.onShortcut(window, GDK_KEY_w, control) { [weak self] in
            guard let self else { return false }
            self.hide()
            return true
        }
        // GTK's text view opens the emoji picker on this key. It keeps it while nothing is
        // running, and has Control-semicolon for the same thing at any time.
        GTK.onShortcut(window, GDK_KEY_period, control) { [weak self] in
            guard let self, self.active.isRunning else { return false }
            self.active.cancel()
            return true
        }
        // The composer is a few lines high, so paging is only ever meant for the thread.
        let noModifier = GdkModifierType(rawValue: 0)
        GTK.onShortcut(window, GDK_KEY_Page_Up, noModifier) { [weak self] in self?.pageThread(by: -1) ?? false }
        GTK.onShortcut(window, GDK_KEY_Page_Down, noModifier) { [weak self] in self?.pageThread(by: 1) ?? false }

        // Not a shortcut like the ones above, which run before the focused widget: the
        // composer's input method has to see Escape first.
        GTK.observeKeys(window) { [weak self] keyval, modifiers in
            guard let self, !self.isComposing, GTK.isEscape(keyval),
                  modifiers & gtk_accelerator_get_default_mod_mask().rawValue == 0 else { return false }
            self.stepBack()
            return true
        }
    }

    private func pageThread(by pages: Double) -> Bool {
        GTK.scroll(showsHistory ? history.scroller : threadScroller, byPages: pages)
        return true
    }

    /// What Escape does, one step at a time, in the order a user expects to be able to undo
    /// things: leave the history list, then clear a draft and whatever is attached to it,
    /// then close. Closing on the first press would throw away both a half-typed question
    /// and the list they were reading.
    private func stepBack() {
        if showsHistory {
            if history.handleEscape() { return }
            toggleHistory()
            return
        }
        if GTK.text(of: composer).isEmpty, pendingAttachments.isEmpty {
            hide()
            return
        }
        clearComposerAndAttachments()
        gtk_widget_grab_focus(composer)
    }

    private func toggleHistory() {
        showsHistory.toggle()
        gtk_widget_grab_focus(composer)
        render()
    }

    // MARK: Attachments

    /// Takes what a drop or a paste turned out to be carrying.
    ///
    /// Anything refused is said in the thread, as a notice: a file that vanishes on
    /// being dropped is indistinguishable from a window that does not accept drops, and
    /// the reader is owed the difference.
    ///
    /// - Returns: whether anything was attached, which a drop answers to its source and
    ///   a paste has no use for.
    @discardableResult
    private func receive(_ dropped: GTK.Dropped, countsAsTargetEdit: Bool = true) -> Bool {
        if countsAsTargetEdit { notePasteTargetEdited() }
        let existing = pendingAttachments.count
        let outcome: AttachmentIntake.Outcome
        switch dropped {
        case .files(let paths):
            outcome = AttachmentIntake.read(files: paths.map { URL(fileURLWithPath: $0) },
                                            existing: existing)
        case .image(let data):
            // An image on a clipboard has no name of its own, so it is given the one
            // the macOS side gives it.
            outcome = AttachmentIntake.outcome(
                from: [AttachmentIntake.Candidate(data, name: AttachmentIntake.pastedImageName)],
                existing: existing)
        }
        pendingAttachments.append(contentsOf: outcome.accepted)
        renderAttachments()
        if !outcome.refusals.isEmpty {
            appendNotice(outcome.refusals.joined(separator: "\n\n"))
        }
        return !outcome.accepted.isEmpty
    }

    // MARK: Command suggestions

    /// The commands `draft` could become. `/settings` is left out, as it is in `/help`: it
    /// works, but there is no settings window here for it to open.
    static func suggestions(for draft: String) -> [ComposerCommand.Entry] {
        let hidden = ComposerCommand.KeyLegend.linux(settingsFile: "").hiddenCommands
        return (ComposerCommand.completions(for: draft) ?? []).filter { !hidden.contains($0.name) }
    }

    /// Which rows are offered and what Return does with them is decided in
    /// `ComposerCommand`, as on macOS. This draws the list and passes the keys on.
    private func wireSuggestions() {
        GTK.onTextChanged(composer) { [weak self] in
            guard let self else { return }
            if GTK.text(of: self.composer).isEmpty { self.clearRedactionNotice() }
            self.draftRevision &+= 1
            self.chosenSuggestion = nil
            self.suggestionsDismissed = false
            self.renderSuggestions()
        }
        renderSuggestions()
    }

    private var visibleSuggestions: [ComposerCommand.Entry] {
        suggestionsDismissed ? [] : Self.suggestions(for: GTK.text(of: composer))
    }

    private func offeredSuggestion(among entries: [ComposerCommand.Entry]) -> Int? {
        ComposerCommand.offeredRowIndex(explicit: chosenSuggestion, isDismissed: suggestionsDismissed,
                                        draft: GTK.text(of: composer), completions: entries)
    }

    private func handleSuggestionKey(_ keyval: UInt32) -> Bool {
        let entries = visibleSuggestions
        guard !isComposing, !entries.isEmpty else { return false }

        if GTK.isEscape(keyval) {
            suggestionsDismissed = true
            renderSuggestions()
            return true
        }
        if let up = GTK.verticalArrow(keyval) {
            chosenSuggestion = ComposerCommand.moveSelection(offeredSuggestion(among: entries),
                                                             up: up, count: entries.count)
            renderSuggestions()
            return true
        }
        guard GTK.isReturn(keyval) || GTK.isTab(keyval),
              let index = offeredSuggestion(among: entries), entries.indices.contains(index)
        else { return false }
        accept(entries[index])
        return true
    }

    /// Writes the command out and leaves the cursor where its question or name goes.
    private func accept(_ entry: ComposerCommand.Entry) {
        GTK.setTextAndPlaceCursorAtEnd(composer, "/\(entry.name) ")
        // Core trims whitespace, so the inserted space can still match the
        // completed command. Close the list after the change signal fires.
        suggestionsDismissed = true
        renderSuggestions()
        gtk_widget_grab_focus(composer)
    }

    private func suggestionRow(for entry: ComposerCommand.Entry) -> GTK.Widget {
        let label = GTK.interfaceLabel("<b>/\(GTK.escape(entry.name))</b>  "
            + "<span size=\"small\" alpha=\"70%\">\(GTK.escape(entry.summary))</span>")
        gtk_label_set_wrap(vv_label(label), 0)
        gtk_label_set_ellipsize(vv_label(label), PANGO_ELLIPSIZE_END)
        let row = GTK.button(content: label) { [weak self] in self?.accept(entry) }
        // Arrow keys select a row while the composer keeps focus.
        gtk_widget_set_focusable(row, 0)
        gtk_widget_set_tooltip_text(row, entry.summary)
        GTK.addStyle(row, "flat")
        GTK.addStyle(row, "suggestion")
        return row
    }

    private func renderSuggestions() {
        let entries = visibleSuggestions
        if suggestionRows.map(\.entry) != entries {
            GTK.removeAllChildren(of: suggestionBox)
            suggestionRows = entries.map { entry in
                let button = suggestionRow(for: entry)
                GTK.append(suggestionBox, button)
                return (entry, button)
            }
        }
        gtk_widget_set_visible(suggestionScroller, entries.isEmpty ? 0 : 1)
        let offered = offeredSuggestion(among: entries)
        for (index, row) in suggestionRows.enumerated() {
            if index == offered { GTK.addStyle(row.button, "suggestion-offered") }
            else { gtk_widget_remove_css_class(row.button, "suggestion-offered") }
            let name = "/\(row.entry.name), \(row.entry.summary)"
            GTK.setAccessibleLabel(name + (index == offered ? ", selected" : ""), on: row.button)
        }
        if let offered {
            GTK.onMainLoop { [weak self] in
                guard let self, self.visibleSuggestions == entries,
                      self.offeredSuggestion(among: entries) == offered else { return }
                GTK.scrollToRow(offered, count: entries.count, spacing: 0, in: self.suggestionScroller)
            }
        }
    }

    /// Hands over what the composer is holding and lets go of it, which is what makes
    /// sending and retrying different: a sent question takes the files with it, a retried
    /// one brings its own and leaves these where they are.
    private func takePendingAttachments() -> [PendingAttachment] {
        notePasteTargetEdited()
        defer {
            pendingAttachments = []
            renderAttachments()
        }
        return pendingAttachments
    }

    /// Marks the paste destination as newer than any clipboard read already
    /// in flight. Centralised because the counter means nothing if one mutation path
    /// forgets it; a delayed paste deliberately does not call this, or two pastes
    /// started together would cancel each other.
    private func notePasteTargetEdited() {
        pasteTargetRevision += 1
    }

    /// Draws one row per attached file, with a way to take each one off again.
    ///
    /// Rebuilt rather than diffed, like the thread and for the same reason: there are at
    /// most `AttachmentIntake.maximumPerQuestion` of them.
    private func renderAttachments() {
        GTK.removeAllChildren(of: attachmentBox)
        gtk_widget_set_visible(attachmentBox, pendingAttachments.isEmpty ? 0 : 1)
        for pending in pendingAttachments {
            let row = GTK.horizontalBox(spacing: 8)
            let image = pending.attachment.kind == .image
            GTK.append(row, GTK.icon(image ? "image-x-generic-symbolic" : "text-x-generic-symbolic"))
            let glyph = image ? "Image" : (pending.attachment.kind == .text ? "Text" : "File")
            let label = GTK.interfaceLabel(
                "<span size=\"small\">\(glyph) \(GTK.escape(pending.attachment.name)) "
                + "<span alpha=\"60%\">\(GTK.escape(pending.attachment.sizeDescription))</span></span>")
            gtk_widget_set_hexpand(label, 1)
            gtk_label_set_xalign(vv_label(label), 0)
            GTK.append(row, label)
            let id = pending.id
            GTK.append(row, Self.attachmentRemovalButton(named: pending.attachment.name) { [weak self] in
                guard let self else { return }
                self.notePasteTargetEdited()
                self.pendingAttachments.removeAll { $0.id == id }
                self.renderAttachments()
            })
            GTK.append(attachmentBox, row)
        }
    }

    /// Draws one chip per question waiting behind a running turn — shown rather than
    /// merely counted, because a question the reader typed and cannot see is one they
    /// will type again, and one they cannot withdraw is a provider request they
    /// cannot call off. Each names the level it will run at (the queue can hold
    /// questions asked at different levels) and its attachments (whose bytes are
    /// invisible once the ask clears the chip row above).
    private func renderQueue() {
        let queued = active.queue
        gtk_widget_set_visible(queueBox, queued.isEmpty ? 0 : 1)
        let showsLimit = queued.count >= ResearchSession.maxQueued
        if showsLimit, queueLimitLabel == nil {
            let warning = GTK.interfaceLabel(
                "<span size=\"small\">⚠ Up to "
                + "\(ResearchSession.maxQueued) questions can wait at once. "
                + "Stop the run, or remove a question.</span>")
            GTK.prepend(queueBox, warning)
            queueLimitLabel = warning
        } else if !showsLimit, let warning = queueLimitLabel {
            GTK.removeChild(of: queueBox, warning)
            queueLimitLabel = nil
        }
        let queuedIDs = Set(queued.map(\.id))
        for id in Self.staleQueueIDs(cached: Set(queueRows.keys), queued: queuedIDs) {
            if let cached = queueRows.removeValue(forKey: id) {
                GTK.removeChild(of: queueBox, cached.row)
            }
        }
        // Questions only append or leave, so the surviving children already have the
        // right order. Appending new rows preserves both that order and widget identity.
        for item in queued {
            let count = item.attachments.count
            let detail = item.mode.displayName + (count == 0 ? "" : " · \(count) attached")
            let question = PangoMarkup.truncated(Self.flattened(item.question), to: 90)
            let markup = "Queued · \(GTK.escape(question))  <small>\(GTK.escape(detail))</small>"
            if let cached = queueRows[item.id] {
                GTK.setMarkup(cached.label, markup)
            } else {
                let row = GTK.horizontalBox(spacing: 8)
                let label = GTK.interfaceLabel(markup)
                gtk_widget_set_tooltip_text(label, item.question)
                gtk_widget_set_hexpand(label, 1)
                gtk_label_set_xalign(vv_label(label), 0)
                GTK.append(row, label)
                let id = item.id
                let remove = GTK.iconButton("window-close-symbolic",
                                            label: Self.queuedQuestionRemovalLabel(for: item.question)) { [weak self] in
                    self?.removeQueued(id)
                }
                GTK.append(row, remove)
                GTK.append(queueBox, row)
                queueRows[item.id] = (row, label, remove)
            }
        }
    }

    private func removeQueued(_ id: UUID) {
        guard let removedIndex = active.queue.firstIndex(where: { $0.id == id }) else { return }
        active.removeQueued(id)
        // The observer normally renders synchronously. Reconcile explicitly as well so
        // focus resolution does not depend on that callback timing.
        renderQueue()
        let nextIndex = Self.queueFocusIndex(removedIndex: removedIndex,
                                             remainingCount: active.queue.count)
        if let nextIndex, let next = queueRows[active.queue[nextIndex].id]?.button {
            gtk_widget_grab_focus(next)
        } else {
            gtk_widget_grab_focus(composer)
        }
    }

    /// After removing a row, focus the one that took its place, then its predecessor.
    static func queueFocusIndex(removedIndex: Int, remainingCount: Int) -> Int? {
        guard remainingCount > 0 else { return nil }
        return min(removedIndex, remainingCount - 1)
    }

    static func staleQueueIDs(cached: Set<UUID>, queued: Set<UUID>) -> Set<UUID> {
        cached.subtracting(queued)
    }

    /// The file-specific semantics behind the deliberately compact visual button.
    /// Internal so the Linux GTK smoke test exercises the exact control the row uses.
    static func attachmentRemovalButton(named name: String,
                                        action: @escaping () -> Void) -> GTK.Widget {
        GTK.iconButton("window-close-symbolic", label: attachmentRemovalLabel(for: name), action)
    }

    struct RetryControlState: Equatable {
        var sensitive: Bool
        var tooltip: String
    }

    static func retryControlState(isRunning: Bool) -> RetryControlState {
        RetryControlState(
            sensitive: !isRunning,
            tooltip: isRunning
                ? "Wait for the current question to finish or stop it before retrying."
                : "Ask this question again")
    }

    private static func flattened(_ text: String) -> String {
        text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    static func attachmentRemovalLabel(for name: String) -> String {
        let target = flattened(name)
        return target.isEmpty ? "Remove attachment" : "Remove \(target) attachment"
    }

    static func queuedQuestionRemovalLabel(for question: String) -> String {
        let text = flattened(question)
        return text.isEmpty
            ? "Remove queued question"
            : "Remove queued question: \(PangoMarkup.truncated(text, to: 90))"
    }

    static func historyDeletionLabel(for title: String) -> String {
        let text = flattened(title)
        return text.isEmpty ? "Delete thread" : "Delete thread: \(text)"
    }

    static func composerDescription(submitOnReturn: Bool) -> String {
        submitOnReturn
            ? "Press Return to ask. Shift-Return or Alt-Return adds a line. "
                + "Ctrl-Return always asks."
            : "Press Ctrl-Return to ask. Return, Shift-Return and Alt-Return add a line."
    }

    static func levelSummaryText(_ level: ResearchLevel, settings: ProviderSettings) -> String {
        level.summary + ". " + level.cost(settings)
    }

    /// The exact sentence beside the composer after a paste removed credentials.
    /// Separate so pluralisation is testable without standing up a GTK clipboard.
    static func redactionNotice(count: Int) -> String {
        "\(count) credential-shaped value\(count == 1 ? "" : "s") removed from the text."
    }

    private func showRedactionNotice(count: Int) {
        GTK.setMarkup(redactionLabel,
                      "<span size=\"small\">"
                      + Self.redactionNotice(count: count) + "</span>")
        gtk_widget_set_visible(redactionLabel, 1)
    }

    private func clearRedactionNotice() {
        gtk_widget_set_visible(redactionLabel, 0)
    }

    /// A message from the panel itself — `/help`, or a command this platform lacks —
    /// shown in the thread as a turn with no question.
    ///
    /// Such turns are rendered but never persisted and never sent as history; both
    /// `persistableThread` and `ResearchContext` key off the empty question.
    private func appendNotice(_ markdown: String) {
        var turn = ResearchTurn(question: "")
        turn.answer = markdown
        turn.stage = .complete
        // The flag first: appending publishes synchronously, so `render` runs inside
        // the call and must already know it should follow.
        scrollToNewest = true
        // A notice is written into the thread, so the thread has to be what is on
        // screen: a command typed from the history list (`/help`, `/copy`, `/model`)
        // would otherwise answer into a view the reader cannot see.
        showsHistory = false
        active.appendLocalTurn(turn)
    }

    // MARK: Rendering

    /// Shows the archive's existing failure state and a retry only when one can help.
    /// Kept separate from `render` so streaming never rebuilds the retry button or
    /// steals focus from it.
    private func renderStorageWarnings() {
        GTK.removeAllChildren(of: storageBox)
        let failures = environment.archive.storageFailureSnapshot()
        let erase = failures.erase ?? environment.attachmentEraseFailure
        let markup = Self.storageWarningMarkup(
            isReadOnly: environment.archive.isReadOnly,
            readFailure: failures.read,
            eraseFailure: erase,
            saveFailure: failures.save,
            backupFailure: failures.backup)
        guard let markup else {
            gtk_widget_set_visible(storageBox, 0)
            return
        }
        let label = GTK.markupLabel(markup)
        GTK.addStyle(label, "storage-warning")
        GTK.append(storageBox, label)
        if Self.storageWarningCanRetry(eraseFailure: erase,
                                       saveFailure: failures.save,
                                       backupFailure: failures.backup) {
            let retry = GTK.button(erase == nil ? "Retry save" : "Retry erase") { [weak self] in
                guard let self else { return }
                if erase != nil {
                    self.environment.retryErase()
                } else {
                    self.environment.archive.retrySave()
                }
                self.renderStorageWarnings()
            }
            gtk_widget_set_halign(retry, GTK_ALIGN_START)
            GTK.append(storageBox, retry)
        }
        gtk_widget_set_visible(storageBox, 1)
    }

    static func storageWarningCanRetry(eraseFailure: String?, saveFailure: String?,
                                       backupFailure: String?) -> Bool {
        eraseFailure != nil || saveFailure != nil || backupFailure != nil
    }

    static func storageWarningMarkup(isReadOnly: Bool, readFailure: String?,
                                     eraseFailure: String?, saveFailure: String?,
                                     backupFailure: String?) -> String? {
        var messages: [String] = []
        if isReadOnly {
            messages.append("This history file was written by a newer Vervellum version. "
                            + "History is read-only so it is not overwritten.")
        }
        messages.append(contentsOf: [readFailure, eraseFailure, saveFailure, backupFailure].compactMap { $0 })
        guard !messages.isEmpty else { return nil }
        return messages.map {
            "<span weight=\"bold\">History warning. "
                + GTK.escape($0) + "</span>"
        }.joined(separator: "\n\n")
    }

    /// Rebuilds the thread box from the session on screen.
    ///
    /// There is no redraw throttle of its own here: the session's `SnapshotCoalescer`
    /// already paces published snapshots to ~10 Hz — the same rule `lastRender` used
    /// to implement by hand — so each `onChange` is worth a render.
    private func render() {
        palette = PangoMarkup.Palette.forAppearance(
            dark: GTK.prefersDarkAppearance(threadBox))
        if showsHistory != historyVisible {
            historyVisible = showsHistory
            follower.isPaused = showsHistory
            gtk_widget_set_visible(threadScroller, showsHistory ? 0 : 1)
            if showsHistory {
                history.show()
            } else {
                history.hide()
                gtk_widget_grab_focus(composer)
                lastRenderedTurns = []
            }
        }
        // Detached and live runs update History through the archive callback.
        // Keep its search field, focus and scroll position between snapshots.
        if showsHistory {
            renderChrome()
            return
        }
        let turns = active.thread.turns
        // The in-place path. Streaming growth of the live answer is the change that
        // arrives at snapshot pace — ten times a second on a long answer — and a full
        // rebuild for it re-parses the markup of every turn the reader is not looking
        // at, on a thread long enough to feel it. The answer's view is updated instead.
        if turns.count == lastRenderedTurns.count,
           let old = lastRenderedTurns.last,
           let live = turns.last,
           turns.dropLast().elementsEqual(lastRenderedTurns.dropLast()),
           Self.isAnswerGrowth(old, live),
           let view = answerViews[live.id] {
            lastRenderedTurns = turns
            // `follower` keeps the end in view once the taller answer is laid out.
            if scrollToNewest { follower.isFollowing = true }
            scrollToNewest = false
            view.show(live.answer, sources: live.sources)
            return
        }

        // A reader who had scrolled up to re-read is left where they were; one who was
        // at the end follows the answer as it grows, and a question just asked is always
        // followed. The rebuild keeps the scroller's value, so without this a new
        // question and its answer landed below the fold.
        if scrollToNewest { follower.isFollowing = true }
        scrollToNewest = false
        follower.isPaused = showsHistory
        GTK.removeAllChildren(of: threadBox)
        answerViews = [:]

        if active.thread.turns.isEmpty {
            if let state = readiness() {
                GTK.append(threadBox, emptyStateView(state))
            } else {
                GTK.append(threadBox, GTK.interfaceLabel("Checking provider settings…"))
            }
        }

        for (index, turn) in active.thread.turns.enumerated() {
            GTK.append(threadBox, turnView(turn, ruled: index > 0))
        }
        lastRenderedTurns = active.thread.turns

        renderChrome()
        if follower.isFollowing, !showsHistory {
            // For a rebuild that leaves the height as it was, which `follower` is never
            // told about. Every other one is handled there, after the layout.
            GTK.onMainLoop { [weak self] in
                // A later action may have opened History or moved away from
                // the end. The panel may also have released its GTK children.
                guard let self, self.follower.isFollowing, !self.showsHistory else { return }
                GTK.scrollToBottom(self.threadScroller)
            }
        }
    }

    private func renderChrome() {
        gtk_label_set_markup(vv_label(statusLabel),
                             showsHistory
                                ? "<span size=\"small\">Escape goes back to the thread</span>"
                                : (runningStatusMarkup() ?? ""))
        if let historyButton { gtk_button_set_label(vv_button(historyButton), showsHistory ? "Back" : "History") }
        if active.isRunning {
            gtk_widget_remove_css_class(sendButton, "suggested-action")
        } else {
            GTK.addStyle(sendButton, "suggested-action")
        }
        gtk_button_set_label(vv_button(sendButton), active.isRunning ? "Stop" : "Ask")
        renderQueue()
    }

    /// The running status line: progress from the live turn, a clock beside it, and
    /// the way out. Shared by `render` and the ticker so the two can never disagree
    /// about what the run is doing.
    private func runningStatusMarkup() -> String? {
        guard active.isRunning,
              let running = active.thread.turns.last(where: { !$0.stage.isTerminal })
        else { return nil }
        let elapsed = Formatting.duration(Date().timeIntervalSince(running.askedAt))
        return "<span size=\"small\">\(GTK.escape(running.runningProgressLabel))… "
            + "<span alpha=\"60%\">\(elapsed)</span> · Stop cancels</span>"
    }

    /// Starts the ticker unless a chain is already running; the chain itself decides
    /// when to stop.
    private func startStatusTicker() {
        guard !isStatusTickerArmed else { return }
        isStatusTickerArmed = true
        tickStatusLine()
    }

    /// Re-arms itself every second while the session on screen is running, repainting
    /// the status line so the clock ticks and the stage line moves between snapshots.
    /// A one-shot that re-arms rather than a repeating source: each tick re-decides
    /// whether another is wanted, so a run that ends stops the chain by itself.
    private func tickStatusLine() {
        guard active.isRunning else {
            isStatusTickerArmed = false
            return
        }
        // The history list owns the status line while it is up (it says how to leave).
        if !showsHistory, let markup = runningStatusMarkup() {
            gtk_label_set_markup(vv_label(statusLabel), markup)
        }
        GTK.after(1) { [weak self] in self?.tickStatusLine() }
    }

    /// Whether `live` is `old` with the same answer plus more of it, and nothing else
    /// changed — the one case worth painting in place, and only when there was already
    /// an answer to grow: the empty-to-first-chunk step swaps the caret widget for the
    /// answer label and stays a full rebuild.
    /// Compared on copies with the answer blanked, so every other field — stage,
    /// sources, notices, draft, the transient in-flight counts — must be equal for
    /// this to say yes. Anything else a snapshot carries is a different kind of
    /// change and takes the full rebuild.
    static func isAnswerGrowth(_ old: ResearchTurn, _ live: ResearchTurn) -> Bool {
        // Strictly longer, not merely prefixed: an unchanged turn is not growth.
        // `render()` also runs when nothing in the turns moved — the end of a run, a
        // panel-only change — and those must take the full path, which is the one that
        // repaints the status line and the Stop/Ask button.
        guard old.id == live.id,
              !old.answer.isEmpty,
              live.answer != old.answer,
              live.answer.hasPrefix(old.answer)
        else { return false }
        var before = old
        var after = live
        before.answer = ""
        after.answer = ""
        return before == after
    }

    /// Opens a saved thread. A session already in the map is resumed rather than
    /// rebuilt — it may be a detached run still writing that thread, and a second
    /// session over one thread is exactly what the map exists to avoid.
    private func openThread(_ thread: ResearchThread) {
        showsHistory = false
        if let existing = sessions[thread.id] {
            activate(existing)
        } else {
            activate(makeSession(thread: thread))
        }
        // After `activate`, which draws it. One still being answered is followed instead.
        if active.isRunning {
            follower.isFollowing = true
        } else {
            follower.openAtLastTurn()
        }
    }

    static func deletionConfirmation(for thread: ResearchThread, isRunning: Bool,
                                     queuedCount: Int) -> (primary: String, secondary: String) {
        let attachmentCount = Set(thread.turns.flatMap { $0.attachments.map(\.id) }).count
        let attachments = attachmentCount == 0 ? ""
            : " and its \(attachmentCount) stored attachment\(attachmentCount == 1 ? "" : "s")"
        var secondary = "“\(thread.title)”\(attachments) will be deleted. This can’t be undone."
        if isRunning, queuedCount > 0 {
            secondary += " The running turn and \(queuedCount) queued question"
                + "\(queuedCount == 1 ? "" : "s") will stop."
        } else if isRunning {
            secondary += " The running turn will stop."
        }
        return ("Delete this thread?", secondary)
    }

    static func unreferencedAttachmentIDs(removed: ResearchThread,
                                          surviving: [ResearchThread]) -> Set<UUID> {
        let live = Set(surviving.flatMap { $0.turns.flatMap { $0.attachments.map(\.id) } })
        return Set(removed.turns.flatMap { $0.attachments.map(\.id) }).subtracting(live)
    }

    static func deletionWasSaved(readOnly: Bool, readFailure: String?, eraseFailure: String?,
                                 libraryIsTrustworthy: Bool, saveFailure: String?,
                                 backupFailure: String?) -> Bool {
        !readOnly && readFailure == nil && eraseFailure == nil && libraryIsTrustworthy
            && saveFailure == nil && backupFailure == nil
    }

    private func deletionStorageIsHealthy() -> Bool {
        let failures = environment.archive.storageFailures()
        return Self.deletionWasSaved(readOnly: environment.archive.isReadOnly,
                                     readFailure: environment.archive.readFailure,
                                     eraseFailure: environment.archive.eraseFailure,
                                     libraryIsTrustworthy: environment.archive.libraryIsTrustworthy,
                                     saveFailure: failures.save, backupFailure: failures.backup)
    }

    private var canDeleteHistory: Bool {
        guard environment.archive.isHistoryEnabled, !environment.archive.hidesStoredThreads,
              deletionStorageIsHealthy() else {
            history.showNotice("Resolve storage warnings and restore any hidden threads before deleting.")
            return false
        }
        return true
    }

    private func confirmDeleteThread(id: UUID) {
        guard canDeleteHistory,
              let thread = environment.archive.library.threads.first(where: { $0.id == id }) else { return }
        let copy = Self.deletionConfirmation(for: thread, isRunning: sessions[id]?.isRunning == true,
                                             queuedCount: sessions[id]?.queue.count ?? 0)
        GTK.confirmDestructiveAction(parent: window, message: copy.primary, detail: copy.secondary,
                                     confirmLabel: "Delete thread") { [weak self] confirmed in
            guard confirmed, let self, self.showsHistory, self.canDeleteHistory,
                  let current = self.environment.archive.library.threads.first(where: { $0.id == id }) else { return }
            self.deleteThread(current)
        }
    }

    private func deleteThread(_ removed: ResearchThread) {
        let id = removed.id
        let archive = environment.archive
        guard archive.deleteDurably(id: id) else {
            history.showNotice("Could not save the deletion. The thread was kept.")
            return
        }
        let session = sessions.removeValue(forKey: id)
        session?.onRunningChange = nil
        session?.discard()
        if active.id == id { activate(makeSession(thread: ResearchThread())) }
        history.refresh()

        // Remove only bytes this deletion released. A detached session, a
        // returned queue or a backup can still own the same file.
        guard deletionStorageIsHealthy(), let recovery = archive.recoveryAttachmentIDs else {
            history.showNotice("The thread was deleted. A recovery copy or its attachments may remain.")
            return
        }
        let surviving = archive.library.threads + sessions.values.map(\.thread)
        let queued = sessions.values.flatMap(\.queue).flatMap(\.attachments)
        let unused = Self.unreferencedAttachmentIDs(removed: removed, surviving: surviving)
            .subtracting(recovery).subtracting((queued + pendingAttachments).map(\.id))
        do {
            try environment.attachments.removeFiles(for: unused)
        } catch {
            history.showNotice("The thread was deleted. Some attachments could not be removed.")
        }
    }

    private func confirmDeleteAll() {
        let ids = Set(environment.archive.library.threads.map(\.id))
        guard canDeleteHistory, !ids.isEmpty else { return }
        let detail = "All saved threads and their files will be erased, including threads outside the search results. "
            + "Their running and queued questions will stop. This can’t be undone."
        GTK.confirmDestructiveAction(parent: window, message: "Delete all saved threads (\(ids.count))?",
                                     detail: detail, confirmLabel: "Delete all") { [weak self] confirmed in
            guard confirmed, let self, self.showsHistory, self.canDeleteHistory else { return }
            guard ids == Set(self.environment.archive.library.threads.map(\.id)) else {
                self.history.showNotice("History changed. Review the list and try again.")
                return
            }
            let failure = self.environment.deleteAllThreads(confirmedIDs: ids)
            if !self.environment.archive.library.threads.isEmpty {
                self.history.showNotice(failure ?? "Review History before deleting.")
                return
            }
            for id in ids {
                let session = self.sessions.removeValue(forKey: id)
                session?.onRunningChange = nil
                session?.discard()
            }
            if ids.contains(self.active.id) { self.activate(self.makeSession(thread: ResearchThread())) }
            self.history.refresh()
            self.history.showNotice(failure ?? "All saved threads were deleted.")
            self.renderStorageWarnings()
        }
    }

    /// `ruled` puts a hairline above the turn. Turns used to be separated by
    /// spacing alone, and a source list followed by a bold question read as one
    /// run of text with a louder line in it.
    private func turnView(_ turn: ResearchTurn, ruled: Bool) -> GTK.Widget {
        let box = GTK.verticalBox(spacing: 8)
        if ruled {
            GTK.append(box, gtk_separator_new(GTK_ORIENTATION_HORIZONTAL))
        }

        if !turn.question.isEmpty {
            let question = GTK.markupLabel(PangoMarkup.question(turn.question))
            GTK.addStyle(question, "question")
            GTK.append(box, question)
            // Sample existence at render time so external removal is visible. Answer-growth
            // redraws update only the answer label and do not rebuild these attachment rows.
            if let attachments = PangoMarkup.attachmentRows(
                turn.attachments,
                historyEnabled: environment.preferences.historyEnabled,
                isStored: { environment.attachments.exists($0) }) {
                GTK.append(box, GTK.markupLabel(attachments))
            }
            // Honor the same preference as macOS; the status bar still shows activity.
            if Self.showsTrail(for: turn, preference: environment.preferences.showProcessTrail) {
                GTK.append(box, GTK.markupLabel(PangoMarkup.trail(turn, palette: palette)))
                if turn.stage.isTerminal, !turn.searches.isEmpty || turn.pagesAttempted > 0,
                   let details = PangoMarkup.researchDetails(turn) {
                    let id = turn.id
                    let open = expandedTrails.contains(id)
                    let toggle = GTK.button(open ? "Hide research details" : "Show research details") { [weak self] in
                        guard let self else { return }
                        if self.expandedTrails.remove(id) == nil { self.expandedTrails.insert(id) }
                        self.follower.isFollowing = false
                        self.render()
                    }
                    gtk_widget_set_halign(toggle, GTK_ALIGN_START)
                    GTK.append(box, toggle)
                    if open { GTK.append(box, GTK.markupLabel(details)) }
                }
            }
        }

        if let notices = PangoMarkup.notices(turn.notices, palette: palette) {
            GTK.append(box, GTK.markupLabel(notices))
        }
        if let failure = turn.failure {
            GTK.append(box, GTK.markupLabel(PangoMarkup.failure(failure, palette: palette)))
            if turn.id == active.thread.turns.last?.id, let state = readiness(), !state.problems.isEmpty {
                GTK.append(box, configurationView(state))
            }
        }
        if !turn.answer.isEmpty {
            let answer = answerView(turn.answer, sources: turn.sources)
            // Registered for the in-place streaming update; see `answerViews`.
            answerViews[turn.id] = answer
            GTK.append(box, answer.widget)
            // A notice from the panel is not something to paste elsewhere.
            if turn.stage.isTerminal, !turn.question.isEmpty { GTK.append(box, copyButton(for: turn)) }
            if DraftComparison.isOffered(draft: turn.draftAnswer, answer: turn.answer),
               let draft = turn.draftAnswer {
                let open = expandedDrafts.contains(turn.id)
                let toggle = GTK.button(DraftComparison.toggleLabel(expanded: open)) { [weak self] in
                    guard let self else { return }
                    if self.expandedDrafts.contains(turn.id) {
                        self.expandedDrafts.remove(turn.id)
                    } else {
                        self.expandedDrafts.insert(turn.id)
                    }
                    self.render()
                }
                gtk_widget_set_halign(toggle, GTK_ALIGN_START)
                // The same explanation the macOS disclosure carries as an
                // accessibility hint: without it the button is a label that
                // expands something, and a tooltip is where GTK readers look.
                gtk_widget_set_tooltip_text(toggle,
                    DraftComparison.description(for: turn).hint)
                GTK.append(box, toggle)
                if open {
                    GTK.append(box, answerView(draft, sources: turn.sources).widget)
                }
            }
        }
        // One click re-asks, as on macOS. Retyping the question was the only recourse
        // before, and the composer had been cleared on submit.
        // `isRetryable` is the same property `ResearchSession.retry` guards on, so
        // a turn it would refuse never shows the button that asks for it.
        //
        // After the answer, not before it: a stopped turn keeps the paragraph it
        // had written, and a button between the question and that paragraph read
        // as if the text below it were the button's.
        if turn.failure != nil || turn.stage == .cancelled, turn.isRetryable {
            let retry = GTK.button("Try again") { [weak self] in
                // Refused while a run is in flight — `retry` would no-op, but the
                // scroll flag would already be set, and the next render would jump
                // for a question that was never re-asked.
                guard let self, !self.active.isRunning else { return }
                // Set before the call: retrying appends and publishes synchronously,
                // so the render that runs inside it must already know to follow.
                self.scrollToNewest = true
                self.reloadSettings()
                self.active.retry(turn.id)
            }
            gtk_widget_set_halign(retry, GTK_ALIGN_START)
            let state = Self.retryControlState(isRunning: active.isRunning)
            gtk_widget_set_sensitive(retry, state.sensitive ? 1 : 0)
            gtk_widget_set_tooltip_text(retry, state.tooltip)
            GTK.append(box, retry)
        }
        if let findings = PangoMarkup.findings(turn.findings, sources: turn.sources, palette: palette) {
            let label = GTK.markupLabel(findings)
            GTK.onLinkActivated(label) { GTK.openLink($0); return true }
            GTK.append(box, label)
        }
        if let limitations = PangoMarkup.limitations(turn.limitations, palette: palette) {
            GTK.append(box, GTK.markupLabel(limitations))
        }
        if !turn.sources.isEmpty { appendSources(of: turn, to: box) }
        if let followups = PangoMarkup.followups(turn.followups, palette: palette) {
            let label = GTK.markupLabel(followups)
            GTK.onLinkActivated(label) { [weak self] in self?.handleLink($0) ?? true }
            GTK.append(box, label)
        }
        return box
    }

    private func answerView(_ markdown: String, sources: [Source]) -> AnswerView {
        let view = AnswerView(palette: palette) { GTK.openLink($0); return true }
        view.show(markdown, sources: sources)
        return view
    }

    /// Copies what `/copy` does, for any answer in the thread, and says so on the button.
    private func copyButton(for turn: ResearchTurn) -> GTK.Widget {
        let button = gtk_button_new_with_label(Self.copyTitle)!
        gtk_widget_set_halign(button, GTK_ALIGN_START)
        gtk_widget_set_focus_on_click(button, 0)
        gtk_widget_set_tooltip_text(button, "Copy the answer with its claims and sources")
        GTK.addStyle(button, "level")
        GTK.onSignal(UnsafeMutableRawPointer(button), "clicked") {
            GTK.setClipboardText(button, turn.transcript)
            gtk_button_set_label(vv_button(button), Self.copiedTitle)
            // The thread may be drawn again within the delay, which destroys the button.
            _ = g_object_ref(button)
            GTK.after(Self.copiedDuration) {
                gtk_button_set_label(vv_button(button), Self.copyTitle)
                g_object_unref(button)
            }
        }
        return button
    }

    private static let copyTitle = "Copy"
    private static let copiedTitle = "Copied"
    private static let copiedDuration: TimeInterval = 2

    /// A link in the thread: a follow-up asks, anything else opens in the browser.
    ///
    /// Always reports itself handled. Returning false for a URI it refused would hand
    /// it straight back to GTK's default handler, which launches *any* scheme —
    /// including `file://`. Since the markup is built from model output, refusing has
    /// to mean refusing.
    private func handleLink(_ uri: String) -> Bool {
        if uri.hasPrefix(PangoMarkup.askScheme) {
            askFollowup(String(uri.dropFirst(PangoMarkup.askScheme.count)))
            return true
        }
        GTK.openLink(uri)
        return true
    }

    /// Whether a turn draws its trail under the process-trail preference.
    ///
    /// A finished turn shows one only when there is something to say, with two
    /// exceptions that are the whole point of the line: a failed turn, for the
    /// failure, and a stopped one, for the word "Stopped". A stopped turn has
    /// often run no search and written no reading, and without its trail its
    /// truncated paragraph sat under the question looking exactly like a complete
    /// answer that happened to end mid-sentence: nothing said its claims were
    /// never checked.
    static func showsTrail(for turn: ResearchTurn, preference: Bool) -> Bool {
        guard preference else { return false }
        return !turn.stage.isTerminal || !turn.searches.isEmpty || !turn.reading.isEmpty
            || turn.stage == .failed || turn.stage == .cancelled
    }

    private func appendSources(of turn: ResearchTurn, to box: GTK.Widget) {
        guard turn.stage.isTerminal else {
            GTK.append(box, GTK.markupLabel(PangoMarkup.sourceCount(turn.sources.count, palette: palette)))
            return
        }

        let validation = CitationValidator.validate(answer: turn.answer, sourceCount: turn.sources.count)
        // A verdict can cite a source the prose does not, and links to it from above.
        let cited = Set(turn.citedSources(using: validation).map(\.number))
            .union(turn.findings.flatMap(\.sourceNumbers))
            .intersection(turn.sources.map(\.number))
        let showsAll = expandedSources.contains(turn.id)
        if let markup = PangoMarkup.sources(turn.sources, cited: cited, includingUncited: showsAll, palette: palette) {
            let label = GTK.markupLabel(markup)
            GTK.onLinkActivated(label) { GTK.openLink($0); return true }
            GTK.append(box, label)
        }

        let uncited = turn.sources.count - cited.count
        guard uncited > 0 else { return }
        let toggle = GTK.button(showsAll ? "Hide uncited sources" : "Show \(uncited) uncited") { [weak self] in
            guard let self else { return }
            if self.expandedSources.remove(turn.id) == nil { self.expandedSources.insert(turn.id) }
            self.follower.isFollowing = false
            self.render()
        }
        gtk_widget_set_halign(toggle, GTK_ALIGN_START)
        GTK.addStyle(toggle, "level")
        GTK.append(box, toggle)
    }

    /// The turn `/copy` means: the last real question's transcript. A panel notice
    /// (a `/help` reply, the "Copied the answer." line itself) is a turn with no
    /// question, so it is skipped — `/copy` twice in a row must copy the same answer
    /// both times, not the notice the first one printed.
    static func turnToCopy(in thread: ResearchThread) -> ResearchTurn? {
        thread.turns.last { !$0.question.isEmpty }
    }

    /// What a follow-up link does: submit when the composer is empty, load beside
    /// pending attachments, and leave a typed draft untouched. This is deliberately
    /// stricter than the macOS panel, which replaces a draft with the suggestion because
    /// `NSTextView` keeps the old text undoable. GTK's programmatic replacement does not
    /// give the old draft back, so the two front ends must be compared again if the
    /// macOS rule changes.
    private func askFollowup(_ encoded: String) {
        guard let question = encoded.removingPercentEncoding else { return }
        switch Self.followupAction(typedDraft: GTK.text(of: composer),
                                   hasAttachments: !pendingAttachments.isEmpty) {
        case .keepDraft:
            appendNoticeOnce("Send or clear your current draft before using a suggested follow-up.")
        case .loadWithAttachments:
            GTK.setText(composer, question)
            appendNotice("Put in the composer — Return sends it with the attachment"
                         + (pendingAttachments.count == 1 ? "" : "s"))
        case .ask:
            reloadSettings()
            // Set before the call: asking appends and publishes synchronously, so the
            // render that runs inside it must already know to follow.
            scrollToNewest = true
            if active.ask(question, mode: nil, attachments: []) != .started {
                scrollToNewest = false
            }
        }
        focusComposerAfterFollowup()
    }

    enum FollowupAction: Equatable {
        case keepDraft
        case loadWithAttachments
        case ask
    }

    static func followupAction(typedDraft: String, hasAttachments: Bool) -> FollowupAction {
        let hasDraft = !typedDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if hasDraft { return .keepDraft }
        return hasAttachments ? .loadWithAttachments : .ask
    }

    private func appendNoticeOnce(_ markdown: String) {
        if let last = active.thread.turns.last, last.question.isEmpty, last.answer == markdown {
            return
        }
        appendNotice(markdown)
    }

    /// A link click leaves focus on its selectable label. One idle hop after the render
    /// puts the insertion cursor back where the reader can keep typing.
    private func focusComposerAfterFollowup() {
        GTK.onMainLoop { [weak self] in
            guard let self,
                  gtk_widget_get_sensitive(self.composer) != 0,
                  gtk_window_is_active(vv_window(self.window)) != 0 else { return }
            gtk_widget_grab_focus(self.composer)
        }
    }

    /// A locked keyring may block secret-tool. Resolve once off the GLib
    /// thread and ignore an old result after a provider or level change.
    private func readiness() -> EmptyState? {
        if let cachedEmptyState { return cachedEmptyState }
        guard readinessID == nil else { return nil }
        let id = UUID()
        readinessID = id
        let settings = environment.preferences.providerSettings
        let level = environment.preferences.researchLevel
        let secrets = environment.secrets
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let problems = ProviderReadiness.problems(settings: settings, level: level, secrets: secrets)
            GTK.onMainLoop { [weak self] in
                guard let self, self.readinessID == id else { return }
                self.cachedEmptyState = Self.emptyState(environment: self.environment, problems: problems)
                if !self.showsHistory && (self.active.thread.turns.isEmpty || self.active.thread.turns.last?.failure != nil) {
                    self.render()
                }
            }
        }
        return nil
    }

    private static func emptyState(environment: LinuxEnvironment, problems: [String]) -> EmptyState {
        let level = environment.preferences.researchLevel
        // The hint follows the preference; a hint that says the opposite of what Return
        // does reads as the app being broken. Shift- and Alt-Return add a line either
        // way, so the off-variant points at Ctrl-Return as the asking key instead.
        let keys = environment.preferences.submitOnReturn
            ? "Return asks · Shift-Return adds a line"
            : "Return adds a line · Ctrl-Return always asks"
        let introduction = level.searches
            ? "Vervellum plans web searches, runs them, then writes an answer that cites "
                + "only what it found — and grades its own claims against that evidence."
            : "No search sends the question only to the selected model. It does not "
                + "search, cite sources, or run the evidence assessment."
        return EmptyState(
            problems: problems,
            settingsPath: LinuxPaths.display(LinuxPaths.settingsFile),
            keysBackend: environment.secrets.backendDescription,
            shortcutInstalled: ShortcutInstaller.isInstalled(environment.preferences),
            canInstallShortcut: !LinuxPaths.isFlatpak,
            introduction: introduction,
            keys: keys + " · Esc clears, then closes · / for commands")
    }

    /// The empty thread area: how to start when the panel is ready, how to make
    /// it ready when it is not, and how to summon it where no key is bound.
    private func emptyStateView(_ state: EmptyState) -> GTK.Widget {
        let box = GTK.verticalBox(spacing: 12)
        if state.problems.isEmpty {
            GTK.append(box, GTK.markupLabel(
                "<span weight=\"bold\">Ask a question.</span>\n\n"
                + GTK.escape(state.introduction)
                + "\n\n<span size=\"small\">" + GTK.escape(state.keys) + "</span>"))
        } else {
            GTK.append(box, configurationView(state))
        }
        // On a GNOME desktop the first launch binds a key and this never shows.
        // On every other desktop, and in a Flatpak, nothing is bound and the
        // only word of it was a line on stderr that a desktop launch has no
        // terminal to show.
        if !state.shortcutInstalled {
            GTK.append(box, shortcutView(state))
        }
        return box
    }

    /// Where to fix the configuration: one line per problem, the file on a line
    /// of its own with a way to copy it, and where keys are read from.
    private func configurationView(_ state: EmptyState) -> GTK.Widget {
        let box = GTK.verticalBox(spacing: 6)
        GTK.append(box, GTK.markupLabel("<span weight=\"bold\">Not configured yet</span>"))
        GTK.append(box, GTK.markupLabel(
            state.problems.map { "• " + GTK.escape($0) }.joined(separator: "\n")))
        GTK.append(box, copyableLine("Edit ", state.settingsPath, " to resolve the items above.",
                                     copyLabel: "Copy path"))

        // Keys: where they are read from, and the way out for a machine without
        // a keyring. One sentence each; the old paragraph said both twice.
        GTK.append(box, GTK.markupLabel(GTK.escape("Keys are read from \(state.keysBackend). "
            + "Or export VERVELLUM_MODEL_KEY and VERVELLUM_SEARCH_KEY.")))
        return box
    }

    /// The key that is not bound, and the command to bind: a label and a button
    /// that puts the command on the clipboard, since it is longer than a reader
    /// wants to retype.
    private func shortcutView(_ state: EmptyState) -> GTK.Widget {
        let box = GTK.verticalBox(spacing: 6)
        // The words escaped and the command not: the command is the panel's own
        // markup, and escaping the whole sentence showed the tags as text.
        let lead = state.canInstallShortcut
            ? GTK.escape("To set up a keyboard shortcut on GNOME, run ")
                + "<tt>vervellum --install-shortcut</tt>"
                + GTK.escape("; anywhere else, add one in your desktop's keyboard settings that runs:")
            : GTK.escape("To set up a keyboard shortcut in your desktop's keyboard settings, add one that runs:")
        GTK.append(box, GTK.markupLabel(lead))
        GTK.append(box, copyableLine("", ShortcutInstaller.command, "", copyLabel: "Copy command"))
        return box
    }

    /// A line with a `copy`-able run in monospace and a button that copies it.
    /// `done` is what the button says afterwards; the next redraw restores it.
    private func copyableLine(_ before: String, _ copying: String, _ after: String,
                              copyLabel: String) -> GTK.Widget {
        let row = GTK.horizontalBox(spacing: 8)
        let label = GTK.markupLabel(GTK.escape(before) + "<tt>" + GTK.escape(copying) + "</tt>"
                                    + GTK.escape(after))
        gtk_widget_set_hexpand(label, 1)
        gtk_label_set_xalign(vv_label(label), 0)
        GTK.append(row, label)
        let text = copying
        let button = gtk_button_new_with_label(copyLabel)!
        gtk_widget_set_valign(button, GTK_ALIGN_CENTER)
        GTK.onSignal(UnsafeMutableRawPointer(button), "clicked") { [weak self] in
            guard let self else { return }
            GTK.setClipboardText(self.composer, text)
            gtk_button_set_label(vv_button(button), "Copied")
        }
        GTK.append(row, button)
        return row
    }

    /// The panel's stylesheet, with the thread scaled by the shared `textScale`
    /// preference.
    ///
    /// One rule on the thread container is enough: GTK's `em` is relative to the
    /// parent's size, and every `size="small"` in the Pango markup is relative to its
    /// label, so headings, trails and citations all scale together. The composer and
    /// header keep the system size, as on macOS. The preference arrives clamped;
    /// `String(format:)` writes the decimal point the CSS parser expects whatever the
    /// user's locale.
    static func stylesheet(textScale: Double) -> String {
        return """
            .thread { font-size: \(String(format: "%.2fem", textScale)); }
            .question { font-size: 1.05em; }
            .composer { border: 1px solid alpha(currentColor, 0.2); border-radius: 8px; }
            .composer:focus-within { border-color: @theme_selected_bg_color; }
            .composer textview { min-height: 3.2em; }
            .level:checked { font-weight: bold; }
            .answer-code { background: alpha(currentColor, 0.07); border-radius: 6px; padding: 8px 10px; }
            .answer-quote { border-left: 3px solid alpha(currentColor, 0.25); padding-left: 10px; }
            .status { font-weight: normal; }
            .storage-warning { font-size: 0.9em; }
            .suggestion { padding: 3px 8px; min-height: 0; font-weight: normal; }
            .suggestion-offered { background: alpha(currentColor, 0.12); }
            .level { padding: 2px 8px; font-size: 0.9em; }
            """
    }
}
#endif
