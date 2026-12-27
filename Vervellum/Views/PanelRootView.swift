import SwiftUI
import AppKit

/// Everything inside the panel: header, thread, composer.
///
/// The layout is fixed-header / scrolling-middle / fixed-composer, and that shape is
/// load-bearing. A research answer can run to several screens, but the two things the
/// user always needs — what is happening now, and where to type next — must never
/// scroll away.
struct PanelRootView: View {

    /// Read from the preference rather than the environment.
    ///
    /// This view is the one that *publishes* the panel-wide value, and `.environment`
    /// only reaches descendants — a view's own `@Environment` resolves against what its
    /// parent injected, which here is the unscaled default. Reading it back would have
    /// left this body's own chrome (the notices, the model chip) fixed at 1.0 while
    /// everything below it scaled: the exact bug this change exists to remove. The
    /// nested views below keep their `@Environment` reads, because they are descendants.
    private var textScale: Double { preferences.textScale }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ObservedObject var engine: ResearchEngine
    @ObservedObject var store: ThreadStore
    @ObservedObject var preferences: Preferences
    private let secrets: SecretStore

    var onOpenSettings: () -> Void
    var onClose: () -> Void

    init(engine: ResearchEngine,
         store: ThreadStore,
         preferences: Preferences,
         secrets: SecretStore = KeychainStore(),
         onOpenSettings: @escaping () -> Void,
         onClose: @escaping () -> Void) {
        self.engine = engine
        self.store = store
        self.preferences = preferences
        self.secrets = secrets
        self.onOpenSettings = onOpenSettings
        self.onClose = onClose
        // The same Keychain read `refreshConfiguredState` does, made once up
        // front: without it the very first frame claims "not configured" to a
        // configured user and corrects itself one beat later.
        _configurationProblems = State(initialValue: ProviderReadiness.problems(
            settings: preferences.providerSettings,
            level: preferences.researchLevel,
            secrets: secrets))
    }

    @State private var draft = ""
    /// What is attached to the question being typed, bytes and all.
    ///
    /// Held here rather than written to disk as it arrives, because a question that is
    /// still being typed has no turn to refer to it — see `PendingAttachment`. It is
    /// cleared exactly where the draft is: a question that was taken has taken these
    /// with it, and one that was refused keeps both.
    @State private var attachments: [PendingAttachment] = []
    @State private var showsHistory = false
    @State private var panelVisible = false
    /// Markdown shown above the thread in place of a turn — `/help`, and the `/model`
    /// listing. One slot rather than a flag per command: they are mutually exclusive by
    /// nature (each replaces the last), and Escape has one thing to back out of.
    @State private var notice: String?
    /// How many credential-shaped spans were removed from seeded text, if any.
    @State private var redactionNote: Int?
    /// Set when a question could not be queued because the queue was full. Cleared by
    /// the next submission, so it never outlives the situation it describes.
    @State private var queueFullNote = false
    /// Earlier questions, newest first, for ↑/↓ recall in the composer.
    @State private var recallIndex: Int?
    /// The text the recall walk last put in the composer.
    ///
    /// The walk has to survive a draft change, or ↑ could not move through the list.
    /// It must not survive an *edit*: a reader who corrects a recalled question and
    /// presses ↑ again expects the correction to stay, not to be replaced by the next
    /// question. Comparing the draft against this is the whole rule — a draft that no
    /// longer equals it is an edit, and an edit ends the walk. `recall` writes both in
    /// the same transaction, so the change that puts a question on screen is not itself
    /// read as an edit.
    @State private var recalledDraft: String?

    /// Which command in the completion list the keyboard has highlighted, if any.
    ///
    /// Starts nil, and typing returns it to nil — but nil no longer means *nothing is
    /// highlighted*. The list now offers its first row on its own (see
    /// `effectiveCompletionIndex`); this holds the row the reader walked to instead.
    @State private var completionIndex: Int?

    /// Whether the reader stepped out of the list — ↑ off the top, or Escape.
    ///
    /// Needed only because the list offers a row by itself: without it, leaving would
    /// clear `completionIndex` and the offer would immediately put the highlight back,
    /// so the one exit a reader is most likely to take by accident would do nothing.
    /// Typing anything clears it, because the list that was left no longer exists.
    @State private var completionDismissed = false

    /// The row the pointer is over, kept apart from the keyboard's choice.
    ///
    /// One index for both meant leaving the list with the mouse cleared a highlight the
    /// arrow keys had put there — a trackpad brushed on the way past, and Return quietly
    /// went back to declining the half-typed command. The pointer still wins while it is
    /// inside the list, so the two can never disagree about what Return would take; it
    /// just no longer destroys the other one's answer on the way out.
    @State private var hoverIndex: Int?

    /// The row the reader chose, by pointer or by arrow key. Nil when they have chosen
    /// nothing — which is not the same as nothing being highlighted.
    private var explicitCompletionIndex: Int? { hoverIndex ?? completionIndex }

    /// What is highlighted: the reader's own choice, or the row the list offers when
    /// they have not made one. The rule is `ComposerCommand.offeredRowIndex`, which
    /// holds the reasoning and the tests; this is the view's three pieces of state
    /// handed to it.
    ///
    /// The offer itself is not announced, and that is a decision rather than an
    /// oversight. It appears at `/d` and stays through `/de` and `/dee`, while the row
    /// it points at changes under it as the list narrows — so a once-per-word
    /// announcement would name a command the reader has already typed past, and a
    /// per-keystroke one would talk over the character echo. What Return will take is
    /// spoken by `announceSelection` the moment the reader arrows to a row, and by the
    /// row's own `.isSelected` trait when the VoiceOver cursor reaches it. The two
    /// moments that *do* change what Return means are both spoken already: leaving the
    /// list, and taking a row — `submitFromComposer` says "Selected /deep-rounds"
    /// after Return fills the field, so the completion is never the silent step.
    private var effectiveCompletionIndex: Int? {
        ComposerCommand.offeredRowIndex(explicit: explicitCompletionIndex,
                                        isDismissed: completionDismissed,
                                        draft: draft,
                                        completions: visibleCompletions)
    }

    /// Whether the thread is scrolled to its end. Streams auto-scroll only while
    /// pinned, so reading back during an answer is never undone by the next token.
    @State private var isPinnedToBottom = true

    /// The measured width of the composer's row, once layout has run.
    @State private var composerRowWidth: CGFloat?

    /// Measure wrapped text at the width left by the controls actually on screen.
    enum ComposerControls: Int {
        case ask = 1
        case askAndStop = 2
    }

    private static let composerButtonSide: CGFloat = 24

    static func composerTextWidth(rowWidth: CGFloat, controls: ComposerControls) -> CGFloat {
        rowWidth - CGFloat(controls.rawValue) * (composerButtonSide + PanelTheme.Space.small)
    }

    /// Whether the research-level list is open above the composer. See `levelPicker`,
    /// and `backOut` for where it sits in what Escape undoes.
    @State private var showsLevelPicker = false

    /// Provider problems for the selected research level, sampled rather than computed.
    ///
    /// Checking this needs a Keychain read, and a computed property would perform one
    /// on **every** SwiftUI render — which during a streamed answer is many times a
    /// second. It is refreshed when the panel is summoned, after Settings closes, and
    /// when the selected research level changes — the only moments it can change.
    @State private var configurationProblems: [String]

    var body: some View {
        VStack(spacing: 0) {
            PanelHeaderView(
                title: engine.thread.title,
                isRunning: engine.isRunning,
                showsHistory: $showsHistory,
                onNewThread: newThread,
                onStop: { engine.cancel() },
                onOpenSettings: onOpenSettings,
                onClose: onClose)

            Divider().overlay(PanelTheme.Palette.hairline)

            if showsHistory {
                HistoryView(store: store,
                            runningIDs: engine.runningThreadIDs,
                            onOpen: openThread,
                            onDelete: deleteThread,
                            onClose: { showsHistory = false })
            } else {
                thread
            }

            Divider().overlay(PanelTheme.Palette.hairline)
            composer
        }
        .background(PanelBackground())
        .clipShape(RoundedRectangle(cornerRadius: PanelTheme.Radius.panel, style: .continuous))
        // The text-size preference, published to the whole panel from one place. Every
        // view reads it out of the environment instead of being handed it, so a new one
        // cannot quietly render at a fixed size the setting does not move — which is how
        // the setting came to move the answer prose and nothing else.
        .environment(\.panelTextScale, preferences.textScale)
        // The research-the-selection shortcut drops the frontmost app's selection
        // into the composer. It arrives as a notification because the panel's SwiftUI
        // tree is built once and reused, so there is no initializer to pass it to.
        .onReceive(NotificationCenter.default.publisher(for: .vervellumSeedComposer)) { note in
            guard let text = note.userInfo?["text"] as? String, !text.isEmpty else { return }
            showsHistory = false
            notice = nil
            // Appended, not replaced: a user who typed half a question and then hit
            // the selection shortcut meant to add to it.
            draft = draft.isEmpty ? text : draft + "\n\n" + text
            redactionNote = (note.userInfo?["redactions"] as? Int).flatMap { $0 > 0 ? $0 : nil }
            // A question handed back from the queue brings what was attached to it. The
            // bytes of a pasted screenshot exist nowhere else, so returning the words
            // alone would be the one part of a Stop that could not be undone.
            if let returned = note.userInfo?["attachments"] as? [PendingAttachment] {
                receive(AttachmentIntake.Outcome(accepted: returned), restoring: true)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .vervellumPanelDidShow)) { _ in
            panelVisible = true
            refreshConfiguredState()
        }
        .onChange(of: showsHistory) { _, shown in
            // History's search field took first responder while it was open; on
            // close the composer claims it back, unless the whole panel is hiding.
            if !shown && panelVisible {
                DispatchQueue.main.async {
                    guard panelVisible else { return }
                    NotificationCenter.default.post(name: .vervellumComposerShouldClaimFocus,
                                                    object: nil)
                }
            }
        }
        // Also on first build: the panel is constructed and shown in the same turn, so
        // without this the very first frame renders the not-configured state even for a
        // configured user.
        .onAppear(perform: refreshConfiguredState)
        // Reset the transient sub-views when the panel goes away, so the next summon
        // opens on the thread rather than wherever the user happened to be. The draft
        // is deliberately kept — a half-typed question should survive a dismissal.
        .onReceive(NotificationCenter.default.publisher(for: .vervellumPanelWillHide)) { _ in
            panelVisible = false
            showsHistory = false
            notice = nil
            recallIndex = nil
        }
        // Opening Settings returns immediately, so refreshing there would sample the
        // state before the user had typed anything. The window tells us when it closes.
        .onReceive(NotificationCenter.default.publisher(for: .vervellumSettingsDidClose)) { _ in
            refreshConfiguredState()
            // Delete All and history off/on erase stored threads. Release the open
            // copy too; archive tombstones also reject any late runner snapshots.
            if store.isHistoryEnabled, !engine.thread.isEmpty,
               !store.library.threads.contains(where: { $0.id == engine.thread.id }) {
                engine.startNewThread()
                recallIndex = nil
            }
        }
        // Command shortcuts raised by the panel window. See `PanelCommand`.
        .onReceive(NotificationCenter.default.publisher(for: .vervellumPanelCommand)) { note in
            guard let raw = note.userInfo?["command"] as? String,
                  let command = PanelCommand(rawValue: raw) else { return }
            switch command {
            case .escape: backOut()
            // Through the composer's own submit, not straight to `submit`: this is a key
            // that sends a question, and the rule beside `onSubmit` is that whatever key
            // sends a question is the key that takes the highlighted command. With
            // nothing highlighted it falls through to `submit` — which is not what it
            // used to do either, since `submit` now declines a half-typed command rather
            // than asking it. Both changes are this branch's, and both are the point.
            case .submit: submitFromComposer()
            case .newThread: newThread()
            case .toggleHistory: showsHistory.toggle()
            case .openSettings:
                onOpenSettings()
            case .stop: engine.cancel()
            case .scrollToTop: scrollToEdge(top: true)
            case .scrollToBottom: scrollToEdge(top: false)
            }
        }
    }

    // MARK: Thread

    /// Holds the thread's scroll proxy so panel commands (⌘↑/⌘↓) can scroll it. A
    /// reference box rather than a stored property on the view: `body` is a computed
    /// property, so `self` is immutable there and a `var` cannot be assigned from the
    /// reader's closure; and `@State` would re-invalidate the view on every render, a
    /// loop. Nothing in `body` reads the box — the command handler does, outside any
    /// render pass.
    private final class ScrollProxyBox {
        var proxy: ScrollViewProxy?
    }
    private let scrollProxyBox = ScrollProxyBox()

    private var thread: some View {
        ScrollViewReader { proxy in
            scrollProxyBox.proxy = proxy
            return ScrollView {
                // Keep row lifetimes stable while scrolling. LazyVStack repeatedly
                // changes item phases for these variable-height AppKit-backed rows;
                // the resulting view-graph churn can occupy the main loop forever.
                // Finished turns still skip body updates through `.equatable()` below.
                VStack(alignment: .leading, spacing: PanelTheme.Space.section) {
                    if engine.thread.isEmpty && notice == nil {
                        EmptyStateView(configurationProblems: configurationProblems,
                                       searches: preferences.researchLevel.searches,
                                       submitOnReturn: preferences.submitOnReturn,
                                       summonShortcut: preferences.summonHotkey.displayString,
                                       onOpenSettings: onOpenSettings,
                                       onSeedComposer: { draft = $0 })
                            .padding(.top, PanelTheme.Space.section)
                    }
                    if let notice {
                        MarkdownBody(markdown: notice,
                                     sources: [], scale: preferences.textScale)
                            .padding(.top, PanelTheme.Space.medium)
                    }
                    ForEach(engine.thread.turns) { turn in
                        // `.equatable()` is what keeps a long thread usable: without it
                        // every turn re-renders on every streamed snapshot, because the
                        // two callbacks below are new closures each time and SwiftUI
                        // therefore never finds a turn equal to its predecessor. See
                        // `TurnView`'s own docs for the whole story.
                        TurnView(turn: turn,
                                 showsProcessTrail: preferences.showProcessTrail,
                                 palette: PanelTheme.palette,
                                 onRetry: { engine.retry(turn.id) },
                                 onAskFollowup: askFollowup,
                                 onSeedComposer: seedComposer,
                                 attachmentData: { store.attachmentData(for: $0) })
                            .equatable()
                            .id(turn.id)
                    }
                    // A scroll anchor rather than scrolling to the last turn: the last
                    // turn's own id points at its *top*, so pinning to it would jump
                    // backwards every time the answer grew.
                    Color.clear.frame(height: 1).id(Self.bottomAnchor)
                }
                .padding(.horizontal, PanelTheme.Space.gutter)
                .padding(.vertical, PanelTheme.Space.large)
                // ⌘↑'s anchor is the padded content itself. A spacer row at the top
                // would push every thread down by the stack's spacing.
                .id(Self.topAnchor)
                // Observe the full scroll content, including its bottom anchor.
                .background(BottomSentinel { pinned in isPinnedToBottom = pinned })
            }
            .overlay(alignment: .bottom) {
                // Not only mid-stream: scrolled up in a long finished thread, the
                // pill is still the one-tap way back to the newest answer.
                if !isPinnedToBottom {
                    jumpToLatest(proxy)
                }
            }
            .animation(PanelTheme.Motion.disclosureAnimation(reduceMotion), value: isPinnedToBottom)
            .onChange(of: engine.thread.turns.last?.answer) { _, _ in
                guard isPinnedToBottom else { return }
                scrollToBottom(proxy)
            }
            .onChange(of: draft) { old, new in
                // An edit to a recalled question ends the walk before anything else,
                // so the next ↑ cannot replace what the reader just typed. A recall
                // writes `recalledDraft` in the same transaction as the draft, so the
                // change that puts a question on screen does not trip this.
                if recallIndex != nil, new != recalledDraft {
                    recallIndex = nil
                }
                // Any edit invalidates the highlight: the list is filtered by what has
                // been typed, so an index kept across a keystroke could point past the
                // end of the shorter list, or at a command the user has just filtered out.
                // Both of them: the pointer's row is an index into the same list.
                // And the list is a new list, so leaving the old one says nothing about
                // this one.
                //
                // Read before it is cleared: this is the edit that puts a dismissed
                // offer back, and the announcement is the only thing that says so.
                let wasDismissed = completionDismissed
                clearCompletionChoices(dismissed: false)
                announceListOpening(from: old, to: new, reopened: wasDismissed)
            }
            .onChange(of: engine.thread.turns.count) { _, _ in
                scrollToBottom(proxy)
            }
        }
    }

    private static let bottomAnchor = "vervellum.bottom"
    private static let topAnchor = "vervellum.top"

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        // Unanimated: an animated scroll re-targeted on every streamed token fights
        // itself and the text visibly judders.
        proxy.scrollTo(Self.bottomAnchor, anchor: .bottom)
    }

    /// ⌘↑/⌘↓: jump the transcript to an end.
    ///
    /// Animated, unlike the follow-scroll while an answer streams — this is a deliberate
    /// jump, not a token re-target. The sentinel observes the resulting scroll and updates
    /// the pin, so ⌘↑ mid-answer stops the auto-follow until the reader returns to the
    /// bottom, exactly as scrolling up by hand does.
    private func scrollToEdge(top: Bool) {
        guard !showsHistory, let proxy = scrollProxyBox.proxy else { return }
        withAnimation(PanelTheme.Motion.disclosureAnimation(reduceMotion)) {
            proxy.scrollTo(top ? Self.topAnchor : Self.bottomAnchor,
                           anchor: top ? .top : .bottom)
        }
    }

    /// The way back to the stream after scrolling up mid-answer. Tapping it scrolls,
    /// and the sentinel then re-pins, so follow mode resumes on its own.
    private func jumpToLatest(_ proxy: ScrollViewProxy) -> some View {
        Button {
            scrollToBottom(proxy)
        } label: {
            Label("Latest", systemImage: "arrow.down")
                .font(PanelTheme.Font.caption(textScale))
                .padding(.horizontal, PanelTheme.Space.medium)
                .padding(.vertical, PanelTheme.Space.small)
                .background(PanelTheme.Palette.accent,
                            in: Capsule(style: .continuous))
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .shadow(color: .black.opacity(0.25), radius: 6, y: 2)
        .padding(.bottom, PanelTheme.Space.small)
        .transition(reduceMotion ? .identity : .opacity.combined(with: .move(edge: .bottom)))
    }

    // MARK: Composer

    private var composer: some View {
        VStack(alignment: .leading, spacing: PanelTheme.Space.tight) {
            if let redactionNote {
                Label("\(redactionNote) credential-shaped value\(redactionNote == 1 ? "" : "s") "
                      + "removed from the text.",
                      systemImage: "eye.slash")
                    .font(PanelTheme.Font.caption(textScale))
                    .foregroundStyle(PanelTheme.Palette.verdict(.mixed))
                    .padding(.horizontal, PanelTheme.Space.small)
            }
            // The level chip is always shown; the model chip only when there is a choice
            // to make. That asymmetry is deliberate: a second model is a thing some
            // installs have, but every question is asked at *some* level, and a control
            // that appeared only once you had changed something would be a control
            // nobody discovers.
            HStack(spacing: PanelTheme.Space.small) {
                levelPicker
                if preferences.providerSettings.modelProfiles.count > 1 {
                    modelPicker
                }
                Spacer(minLength: 0)
            }
            if queueFullNote {
                Label("Up to \(ResearchEngine.maxQueued) questions can wait at once. "
                      + "Stop the run, or remove one below.",
                      systemImage: "exclamationmark.circle")
                    .font(PanelTheme.Font.caption(textScale))
                    .foregroundStyle(PanelTheme.Palette.verdict(.mixed))
                    .padding(.horizontal, PanelTheme.Space.small)
            }
            if !engine.queue.isEmpty {
                QueuedQuestionsView(queued: engine.queue) { engine.removeQueued($0) }
            }
            if !attachments.isEmpty {
                AttachedFilesView(attachments: attachments) { id in
                    // Named, like every other attachment transition: this one destroys
                    // bytes that are on no disk anywhere, and a reader who cannot see
                    // the chip vanish has only the button's own click to go on.
                    guard let removed = attachments.first(where: { $0.id == id }) else { return }
                    attachments.removeAll { $0.id == id }
                    announce("Removed \(removed.attachment.name)")
                }
            }
            // Inline rather than in a `.popover`, and that is not a style preference.
            // This panel is a non-activating `NSPanel` that floats over other apps'
            // full-screen windows; an `NSPopover` from one is a second window whose
            // focus behaviour there is exactly the kind of thing that works until
            // somebody runs it on a Space with a full-screen app. The composer already
            // opens a list upward for `/` completions, so this is the gesture the panel
            // has, in the place a reader already looks.
            if showsLevelPicker {
                LevelPickerView(selected: preferences.researchLevel,
                                settings: preferences.providerSettings) { level in
                    preferences.researchLevel = level
                    refreshConfiguredState()
                    showsLevelPicker = false
                    announce("Research level, \(level.displayName)")
                }
            }
            if let completions = visibleCompletions {
                CommandCompletionsView(completions: completions,
                                       selected: effectiveCompletionIndex,
                                       onHover: { hoverIndex = $0 }) { name in
                    accept(completion: name)
                }
            }
            HStack(alignment: .bottom, spacing: PanelTheme.Space.small) {
                ComposerView(text: $draft,
                             placeholder: placeholder,
                             submitOnReturn: preferences.submitOnReturn,
                             scale: preferences.textScale,
                             // Return takes the highlighted command when there is one,
                             // and otherwise asks. The send button below never takes a
                             // highlighted row — clicking is not a way to pick from a
                             // list — so on a half-typed command the two now differ on
                             // purpose: Return finishes the word; the button declines
                             // it and asks for the rest. The button is the gesture with
                             // no list in it.
                             //
                             // `onSubmit` is the user's submit gesture, not the Return
                             // key: with submit-on-Return off, ⌘Return is what reaches
                             // here. Whatever key sends a question is the key that
                             // takes the highlighted command.
                             onSubmit: { submitFromComposer() },
                             onArrow: moveThroughCompletionsOrHistory,
                             attachmentCount: attachments.count,
                             // Wrapped rather than passed by name: `receive` gained a
                             // second parameter with a default, and a function *value*
                             // in Swift carries no defaults — a bare `receive` here is
                             // `(Outcome, Bool) -> Void` and does not fit. This is the
                             // intake gesture, so the default is the one it wants.
                             onAttach: { receive($0) },
                             // The same rule the selection shortcut follows, and the
                             // same preference: a paste is the other way a key reaches
                             // the composer without being read.
                             redactPastedText: preferences.redactSecrets,
                             onPastedTextRedacted: { redactionNote = $0 })
                    // The composer's height for its content, laid out at the width the
                    // row will actually give it: the measured row width minus what the
                    // send button and its spacing take. Measured rather than derived
                    // from the panel-width preference, which is unclamped while
                    // PanelPlacement clamps the real panel on a small display or a
                    // Stage Manager slice — a height computed against a width that no
                    // longer exists wraps the field a line too early. The estimate only
                    // bridges the first frame, before any layout has happened.
                    .frame(height: ComposerView.height(
                        for: draft,
                        width: Self.composerTextWidth(
                            rowWidth: composerRowWidth ?? estimatedComposerRowWidth,
                            controls: engine.isRunning ? .askAndStop : .ask),
                        scale: preferences.textScale))

                // Stop and Ask are both live during a run, side by side, because both
                // are now reachable: the composer stays editable, so a question typed
                // mid-run has somewhere to go. One button that changed meaning would
                // make Stop unreachable the moment anything was typed.
                if engine.isRunning {
                    CircularComposerButton(symbol: "stop.fill",
                                           tint: PanelTheme.Palette.verdict(.contradicted),
                                           help: "Stop the research (⌘.)",
                                           action: { engine.cancel() })
                }
                CircularComposerButton(symbol: "arrow.up",
                                       tint: PanelTheme.Palette.accent,
                                       help: askDisabledHelp
                                           ?? (engine.isRunning ? "Ask next" : "Ask"),
                                       isEnabled: isAskable,
                                       action: { submit(draft) })
            }
            // Measured on the row, not the composer: the composer's own width already
            // excludes the send button, and subtracting the reservation from it too
            // would under-estimate and wrap early — the very bug this fixes.
            .background(GeometryReader { geometry in
                Color.clear.onAppear { composerRowWidth = geometry.size.width }
                    .onChange(of: geometry.size.width) { _, width in
                        composerRowWidth = width
                    }
            })
        }
        .padding(.horizontal, PanelTheme.Space.medium)
        .padding(.vertical, PanelTheme.Space.small)
    }

    /// Width the composer's row should have, per the width preference — used only
    /// until real geometry arrives. Same arithmetic the row itself applies.
    private var estimatedComposerRowWidth: CGFloat {
        preferences.panelWidth - PanelTheme.Space.medium * 2
    }

    /// Whether the draft is something to send.
    ///
    /// Blank is the obvious case. A slash word still being typed is the other: Return
    /// declines it rather than spending a request on `/h`, and a send button that did
    /// spend one would make the same text mean two different things depending on
    /// whether the user reached for the mouse. Disabled rather than silently ignored,
    /// because a button can show the state and a key press cannot.
    private var isAskable: Bool {
        !isDraftBlank && !ComposerCommand.isHalfTypedCommand(draft)
    }

    /// Why the send button is dim, when it is dim for something the reader can fix.
    ///
    /// The same sentence `submit` speaks, deliberately: grey says a button is off, never
    /// what would turn it on, and a reader who cannot hear the announcement is exactly
    /// the one left looking at it.
    ///
    /// Two reasons now. An attachment is not a question — the planner searches the words
    /// and the answer is written to them — so a composer holding a screenshot and no
    /// text cannot be sent. That was true before this and said nothing: the chip
    /// appeared, the button went dim, and the one thing the reader had just done was
    /// apparently the thing that broke it.
    private var askDisabledHelp: String? {
        if isDraftBlank, !attachments.isEmpty { return Self.questionlessCopy }
        guard !isDraftBlank, ComposerCommand.isHalfTypedCommand(draft) else { return nil }
        return Self.unfinishedCommandCopy
    }

    /// Said twice — once to the eye as a tooltip, once to VoiceOver from `submit` — and
    /// the comment there already promised they were the same sentence. Now they are.
    private static let unfinishedCommandCopy = "Finish the command name"
    /// The other reason the send button is dim, said in the same two places — and, since
    /// the GTK composer refuses the same gesture for the same reason, from Core.
    private static let questionlessCopy = AttachmentIntake.questionlessMessage
    /// Spoken by both ways out of the list — Escape, and ↑ off the top. Named because
    /// two literals for one transition is how a screen reader ends up describing the
    /// same thing two ways after somebody tunes the wording at one of them.
    private static let leftCommandListCopy = "Left the command list"

    private var isDraftBlank: Bool {
        draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The placeholder says what a question typed *now* will do. "Researching…" used to
    /// describe the panel's state, which was accurate and useless: the field was
    /// disabled, so there was nothing the reader could act on.
    private var placeholder: String {
        guard engine.isRunning else { return "Ask anything — / for commands" }
        return engine.queue.isEmpty ? "Ask a follow-up — it runs next" : "Ask another — it joins the queue"
    }

    /// One round composer button, styled once so Stop and Ask match.
    private struct CircularComposerButton: View {

        @Environment(\.panelTextScale) private var textScale
        let symbol: String
        let tint: Color
        let help: String
        var isEnabled = true
        var action: () -> Void

        var body: some View {
            Button(action: action) {
                Image(systemName: symbol)
                    .font(PanelTheme.Font.at(11, textScale, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: PanelRootView.composerButtonSide,
                           height: PanelRootView.composerButtonSide)
                    .background(tint, in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(!isEnabled)
            .opacity(isEnabled ? 1 : 0.35)
            .help(help)
            .accessibilityLabel(help)
            .padding(.bottom, 3)
        }
    }

    /// The questions waiting their turn, each removable.
    ///
    /// Shown rather than merely counted: a question the user typed and can no longer
    /// see is a question they will type again, and one they cannot withdraw is a
    /// provider request they cannot call off.
    private struct QueuedQuestionsView: View {

        @Environment(\.panelTextScale) private var textScale
        let queued: [ResearchEngine.QueuedQuestion]
        var onRemove: (UUID) -> Void

        var body: some View {
            VStack(alignment: .leading, spacing: PanelTheme.Space.tight) {
                ForEach(queued) { item in
                    HStack(spacing: PanelTheme.Space.small) {
                        Image(systemName: "clock")
                            .font(PanelTheme.Font.at(9, textScale))
                            .foregroundStyle(PanelTheme.Palette.tertiaryText)
                        Text(item.question)
                            .font(PanelTheme.Font.caption(textScale))
                            .foregroundStyle(PanelTheme.Palette.secondaryText)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 0)
                        // The level each waiting question will run at. The queue can
                        // hold questions asked at different levels — the chip moves, and
                        // a typed command overrides it for one question — so a row that
                        // named only the question would leave the reader unable to tell
                        // which of three waiting questions is the expensive one. It used
                        // to show a "/direct" prefix, which said this for one level out
                        // of four.
                        Text(item.mode.displayName)
                            .font(PanelTheme.Font.at(9, textScale))
                            .foregroundStyle(PanelTheme.Palette.tertiaryText)
                        if !item.attachments.isEmpty {
                            // Asking clears the chips, and a queued question's files are
                            // then invisible for the whole wait — so the one question
                            // carrying the screenshot looks like the two that are not,
                            // and the only way to find out is to let it run.
                            Label("\(item.attachments.count)", systemImage: "paperclip")
                                .font(PanelTheme.Font.at(9, textScale))
                                .foregroundStyle(PanelTheme.Palette.tertiaryText)
                                .help(item.attachments.map(\.attachment.name).joined(separator: ", "))
                                .accessibilityLabel("\(item.attachments.count) "
                                    + "attachment\(item.attachments.count == 1 ? "" : "s")")
                        }
                        Button { onRemove(item.id) } label: {
                            Image(systemName: "xmark")
                                .font(PanelTheme.Font.at(8, textScale, weight: .semibold))
                                .foregroundStyle(PanelTheme.Palette.tertiaryText)
                                // A frame before the shape, because `contentShape` makes
                                // the *label's* bounds hittable — and an 8-point glyph's
                                // bounds are about ten points square. That is a fiddly
                                // target for a gesture whose whole meaning is "not this
                                // one", in a stack where the neighbouring row is a
                                // different question. Scaled with the text, so it stays
                                // wider than the mark at every size.
                                .frame(width: 16 * textScale, height: 16 * textScale)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Remove this waiting question")
                        .accessibilityLabel("Remove the waiting question")
                    }
                    .padding(.horizontal, PanelTheme.Space.small)
                    .padding(.vertical, 3)
                    .background(PanelTheme.Palette.chipFill,
                                in: RoundedRectangle(cornerRadius: PanelTheme.Radius.chip,
                                                     style: .continuous))
                }
            }
            // `.contain` for the reason the attachment stack needs it: a `VStack` is not
            // an accessibility element, so the label below was read by nobody.
            .accessibilityElement(children: .contain)
            .accessibilityLabel("\(queued.count) question\(queued.count == 1 ? "" : "s") waiting")
        }
    }

    /// What is attached to the question being typed, one row each.
    ///
    /// Deliberately the same chip as a waiting question: both are things the composer is
    /// holding on the user's behalf, and both are removed the same way.
    private struct AttachedFilesView: View {

        @Environment(\.panelTextScale) private var textScale
        let attachments: [PendingAttachment]
        var onRemove: (UUID) -> Void

        var body: some View {
            VStack(alignment: .leading, spacing: PanelTheme.Space.tight) {
                ForEach(attachments) { item in
                    HStack(spacing: PanelTheme.Space.small) {
                        Image(systemName: item.attachment.kind == .image ? "photo" : "doc.text")
                            .font(PanelTheme.Font.at(9, textScale))
                            .foregroundStyle(PanelTheme.Palette.tertiaryText)
                        Text(item.attachment.name)
                            .font(PanelTheme.Font.caption(textScale))
                            .foregroundStyle(PanelTheme.Palette.secondaryText)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            // Middle truncation keeps both ends of a name and loses the
                            // part that usually tells two screenshots apart. Hover is
                            // where the whole of it lives, the way it already does for
                            // the remove button beside it.
                            .help(item.attachment.name)
                        // The size, because an attachment is about to be sent to a
                        // provider that charges for it, and "1.4 MB" is the difference
                        // between a screenshot and a photograph nobody meant to send.
                        Text(item.attachment.sizeDescription)
                            .font(PanelTheme.Font.caption(textScale))
                            .foregroundStyle(PanelTheme.Palette.tertiaryText)
                        Spacer(minLength: 0)
                        Button { onRemove(item.id) } label: {
                            Image(systemName: "xmark")
                                .font(PanelTheme.Font.at(8, textScale, weight: .semibold))
                                .foregroundStyle(PanelTheme.Palette.tertiaryText)
                                // Sized past the glyph for the reason the queue's own
                                // remove button is, and here the neighbour is a different
                                // file rather than a different question.
                                .frame(width: 16 * textScale, height: 16 * textScale)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        // Named, like the label beside it. With several screenshots
                        // attached, "this attachment" is the one thing a pointer hovering
                        // over one ✕ of four cannot work out — and the reader using
                        // VoiceOver is already told which.
                        .help("Remove \(item.attachment.name)")
                        .accessibilityLabel("Remove \(item.attachment.name)")
                    }
                    .padding(.horizontal, PanelTheme.Space.small)
                    .padding(.vertical, 3)
                    .background(PanelTheme.Palette.chipFill,
                                in: RoundedRectangle(cornerRadius: PanelTheme.Radius.chip,
                                                     style: .continuous))
                }
            }
            // `.contain` rather than a bare label: a `VStack` is not an accessibility
            // element, so the label below was being read by nobody. Combining would have
            // made it one at the cost of hiding every chip's own Remove button inside it;
            // containing keeps the children reachable and gives the group a name to
            // arrive at.
            .accessibilityElement(children: .contain)
            .accessibilityLabel("\(attachments.count) attachment\(attachments.count == 1 ? "" : "s")")
        }
    }

    /// The chip that says how hard the next question will look things up, and opens the
    /// list that explains the four levels.
    ///
    /// A list of its own rather than a `Menu` like `modelPicker` below, because the brief
    /// this answers is "show some kind of explanation for the mode" and a menu cannot: an
    /// `NSMenuItem` is one line of text, so the summary would have to go in a tooltip —
    /// unreachable from the keyboard, unread by VoiceOver until the pointer lands — or
    /// be crushed onto the title line. Four two-line rows also give the group rules
    /// somewhere to live, and those rules are half of what the control is for: see
    /// `ResearchLevel` for why `No search` and `Agent loop` sit apart from the two rungs
    /// in the middle.
    private var levelPicker: some View {
        Button { showsLevelPicker.toggle() } label: {
            HStack(spacing: PanelTheme.Space.tight) {
                // `slider.horizontal.3` rather than one of the `dial`/`gauge` symbols:
                // it has existed since macOS 11, and the deployment target here is 14.
                Image(systemName: "slider.horizontal.3")
                    .font(PanelTheme.Font.at(9, textScale))
                Text(preferences.researchLevel.displayName)
                    .font(PanelTheme.Font.caption(textScale))
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(PanelTheme.Font.at(7, textScale))
            }
            .foregroundStyle(PanelTheme.Palette.secondaryText)
            .padding(.horizontal, PanelTheme.Space.small)
            .padding(.vertical, 2)
            .background(PanelTheme.Palette.chipFill,
                        in: RoundedRectangle(cornerRadius: PanelTheme.Radius.chip,
                                             style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("How hard the next question looks things up (/\(preferences.researchLevel.command))")
        .accessibilityLabel("Research level, \(preferences.researchLevel.displayName)")
        .accessibilityHint("Choose how hard the next question looks things up")
        .accessibilityAddTraits(showsLevelPicker ? .isSelected : [])
    }

    /// Which provider answers the next question, changed where the question is typed.
    ///
    /// Shown only when there is more than one to choose between: with a single provider
    /// the control offers no choice, and the model that answered is already recorded on
    /// every turn. `/model` reaches the same setting from the keyboard.
    private var modelPicker: some View {
        Menu {
            ForEach(preferences.providerSettings.modelProfiles) { profile in
                Button {
                    var settings = preferences.providerSettings
                    settings.selectedModelID = profile.id
                    commitProviderChange(settings)
                } label: {
                    if profile.id == preferences.providerSettings.selectedModel?.id {
                        Label(profile.displayName, systemImage: "checkmark")
                    } else {
                        Text(profile.displayName)
                    }
                }
            }
        } label: {
            HStack(spacing: PanelTheme.Space.tight) {
                Image(systemName: "cpu")
                    .font(PanelTheme.Font.at(9, textScale))
                Text(preferences.providerSettings.selectedModel?.displayName ?? "No model")
                    .font(PanelTheme.Font.caption(textScale))
                    .lineLimit(1)
            }
            .foregroundStyle(PanelTheme.Palette.secondaryText)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.visible)
        .fixedSize()
        .padding(.horizontal, PanelTheme.Space.small)
        .help("The provider the next question is asked with (/model)")
        .accessibilityLabel("Model provider")
    }

    private struct CommandCompletionsView: View {

        @Environment(\.panelTextScale) private var textScale
        let completions: [ComposerCommand.Entry]
        /// The highlighted row — the pointer's while it is inside, otherwise the
        /// keyboard's — or nil while the user is still typing.
        var selected: Int?
        /// Pointing at a row highlights it, so the mouse and the arrow keys cannot
        /// disagree about which command Return would take. Reports the *pointer's* row
        /// only; the caller keeps the keyboard's separately, so leaving the list hands
        /// the highlight back rather than throwing it away.
        var onHover: (Int?) -> Void = { _ in }
        var onSelect: (String) -> Void

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(completions.enumerated()), id: \.element.id) { index, command in
                    Button { onSelect(command.name) } label: {
                        HStack(spacing: PanelTheme.Space.small) {
                            Text("/\(command.name)")
                                .font(PanelTheme.Font.citation(textScale))
                                .foregroundStyle(PanelTheme.Palette.accent)
                            Text(command.summary)
                                .font(PanelTheme.Font.at(11, textScale))
                                .foregroundStyle(PanelTheme.Palette.secondaryText)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, PanelTheme.Space.small)
                        .padding(.vertical, 3)
                        .background(index == selected
                            ? PanelTheme.Palette.accent.opacity(0.18)
                            : Color.clear)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    // On the button, not on the label inside it. A `Button` folds its
                    // label's children into one element, and a trait applied in there is
                    // carried up only as an implementation detail — `.isSelected` is the
                    // one this list cannot afford to lose, since it is the whole reason
                    // the highlight means anything to VoiceOver. The highlight was colour
                    // alone before, which said nothing about which command Return takes.
                    .accessibilityAddTraits(index == selected ? .isSelected : [])
                    // Says what activation actually does. Several of these commands take
                    // an argument, so a row fills the field rather than running it —
                    // which is not what "button named /clear" would lead you to expect if
                    // you could not see the trailing space appear.
                    .accessibilityHint("Fills the composer with this command")
                    // Claims only. A row that clears on exit can wipe the highlight the
                    // pointer has just moved onto, because the leaving row's exit and the
                    // entering row's enter are separate tracking events with no
                    // guaranteed order — and an exiting row cannot know it was superseded.
                    .onHover { inside in if inside { onHover(index) } }
                }
            }
            .padding(.vertical, PanelTheme.Space.tight)
            // A group rather than a pile of buttons: without this, arriving here by
            // VoiceOver gives no sense of having entered anything, and the rows' hints
            // are the only clue what they are.
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Command completions")
            // The container is the reliable "the mouse left" signal: its hover stays true
            // over any row and over the padding between them, so moving between rows
            // never clears while leaving the list always does. What that clears is the
            // pointer's claim alone — a keyboard highlight underneath it survives.
            .onHover { inside in if !inside { onHover(nil) } }
            .background(PanelTheme.Palette.cardFill,
                        in: RoundedRectangle(cornerRadius: PanelTheme.Radius.card, style: .continuous))
        }
    }

    // MARK: Actions

    private func submit(_ text: String) {
        // A half-typed command on screen — `/h` under `history` and `help` — is a command
        // being chosen, and `parse` would send it to the model as a question, spending a
        // real request on a typo. Declining keeps the text so the next keystroke finishes
        // the word, which is what a bare level word already does below.
        //
        // Here rather than beside the Return key, because Return is not the only way in:
        // the panel's own submit shortcut calls this directly, and so would anything
        // added later. The send button knows the rule too, but only so it can grey itself
        // out — a button can show the state, and this is where the state is enforced.
        guard !ComposerCommand.isHalfTypedCommand(text) else {
            // A dead key is indistinguishable from a broken one, and the greyed-out send
            // button is not where a reader's eyes are when they press Return. Both, then:
            // the notice for anyone looking at the panel, the announcement for anyone
            // who is not. Cleared by Escape like every other notice.
            notice = Self.unfinishedCommandCopy
            announce(Self.unfinishedCommandCopy)
            return
        }
        // And an attachment with nothing to ask about it. `parse` answers nil for an
        // empty question, so Return did nothing at all — the same dead key the guard
        // above exists to prevent, reached by the gesture this panel just learned.
        // Asked of `text` rather than the draft: a suggested follow-up is submitted
        // straight from the button while the composer is empty, and it is a question.
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || attachments.isEmpty else {
            notice = Self.questionlessCopy
            announce(Self.questionlessCopy)
            return
        }
        recallIndex = nil
        redactionNote = nil
        queueFullNote = false
        switch ComposerCommand.parse(text) {
        case .none:
            return
        case .ask(let question, let level):
            if let message = AttachmentIntake.submissionNotice(for: attachments) {
                notice = message
                announce(message)
                return
            }
            notice = nil
            // The composer is live while the history list and the level list are open,
            // and a question asked from there must not run invisibly behind either. The
            // level list is the more likely of the two to be left open, since the chip
            // that opens it sits one click from the composer at all times.
            showsHistory = false
            showsLevelPicker = false
            // A typed level is this question's alone and leaves the chip where it is;
            // nil means "whatever the chip says", which `ask` resolves. The reasoning is
            // on `ComposerCommand.ask`.
            handle(engine.ask(question, mode: level, attachments: attachments))
        case .newThread:
            draft = ""
            showsLevelPicker = false
            newThread()
        case .openHistory:
            draft = ""
            showsHistory = true
        case .openSettings:
            draft = ""
            onOpenSettings()
        case .copyLastAnswer:
            draft = ""
            engine.flushProgress()
            guard let last = engine.thread.turns.last else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(last.transcript, forType: .string)
        case .showHelp:
            draft = ""
            notice = ComposerCommand.helpText
        case .selectModel(let name):
            draft = ""
            selectModel(named: name)
        }
    }

    /// `/model` — list the configured providers, or switch to one by name.
    ///
    /// The switch is a preference write, not panel state: the next turn reads its
    /// environment from `CorePreferences`, and a selection held only here would be
    /// forgotten the moment the panel was rebuilt.
    private func selectModel(named name: String) {
        var settings = preferences.providerSettings
        guard !name.isEmpty else {
            notice = ComposerCommand.modelListing(settings)
            return
        }
        guard settings.selectModel(named: name) else {
            notice = ComposerCommand.unknownModel(name, in: settings)
            return
        }
        guard commitProviderChange(settings) else { return }
        notice = ComposerCommand.modelListing(preferences.providerSettings)
    }

    /// Selection changes also rewrite the scalar downgrade mirror. They therefore use
    /// the same transaction as Settings: an orphaned fixed key from an older build must
    /// be deleted before the selected derived endpoint can become that mirror.
    @discardableResult
    private func commitProviderChange(_ settings: ProviderSettings) -> Bool {
        do {
            try preferences.commitProviderSettings(settings, secrets: secrets)
            refreshConfiguredState()
            return true
        } catch {
            notice = error.localizedDescription
            refreshConfiguredState()
            return false
        }
    }

    /// Takes what a paste or a drop turned out to be carrying.
    ///
    /// Anything refused is said once, in the panel's own notice line. A file that
    /// vanishes on being dropped is indistinguishable from a drop target that does not
    /// work, and the reader is owed the difference.
    ///
    /// The room check is repeated here even though `AttachmentIntake` already made it,
    /// because this is also where questions handed back from the queue arrive — three
    /// waiting questions can between them carry more attachments than one question may.
    /// `restoring` is what tells those two apart, and `AttachmentIntake.admitted` is
    /// where the difference between declining a file and destroying one is written down.
    private func receive(_ outcome: AttachmentIntake.Outcome, restoring: Bool = false) {
        var refusals = outcome.refusals
        let admitted = AttachmentIntake.admitted(existing: attachments.count,
                                                 incoming: outcome.accepted.count,
                                                 restoring: restoring)
        if let note = admitted.note { refusals.append(note) }
        attachments.append(contentsOf: outcome.accepted.prefix(admitted.taken))

        guard !refusals.isEmpty else {
            if admitted.taken > 0 {
                notice = nil
                // Split on `restoring` for the same reason the cap is: one of these is
                // something the user just did, and the other is something being given
                // back to them. A reader who pressed Stop and heard "Attached 2 files"
                // is told an action was performed that nobody performed — and this
                // announcement is the only place they learn what came back at all.
                //
                // "to the composer" rather than "with the question", because a Stop can
                // hand back several questions at once and `AppDelegate` flattens their
                // attachments into one outcome: the count here is of files, and nothing
                // on this side knows how many questions they came from.
                // Bound rather than defaulted: `arrival` cannot answer nil above a
                // count of zero, and `?? ""` would post an announcement carrying
                // nothing — which VoiceOver reads as an interruption saying nothing.
                if let arrived = arrival(admitted.taken, restoring: restoring) {
                    announce(arrived)
                }
            }
            return
        }
        // A blank line between them, not a newline. `notice` is drawn by `MarkdownBody`,
        // whose parser gathers consecutive lines into one paragraph — two sentences about
        // two different files are two statements, and the block parser is the thing that
        // has to be told so rather than an inline parsing option that happens to keep the
        // newline inside the single paragraph it was handed.
        let message = refusals.joined(separator: "\n\n")
        notice = message
        // Both halves, when both happened. A drop of three onto a question with room for
        // one takes one *and* says the rest were left out, and this branch is the one it
        // lands in — so announcing only the refusal told a reader who cannot see the
        // chips that nothing was attached. The notice itself stays the refusal alone: the
        // files that arrived are on screen, and the line beside the composer is for the
        // ones that did not.
        announce(arrival(admitted.taken, restoring: restoring)
            .map { "\($0). \(message)" } ?? message)
    }

    /// What just reached the composer, in the words the gesture earns — or nothing at
    /// all when nothing did.
    ///
    /// One function because there were two, and only one of them made the distinction.
    /// The branch above splits on `restoring` so a reader who pressed Stop is not told
    /// they attached something nobody attached; the branch below it — a restore that
    /// also went past the cap, which is the *only* way that branch is reached while
    /// restoring — went on saying "Attached" anyway, and then appended a sentence
    /// explaining that these came back from questions that were waiting. A distinction
    /// worth making is worth making on every path that can reach it.
    ///
    /// "to the composer" rather than "with the question", because a Stop can hand back
    /// several questions at once and `AppDelegate` flattens their attachments into one
    /// outcome: the count here is of files, and nothing on this side knows how many
    /// questions they came from.
    private func arrival(_ count: Int, restoring: Bool) -> String? {
        guard count > 0 else { return nil }
        guard restoring else { return "Attached \(count) file\(count == 1 ? "" : "s")" }
        return "\(count) attachment\(count == 1 ? "" : "s") came back to the composer"
    }

    /// Clears the composer only when the question was actually taken.
    ///
    /// A full queue keeps the text: emptying the field for a question that was refused
    /// is how you lose one, and the note beside the composer says what to do about it.
    private func handle(_ outcome: ResearchEngine.AskOutcome) {
        switch outcome {
        case .started, .queued:
            draft = ""
            // With the draft, for the same reason: the question that was taken took them
            // with it, and leaving them behind would attach the same screenshot to the
            // next question as well.
            attachments = []
        case .queueFull:
            queueFullNote = true
        case .ignored:
            break
        }
    }

    /// What Escape does, in the order a user expects to be able to undo things:
    /// leave the history list, then clear a draft and whatever is attached to it, then
    /// close the panel. Closing on the first press would throw away a half-typed
    /// question.
    private func backOut() {
        if effectiveCompletionIndex != nil {
            // Undoes the highlight before anything else, so Escape steps back out of the
            // command list without also throwing away the question being typed.
            //
            // Either index, because Return honours either: checking `completionIndex`
            // alone left Escape doing nothing visible on a row the *pointer* had
            // highlighted, and the next Return still accepted it. Splitting the two
            // indices is what made that possible, so this is the other half of it.
            clearCompletionChoices(dismissed: true)
            // Leaving the list changes what Return does, exactly as entering it did, and
            // a change of meaning nobody is told about is the thing the announcements on
            // the way in exist to prevent.
            announce(Self.leftCommandListCopy)
        } else if showsLevelPicker {
            // Above the history list and the draft for the same reason the completion
            // list is: it is the most recently opened thing, so it is the first one
            // Escape should take back.
            showsLevelPicker = false
        } else if showsHistory {
            showsHistory = false
        } else if notice != nil {
            notice = nil
        } else if !draft.isEmpty || !attachments.isEmpty {
            // Said, because it cannot be undone. Every other attachment transition here
            // announces itself, and this is the only one that destroys something: the
            // bytes of a pasted screenshot are on no disk anywhere, and Escape is a
            // reflex key — the third press closes the panel, so the first two are
            // pressed without looking.
            if !attachments.isEmpty {
                announce("Cleared \(attachments.count) "
                         + "attachment\(attachments.count == 1 ? "" : "s")"
                         + (draft.isEmpty ? "" : " and the draft"))
            }
            draft = ""
            // With the draft, because they are one composer: an Escape that emptied the
            // field and left a screenshot attached would send it with the next question.
            // A chip also has its own ✕ for removing one without clearing everything.
            attachments = []
            redactionNote = nil
            queueFullNote = false
            // Dropping the draft also ends the recall walk, so the next ↑ starts at the
            // most recent question rather than resuming halfway up the list.
            recallIndex = nil
        } else {
            onClose()
        }
    }

    private func refreshConfiguredState() {
        let settings = preferences.providerSettings
        configurationProblems = ProviderReadiness.problems(
            settings: settings, level: preferences.researchLevel, secrets: secrets)
    }

    /// A suggested follow-up, clicked.
    ///
    /// It asks straight away when the composer is empty, which is the whole point of
    /// the affordance. When the user has already typed something it loads the composer
    /// instead of submitting — destroying a half-written question to run a suggestion
    /// nobody confirmed would be the wrong trade, and the text view's own undo can put
    /// the draft back.
    private func askFollowup(_ question: String) {
        // Attachments count as something typed, for the same reason and more strongly.
        // A question asked from here carries whatever the composer is holding, and the
        // send clears it — so a screenshot pasted for a question the reader had not
        // finished writing would go to the provider under one they never paired it with,
        // and then be gone: its bytes are on no disk anywhere. Loading the suggestion
        // into the field instead leaves both there, and one Return sends them together
        // if that is what was meant.
        guard draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              attachments.isEmpty else {
            draft = question
            recallIndex = nil
            // Said, because the button now does something invisible. Before this it
            // submitted, and the run announced itself; a suggestion that lands in a
            // field the reader cannot see is a button that did nothing to anyone
            // listening rather than looking.
            if !attachments.isEmpty {
                announce("Put in the composer — \(preferences.submitKeyName) sends it with the attachment"
                         + (attachments.count == 1 ? "" : "s"))
            }
            return
        }
        submit(question)
    }

    /// Loads a finished turn's question and attachments into the composer for
    /// editing — never submits. Offered as "Edit & re-ask", and like "Ask again" it
    /// asks with what the question was asked with, or says what is missing.
    private func seedComposer(_ turn: ResearchTurn) {
        guard draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              attachments.isEmpty else {
            notice = "Send or clear your current draft and attachments before editing an earlier question."
            announce("Current draft and attachments kept. Send or clear them before editing an earlier question.")
            return
        }
        draft = turn.question
        recallIndex = nil
        guard !turn.attachments.isEmpty else {
            // Seeding is silent on screen but invisible to a VoiceOver user, so it
            // is said out loud — the same reason `askFollowup` announces its load.
            announce("Question loaded into the composer")
            return
        }
        // `receive` does the announcing here: what came back, and what could not.
        let restored = engine.restoredAttachments(for: turn)
        let missing = turn.attachments.count - restored.count
        let refusals = missing == 0 ? [] : ["\(missing) attachment\(missing == 1 ? "" : "s") "
            + "from that question could not be brought back, so \(missing == 1 ? "it was" : "they were") "
            + "left out."]
        receive(AttachmentIntake.Outcome(accepted: restored, refusals: refusals), restoring: true)
    }

    private func newThread() {
        notice = nil
        showsHistory = false
        queueFullNote = false
        attachments = []
        // The engine first: `startNewThread` detaches the current session — its run
        // and its queue keep going on the old thread — and doing it after clearing the
        // draft keeps the two from racing over the composer.
        engine.startNewThread()
        draft = ""
        recallIndex = nil
    }

    /// Deleting the open thread must take it out of the engine too, or the next
    /// change the engine publishes writes the deleted thread back into the library.
    /// The history list stays open and the draft is kept: the user is tidying, not
    /// starting over.
    private func deleteThread(_ thread: ResearchThread) {
        // Sampled before the delete: `store.delete` reaches the engine through
        // `ThreadStore.onRemove`, which discards the thread's session — stopping its
        // run, sealing its callbacks — and, if it was on screen, activates a fresh
        // thread. By the time `delete` returns, `engine.thread` is no longer the
        // thread being removed, so "was this the open one" can only be asked now.
        let wasOpen = engine.thread.id == thread.id
        store.delete(id: thread.id)
        if wasOpen {
            // Safety net: if `ThreadStore.onRemove` was never wired (a preview, or a
            // test without the AppDelegate), the engine still shows the deleted
            // thread and its session is still in the map. `discardSession` covers
            // both — and when the discard path already ran, `engine.thread` is a
            // fresh id, so this is a no-op.
            if engine.thread.id == thread.id { engine.discardSession(for: thread.id) }
            recallIndex = nil
        }
    }

    private func openThread(_ thread: ResearchThread) {
        showsHistory = false
        notice = nil
        recallIndex = nil
        // The composer is global to the panel, not part of the archived thread. Keep
        // its words and attachments together while the reader consults earlier work;
        // clearing only the words silently lost a draft and left its screenshot armed
        // for whatever question happened to be typed next.
        // Submitting while the archived thread is open therefore appends that carried
        // draft and its attachments to the archived thread.
        // Questions a failed detached run hands back on reactivation arrive
        // through the composer's seed path, which appends text and attachments,
        // so they join the carried draft rather than needing it cleared first.
        engine.replaceThread(with: thread)
    }

    /// The command list currently on screen, if any.
    private var visibleCompletions: [ComposerCommand.Entry]? {
        ComposerCommand.completions(for: draft)
    }

    /// Forgets both chosen rows at once, and says whether the reader *left* the list or
    /// the list simply changed underneath them.
    ///
    /// One writer for three pieces of state that only make sense together. Escape and
    /// the draft-change handler were each clearing the same pair and then disagreeing
    /// about the flag in a comment rather than in code, and the next gesture that clears
    /// the composer has to get the flag right too: forgetting it either resurrects a
    /// highlight the reader dismissed on purpose, or kills the offer for good.
    ///
    /// The arrow-key handler does not use this — it assigns a row rather than clearing
    /// one, and derives the flag from where the move landed.
    private func clearCompletionChoices(dismissed: Bool) {
        completionIndex = nil
        hoverIndex = nil
        completionDismissed = dismissed
    }

    /// Fills the composer with the chosen command, exactly as clicking the row does.
    ///
    /// It does not *run* the command. A completion is a way to finish typing, and
    /// several of these take an argument — `/model gpt-4o`, `/no-search <question>` — so
    /// running on selection would make the argument unreachable for half the list. The
    /// trailing space is where the argument goes; a command that takes none is one more
    /// Return away, which is what clicking has always cost.
    private func accept(completion name: String) {
        // Replaces the whole draft, which cannot discard a typed argument: the list is
        // only open while `isBareCommandWord` holds, and the first space closes it. So
        // there is never an argument in the field for this to lose.
        draft = "/\(name) "
        // Here rather than left to the draft change that follows. `onChange(of: draft)`
        // clears exactly this, so it is not a fix — it is the third place that touches
        // the completion state, saying so through the same writer as the other two.
        clearCompletionChoices(dismissed: false)
        // Ends the recall walk, the way submitting does. Choosing a command is a decision
        // about what the field holds, and leaving the walk open means a later ↑ — once an
        // argument makes the list close — replaces that choice with a question from
        // history.
        recallIndex = nil
    }

    /// Return from the composer: take the highlighted command, or ask.
    private func submitFromComposer() {
        if let completions = visibleCompletions,
           let index = effectiveCompletionIndex, completions.indices.contains(index) {
            let name = completions[index].name
            accept(completion: name)
            // The last keystroke in the sequence the other announcements narrate, and the
            // one that was silent: Return closed the list and rewrote the field without
            // moving the focus, so a reader arrowing through the list heard every step up
            // to the one that mattered. Spoken here rather than inside `accept`, which the
            // mouse also reaches — the rule in `announce` is that only keys speak.
            announce("Selected /\(name)")
            return
        }
        submit(draft)
    }

    /// ↑/↓ drive the command list while it is open, and the question history otherwise.
    ///
    /// The list wins because it is the thing on screen: an arrow key that walked past a
    /// visible list to change the text underneath it would be startling. Nothing is lost:
    /// a visible completion list means the draft starts with a slash, and recall declines
    /// on a non-empty draft — unless a walk is already open, which is why `accept` and
    /// `submit` both close one.
    private func moveThroughCompletionsOrHistory(_ up: Bool) -> Bool {
        guard let completions = visibleCompletions, !completions.isEmpty else {
            return recall(up)
        }
        // Stepping from whatever is highlighted, including a row the pointer put there —
        // ↓ from a hovered row should reach the next one, not the top. The hover is then
        // dropped, because a pointer that is no longer moving must not keep out-voting
        // the keys: it sends no further events, so without this the arrows would walk an
        // index nothing draws. Moving the mouse again claims the highlight back.
        //
        // A nil back from `moveSelection` always means a row was left: ↑ into an
        // unhighlighted list enters at the *bottom* rather than answering nil — that is
        // the documented "↓ enters at the top, ↑ enters at the bottom" — so the only
        // route to nil is stepping up off row 0. The announcement below cannot fire for
        // an exit that did not happen.
        //
        // A highlight that is no longer a row reads as no highlight, exactly as
        // `submitFromComposer` treats one. Today `onChange(of: draft)` clears both
        // indices so this cannot bite; doing it here makes the paragraph above true by
        // construction instead of by that convention — a stale index past the end would
        // otherwise reach `moveSelection` and could answer nil for an exit nobody made.
        let startIndex = effectiveCompletionIndex.flatMap {
            completions.indices.contains($0) ? $0 : nil
        }
        let moved = ComposerCommand.moveSelection(startIndex, up: up,
                                                  count: completions.count)
        hoverIndex = nil
        completionIndex = moved
        // ↑ off the top leaves the list, and it has to *stay* left: the offer in
        // `effectiveCompletionIndex` would otherwise re-highlight row 0 the moment this
        // returns, and the exit would be invisible.
        completionDismissed = moved == nil
        if moved == nil {
            // ↑ off the top is a way out of the list, and leaving changes what Return
            // does exactly as Escape's does. Only `announceSelection` spoke here, and it
            // has nothing to say about nil — so the one exit a reader is most likely to
            // take by accident was the silent one.
            announce(Self.leftCommandListCopy)
        } else {
            announceSelection(moved, in: completions)
        }
        return true
    }

    /// Speaks the highlighted command, because nothing else will.
    ///
    /// `.accessibilityAddTraits(.isSelected)` only speaks while a VoiceOver cursor sits
    /// on the row, and during ↑/↓ the focus never leaves the text field — so the trait
    /// flips in silence and Return quietly changes meaning. The position goes with the
    /// name: this is the only feedback while arrowing, and "help" alone says neither that
    /// it is a command nor how far down the list it sits.
    ///
    /// Called from the arrow keys alone, not from every write to `completionIndex`. The
    /// mouse writes it too, and announcing there would talk over VoiceOver every time the
    /// pointer crossed a row — noise aimed squarely at the people this is for.
    private func announceSelection(_ index: Int?, in completions: [ComposerCommand.Entry]) {
        guard let index, completions.indices.contains(index) else { return }
        announce("/\(completions[index].name), \(index + 1) of \(completions.count)")
    }

    /// Said when a command list appears where there was none, and again on the first
    /// keystroke after the reader dismissed one.
    ///
    /// The gap this closes is real: the list opening changes what Return does — from
    /// declining a half-typed word to taking a row — and a reader whose cursor is in the
    /// field had no way to know until they pressed it and heard the result.
    ///
    /// `reopened` is the other half of that, and it was missing. Escape and ↑ off the
    /// top both say so out loud, but the dismissal they set lives exactly one keystroke:
    /// `onChange(of: draft)` clears it, so typing one more character silently put the
    /// offer back and turned Return from asking to completing again — a third change of
    /// meaning, and the only unspoken one. Once per dismissal rather than per keystroke,
    /// because the flag it reads is cleared by the same edit that reads it.
    ///
    /// It does not name the row, and that is the difference from the announcement
    /// declined earlier. Naming it goes stale immediately: the list opens at `/` holding
    /// the whole catalogue, so the row named would be the first of eight, and the reader
    /// is in the middle of typing the word that narrows it. A single-match list is no
    /// safer, though it looks it — Backspace widens `/d` back to `/` without the list
    /// ever closing, so the one name spoken would be left describing eight rows. What
    /// does not go stale is that a list is there and which key takes from it.
    ///
    /// Which key is a preference, not a constant. With submit-on-Return off, plain
    /// Return inserts a newline and never reaches `onSubmit` — `ComposerView` answers
    /// false to `insertNewline:` in that mode — so ⌘Return is what completes a row,
    /// and naming Return would have sent exactly the readers this exists for to a key
    /// that puts a line break in their question.
    ///
    /// Otherwise only on the opening. Every later keystroke narrows a list already
    /// announced, and a line spoken per keystroke would talk over the character echo —
    /// which is what makes a field unusable rather than merely quiet.
    private func announceListOpening(from old: String, to new: String, reopened: Bool) {
        guard let opened = ComposerCommand.completions(for: new), !opened.isEmpty,
              ComposerCommand.isHalfTypedCommand(new),
              reopened || ComposerCommand.completions(for: old) == nil
        else { return }
        let key = preferences.submitKeyName
        announce("Command list, \(opened.count) \(opened.count == 1 ? "match" : "matches"). "
                 + "\(key) completes the highlighted one.")
    }

    /// Speaks one line to VoiceOver.
    ///
    /// Only ever from a key the reader pressed. Every announcement here exists because
    /// a keystroke changed what Return will do without moving the focus, and a mouse
    /// gesture that did the same would be talking over them for nothing.
    ///
    /// The withheld-send announcement in `submit` is the one to watch: `submit` is the
    /// chokepoint rather than a key handler, so it holds today only because the send
    /// button greys itself out on the same predicate and cannot reach the guard. A
    /// caller added later that is not a keystroke would need to say so.
    ///
    /// `receive` is that caller, and is the one deliberate exception. A paste is a key,
    /// but a drop is not — and either way the whole result of the gesture is a chip and
    /// a line of text appearing somewhere the focus is not. Silence there would leave a
    /// reader unable to tell an attached file from a refused one.
    private func announce(_ message: String) {
        NSAccessibility.post(element: NSApp as Any,
                             notification: .announcementRequested,
                             userInfo: [.announcement: message])
    }

    /// ↑/↓ walk back through this thread's earlier questions, the way a shell does.
    /// Only acts on an empty or recalled draft, so it never eats an arrow press in
    /// the middle of editing a long question.
    private func recall(_ up: Bool) -> Bool {
        let questions = engine.thread.turns.map(\.question).reversed().map { $0 }
        guard !questions.isEmpty else { return false }
        if recallIndex == nil && !draft.isEmpty { return false }

        if up {
            let next = (recallIndex ?? -1) + 1
            guard next < questions.count else { return true }
            recallIndex = next
            draft = questions[next]
            recalledDraft = questions[next]
        } else {
            // The index points into a *particular* thread's list, and opening a thread
            // from history swaps that list underneath it. Re-validate before indexing:
            // recalling five deep and then opening a one-turn thread would otherwise
            // read past the end and crash.
            guard let current = recallIndex, current < questions.count else {
                recallIndex = nil
                return false
            }
            if current == 0 {
                recallIndex = nil
                draft = ""
                recalledDraft = ""
            } else {
                recallIndex = current - 1
                draft = questions[current - 1]
                recalledDraft = questions[current - 1]
            }
        }
        return true
    }
}
