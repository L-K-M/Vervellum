import Foundation

/// One research thread's live run: the runner task, the queue of questions typed
/// while it was working, and the coalescer pacing its snapshots.
///
/// This is the unit `/clear` and `/history` used to cancel. The engine and the panel
/// keep one session per open thread; leaving a thread detaches the session, which
/// keeps running — and keeps reporting — without touching the thread now on screen.
///
/// Nothing here marshals to a UI queue: `deliver` and `after` are injected so the
/// same type runs on `DispatchQueue.main` under AppKit and on the GLib main loop
/// under GTK — see the portability rule in AGENTS.md.
final class ResearchSession {

    typealias Mode = ResearchRunner.Mode

    /// A question typed while a turn was still running.
    struct QueuedQuestion: Identifiable, Equatable {
        let id: UUID
        var question: String
        var mode: Mode
        /// What was attached to it, bytes and all.
        ///
        /// Carried here rather than written to the store on the way in: an attachment
        /// is stored when the turn that refers to it exists, and a question in the queue
        /// has no turn yet — see `PendingAttachment`.
        ///
        /// Which means the bytes are resident for as long as the question waits, and a
        /// process death before it runs loses them. Both are the price of the rule above
        /// and neither is a leak: a queue of screenshots is holding their data because
        /// nothing else is, and a question that was never asked leaves no turn behind to
        /// name a file that is gone.
        var attachments: [PendingAttachment]

        init(id: UUID = UUID(), question: String, mode: Mode,
             attachments: [PendingAttachment] = []) {
            self.id = id
            self.question = question
            self.mode = mode
            self.attachments = attachments
        }
    }

    /// What `ask` did with a question, so the caller knows whether to clear the
    /// composer. Returned rather than re-derived from `isRunning`, which by the time
    /// the caller could read it has already changed.
    enum AskOutcome: Equatable {
        /// Research started immediately.
        case started
        /// A turn was already running; this one waits for it.
        case queued
        /// The queue is full. Nothing was recorded — the caller keeps the text.
        case queueFull
        /// Nothing but whitespace.
        case ignored
    }

    /// A secret-store facade for credential construction inside one cancellable turn.
    ///
    /// `Environment` intentionally owns the snapshot logic — which model chain, which
    /// search profiles, and which selected provider — so cancellation cannot be added
    /// by copying those loops here. What the session can do is make every individual
    /// secret read pass through this gate. A read already inside synchronous keyring
    /// or file I/O is allowed to finish; every later call returns absent before the
    /// underlying store can launch another subprocess or block on the keyring again.
    private final class CancellationGatedSecretStore: SecretStore {
        private let wrapped: SecretStore

        init(wrapping wrapped: SecretStore) { self.wrapped = wrapped }

        var backendDescription: String { wrapped.backendDescription }

        func value(for account: SecretAccount) -> String? {
            guard !Task.isCancelled else { return nil }
            return wrapped.value(for: account)
        }

        func set(_ secret: String, for account: SecretAccount) throws {
            try wrapped.set(secret, for: account)
        }

        func delete(_ account: SecretAccount) throws {
            try wrapped.delete(account)
        }
    }

    /// The most questions that may wait at once. A queue with no visible end is a way
    /// to spend a provider's quota by accident.
    static let maxQueued = 3

    /// The thread this session is researching. A detached session keeps mutating it —
    /// that is the point — so a caller that wants the copy on screen must check it is
    /// looking at the session it thinks it is.
    private(set) var thread: ResearchThread
    private(set) var isRunning = false

    /// Questions asked while a turn was running, oldest first. Each starts on its own
    /// as the thread frees up.
    ///
    /// A queue rather than a second concurrent run: two runs against one thread would
    /// each be answered without the other's evidence, and the second would land in the
    /// transcript above conversation it had never seen.
    private(set) var queue: [QueuedQuestion] = []

    /// Set by `discard`. A discarded session takes no new questions and reports
    /// nothing further: the thread it was working on has been deleted, and persisting
    /// its last breaths would resurrect a thread the user just removed.
    private(set) var isDiscarded = false

    var id: UUID { thread.id }

    private let preferences: CorePreferences
    private let secrets: SecretStore
    private let logSink: LogSink
    private let makeRunner: (ResearchRunner.Environment, ResearchTrace,
                             @escaping (Attachment) -> Data?) -> ResearchRunning
    /// Where an attachment's bytes are kept. Written to when a turn that refers to them
    /// starts, and read from while that turn runs.
    private let attachmentStore: AttachmentStore
    /// The hop onto the caller's UI loop — `DispatchQueue.main.async` on macOS,
    /// `GTK.onMainLoop` on Linux. FIFO either way, so a run's snapshots land in the
    /// order they were produced.
    private let deliver: (@escaping () -> Void) -> Void
    private var task: Task<Void, Never>?
    private var runningTurnID: UUID?

    /// Rate-limits the streamed snapshots before they are published. See
    /// `SnapshotCoalescer` for the rule; optional because it can only be built in
    /// `init` (its publish closure needs `self`), and every use is a `?.` rather than
    /// an implicit unwrap.
    private var coalescer: SnapshotCoalescer?

    /// Called on the `deliver` queue whenever the visible state changes — a turn's
    /// contents or the queue. The front end repaints the thread if this session is
    /// the one on screen and persists `persistableThread` either way.
    var onChange: ((ResearchSession) -> Void)?

    /// Called when `isRunning` flips, in both directions. The engine uses it to keep
    /// the set of live sessions current; the panel uses it to flush the archive the
    /// moment a run settles.
    var onRunningChange: ((ResearchSession) -> Void)?

    /// Called with questions that were waiting and will not now be asked — after a
    /// Stop, or after a run that did not complete. The front end puts them back in
    /// the composer.
    ///
    /// Typed text is the one thing here the user cannot recover, so it is never simply
    /// dropped. Running the queue anyway would be worse: after a Stop it would ignore
    /// the Stop, and after a failure it would fire the rest of the queue at a provider
    /// that had just refused, spending a request per question to collect the same
    /// error again.
    ///
    /// The whole question goes back, attachments included, rather than its text: the
    /// bytes of a pasted screenshot are not on the user's disk anywhere and handing
    /// back the words alone would quietly lose them.
    var onQueueReturned: ((ResearchSession, [QueuedQuestion]) -> Void)?

    init(thread: ResearchThread,
         preferences: CorePreferences,
         secrets: SecretStore,
         logSink: LogSink,
         attachmentStore: AttachmentStore,
         makeRunner: @escaping (ResearchRunner.Environment, ResearchTrace,
                                @escaping (Attachment) -> Data?) -> ResearchRunning = {
             ResearchRunner(environment: $0, trace: $1, attachmentBytes: $2)
         },
         deliver: @escaping (@escaping () -> Void) -> Void,
         after: @escaping (TimeInterval, @escaping () -> Void) -> Void) {
        self.thread = thread
        self.preferences = preferences
        self.secrets = secrets
        self.logSink = logSink
        self.attachmentStore = attachmentStore
        self.makeRunner = makeRunner
        self.deliver = deliver
        coalescer = SnapshotCoalescer(
            after: after,
            publish: { [weak self] turn in self?.applyNow(turn) })
    }

    // MARK: Asking

    /// Researches `question`, or queues it when a turn is already running.
    ///
    /// The composer stays live during a run precisely so a follow-up or a clarification
    /// can be typed while the answer is still arriving — which is when it occurs to you —
    /// and this is where that text goes.
    /// - Parameter mode: the level to ask at, or nil for the one the selector is set to.
    ///   Nil is the usual answer and is resolved **here**, once, rather than at each call
    ///   site: a question typed with no command is asked at whatever the chip says, and a
    ///   caller that defaulted to `.research` on its own would quietly ignore a reader who
    ///   had set the chip to something else. Only a typed command and a retry name a level.
    @discardableResult
    func ask(_ question: String, mode: Mode? = nil,
             attachments: [PendingAttachment] = []) -> AskOutcome {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isDiscarded,
              AttachmentIntake.submissionNotice(for: attachments) == nil else { return .ignored }
        // Resolved before the queue, not after it. A question that waits is asked at the
        // level in force when it was *typed*: moving the chip while three questions are
        // queued must not silently re-price the two the reader has stopped thinking about.
        let level = mode ?? preferences.researchLevel
        guard !isRunning else {
            guard queue.count < Self.maxQueued else { return .queueFull }
            queue.append(QueuedQuestion(question: trimmed, mode: level, attachments: attachments))
            // A queue change is a visible change: the chips under the thread just grew.
            onChange?(self)
            return .queued
        }
        start(trimmed, mode: level, attachments: attachments)
        return .started
    }

    /// Re-runs one turn's question.
    ///
    /// Takes the turn's id rather than assuming the last one: a thread can hold several
    /// failed turns, and "retry" on the third of five must not silently delete the
    /// fifth. Only a turn that is still last is replaced in place; retrying an older one
    /// asks the question again at the end, where the answer belongs.
    func retry(_ id: UUID) {
        // `isRetryable` is checked before the turn comes out, not after: a turn
        // whose question is only whitespace would otherwise be deleted and then
        // refused by `start`'s own empty check — the retry having eaten the turn
        // it failed to re-ask. The same property decides whether a "Try again"
        // button shows at all.
        guard !isRunning, !isDiscarded,
              let turn = thread.turns.first(where: { $0.id == id }),
              turn.isRetryable else { return }
        let question = turn.question
        // Re-ask the way the user asked — at the level it was asked at, which the turn
        // now records. It used to be re-derived from the no-evidence notice, which could
        // only tell a direct turn from everything else: a deep or agent turn was retried
        // as a single pass, spending a fraction of the budget the question was asked
        // with and quietly answering a different question from the one being retried.
        let mode = turn.level
        // Asked again means asked with what it was asked with. The bytes are still in
        // the store — the turn being retried is what keeps them reachable — so they are
        // read back, and `start` writes them again under the same ids: a write of
        // identical bytes to the same files, and only while history is on, because that
        // is the only condition under which `start` writes at all. With history off it
        // is also the condition under which they were never stored, so a retry there
        // finds nothing and takes the branch below rather than a different one.
        // An attachment whose bytes have gone or no longer match their record is
        // dropped: a retry that silently answered without the picture, or announced a
        // PNG while sending different bytes under that claim, would be the one outcome
        // nobody could explain.
        let attachments = turn.attachments.compactMap(restoredAttachment)
        // Said out loud rather than logged. The turn is the record — the notice is
        // persisted with it, shown in the panel and carried into the transcript — and a
        // line in the system log would reach everyone except the person looking at an
        // answer that was written without the picture they attached to the question.
        let lost = attachments.count < turn.attachments.count
        if thread.turns.last?.id == id { thread.turns.removeLast() }
        // `start`, not `ask`: the guard above has already established nothing is running,
        // and a retry that landed in the queue behind other questions would rewrite a
        // turn the user was looking at some time later, out of order.
        start(question.trimmingCharacters(in: .whitespacesAndNewlines), mode: mode,
              attachments: attachments, lostAttachments: lost)
    }

    /// Restores stored bytes only after running them through the same type and size
    /// policy as fresh intake. The rebuilt attachment gets a new id, so its identity is
    /// deliberately not compared or retained; the stored record owns identity and the
    /// rebuilt value proves only kind, media type and normalized size. The rebuilt bytes
    /// are retained because text intake may normalize/truncate them.
    private func restoredAttachment(_ attachment: Attachment) -> PendingAttachment? {
        guard let stored = attachmentStore.data(for: attachment),
              case .success(let rebuilt) = Attachment.make(from: stored, name: attachment.name),
              rebuilt.0.kind == attachment.kind,
              rebuilt.0.mediaType == attachment.mediaType,
              rebuilt.0.byteCount == attachment.byteCount
        else { return nil }
        return PendingAttachment(attachment: attachment, data: rebuilt.1)
    }

    /// A turn's attachments, for editing its question before asking it again.
    ///
    /// Copies with ids of their own, unlike a retry's: the edited question is a new one,
    /// and it can be asked beside the original. Whatever cannot be restored is absent,
    /// for the caller to report.
    func restoredAttachments(for turn: ResearchTurn) -> [PendingAttachment] {
        turn.attachments.compactMap(restoredAttachment).map { restored in
            let record = restored.attachment
            return PendingAttachment(attachment: Attachment(kind: record.kind, name: record.name,
                                                            mediaType: record.mediaType,
                                                            byteCount: record.byteCount),
                                     data: restored.data)
        }
    }

    /// Appends a turn for an already-trimmed question and starts researching it.
    /// - Parameter lostAttachments: whether this question was asked with something
    ///   attached that could not be brought along. Only `retry` can be, and only when
    ///   the bytes are no longer stored — a turn asked while history was off never had
    ///   them written, so a retry seconds later would otherwise re-ask the question
    ///   without the picture and say nothing about it.
    private func start(_ trimmed: String, mode: Mode, attachments: [PendingAttachment] = [],
                       lostAttachments: Bool = false) {
        // Re-checked rather than assumed: `retry` reaches here with a stored question,
        // and a turn with an empty one would be researched, persisted and sent as
        // history to every later turn in the thread.
        guard !trimmed.isEmpty else { return }
        // Captured before anything is appended or a task is queued. The credential
        // lookup itself happens inside the task below, but it must describe the
        // providers as they were when the question was accepted — a settings edit in
        // the milliseconds before the cooperative pool starts the task is still a
        // mid-run edit as far as this turn is concerned.
        let settings = preferences.providerSettings
        var turn = ResearchTurn(question: trimmed)
        turn.model = settings.modelName
        turn.level = mode
        // Through `addNotice` like every other notice on this turn, rather than an
        // assignment that happens to be first. `addNotice` appends *and* refuses a
        // duplicate, so it is safe to call more than once for one notice; an assignment
        // is safe only for as long as it stays the first line, and the line below it
        // makes that a thing to remember rather than a thing that is true.
        if mode == .direct { turn.addNotice(.noEvidence) }
        if lostAttachments { turn.addNotice(.attachmentMissing) }
        turn.attachments = attachments.map(\.attachment)
        // Written before the turn is appended, and that order is the contract: the
        // bytes have to exist before anything persisted refers to them, or a sweep
        // between the two finds a file nothing names and reclaims it. Synchronous for
        // the same reason — moving these off this thread means the append has to wait
        // for them, not merely be scheduled after them.
        //
        // Stored only when the library is being kept. "Keep history off" means the bytes
        // are gone, and a screenshot written to disk under a setting that promises
        // nothing is written would be the loudest possible way to break that promise.
        // The turn still runs with the picture either way — the bytes it is sent come
        // from memory, below — so this decides what survives the session, not what the
        // model sees.
        if preferences.historyEnabled {
            for pending in attachments {
                do {
                    try attachmentStore.write(pending.data, for: pending.attachment)
                } catch {
                    // No path and no error text: a failure here names a file under the
                    // user's home, and this log records shape rather than content. The
                    // turn keeps the record: this question *was* asked with that file,
                    // and a transcript that says so and cannot show it is honest, where
                    // one that quietly forgets is not.
                    //
                    // The domain and the code are shape, though, and they are the whole
                    // of what separates a full disk from a permissions problem from a
                    // sandbox regression — three answers, one of which is Vervellum's
                    // fault. Without them every one of those reads identically here, and
                    // whoever picks up "my screenshot did not save" starts from nothing.
                    // Neither value can carry a path: one is a symbolic domain string,
                    // the other an integer.
                    let failure = error as NSError
                    logSink.write(.warning, "An attachment could not be stored "
                        + "(\(failure.domain) \(failure.code)), so it will not be there "
                        + "when this thread is reopened.")
                    // And said where the reader is looking. The log is for whoever runs
                    // this from a terminal; the notice is for the person who is about to
                    // believe their screenshot is part of the saved thread.
                    turn.addNotice(.attachmentNotStored)
                }
            }
        }
        thread.turns.append(turn)
        thread.updatedAt = Date()
        runningTurnID = turn.id
        isRunning = true
        onChange?(self)
        onRunningChange?(self)

        let id = turn.id
        // An immutable copy for the concurrent closure: capturing the mutable `turn`
        // would be a reference to a captured `var` in concurrently-executing code.
        let submitted = turn
        // Local turns — the notices `/help` and friends append — carry no question and
        // must not reach the model as conversation it supposedly had.
        let history = thread.turns.filter { $0.id != id && !$0.question.isEmpty }
        // The bytes this turn is sent, captured as a value rather than read back through
        // the store. Immutable and per-run: the runner asks for them from whatever thread
        // it is on, and a dictionary the main thread could still be writing to would be a
        // data race. It also means a sweep, or history being off, cannot take a running
        // turn's picture away from it half-way through.
        let inFlight = Dictionary(attachments.map { ($0.id, $0.data) },
                                  uniquingKeysWith: { first, _ in first })
        let deliver = self.deliver
        // Copied out rather than reaching through `self` in the task: the run may
        // outlive the session object after a discard, but it must not keep the session
        // itself alive merely to finish reading its credentials.
        let makeRunner = self.makeRunner
        let secrets = self.secrets
        let logSink = self.logSink
        task = Task { [weak self] in
            // Key acquisition belongs to the turn, not to the thread that asked for it.
            // On Linux a Secret Service lookup is a child process with a bounded but
            // multi-second worst case; multiplied across every model and search profile
            // it can make the panel appear hung exactly when the user presses Ask. The
            // settings are the value captured above, so doing the work here changes
            // *where* the wait happens, not *which* credentials the turn uses.
            guard let environment = Self.uncancelledCredentialEnvironment(settings: settings,
                                                                           secrets: secrets)
            else { return }
            let runner = makeRunner(environment,
                                    ResearchTrace(sink: logSink),
                                    { inFlight[$0.id] })
            // The runner reports from whatever thread it is running on, so every
            // snapshot is hopped onto the front end's queue in order. `async` is FIFO,
            // so the streamed chunks arrive in the order they were produced.
            let finished = await runner.run(submitted, mode: mode, history: history) { snapshot in
                deliver { self?.apply(snapshot) }
            }
            // The same queue as the snapshots, not a second hop. Mixing mechanisms means
            // the completion could be scheduled ahead of snapshots already queued — and
            // the final turn would then be overwritten by an earlier, partial one.
            deliver { self?.finish(id, with: finished) }
        }
    }

    /// Reads the credentials for one turn, or returns nil when the turn was cancelled
    /// before that slow synchronous work began or while it was still inside it. Static
    /// and small because both sides of the read are cancellation boundaries: a task
    /// cancelled before it first runs must not launch keyring subprocesses at all, and
    /// one cancelled during them must not continue on to construct and start a runner.
    static func uncancelledCredentialEnvironment(
        settings: ProviderSettings,
        secrets: SecretStore
    ) -> ResearchRunner.Environment? {
        guard !Task.isCancelled else { return nil }
        let gatedSecrets = CancellationGatedSecretStore(wrapping: secrets)
        let environment = ResearchRunner.Environment(settings: settings, secrets: gatedSecrets)
        guard !Task.isCancelled else { return nil }
        return environment
    }

    // MARK: Stopping

    /// Stops the running turn. The partial answer is kept: a half-written answer with
    /// its sources is often still useful, and discarding it would punish the user for
    /// changing their mind. The one exception is a second answer to a question that has
    /// a whole one already, see `ResearchTurn.stop`.
    ///
    /// Stop means stop *everything that was asked for*, so anything still queued is
    /// cancelled too — and handed back to the composer rather than thrown away.
    func cancel() {
        let pending = queue
        if !pending.isEmpty {
            queue.removeAll()
            onChange?(self)
            onQueueReturned?(self, pending)
        }

        guard let task else { return }
        // Whatever the coalescer is holding is the newest truth the user has seen;
        // publish it, then stop anything scheduled, so a late flush cannot repaint the
        // turn as mid-answer after it has been marked cancelled.
        coalescer?.flush()
        coalescer?.discardPending()
        task.cancel()
        self.task = nil
        if let id = runningTurnID {
            update(id) { turn in
                if !turn.stage.isTerminal {
                    turn.stop()
                    turn.applyCitationValidation(sourceCount: turn.sources.count)
                }
            }
        }
        runningTurnID = nil
        isRunning = false
        onChange?(self)
        onRunningChange?(self)
    }

    /// Ends the session for good — the thread it was working on has been deleted.
    ///
    /// Unlike `cancel` nothing is handed back and nothing is reported: the queue's
    /// questions belonged to a conversation that no longer exists, and a callback from
    /// here would only spend effort repainting a thread nobody can see. The task is
    /// still cancelled — deleting a thread should stop the work it paid for.
    func discard() {
        isDiscarded = true
        queue.removeAll()
        coalescer?.discardPending()
        task?.cancel()
        task = nil
        runningTurnID = nil
        guard isRunning else { return }
        isRunning = false
        // Still reported: the engine keeps a set of running sessions, and a session
        // that went quiet here would stay in it forever.
        onRunningChange?(self)
    }

    /// Drops one waiting question. The composer keeps whatever is in it: this is the
    /// user removing a chip, not a Stop.
    func removeQueued(_ id: UUID) {
        let before = queue.count
        queue.removeAll { $0.id == id }
        if queue.count != before { onChange?(self) }
    }

    // MARK: Turn mutation

    /// A snapshot from the running turn. Runs on the `deliver` queue, which is the
    /// queue the coalescer is documented to live on.
    private func apply(_ snapshot: ResearchTurn) {
        guard !isDiscarded, snapshot.id == runningTurnID else { return }
        coalescer?.receive(snapshot)
    }

    /// Publishes a snapshot directly — the coalescer's flush path and `finish`'s final
    /// turn both land here.
    private func applyNow(_ snapshot: ResearchTurn) {
        guard !isDiscarded, snapshot.id == runningTurnID,
              let index = thread.turns.firstIndex(where: { $0.id == snapshot.id }) else { return }
        thread.turns[index] = snapshot
        thread.updatedAt = Date()
        // Published here rather than only at ask/finish so the debounced archive keeps
        // receiving the growing answer: a crash mid-stream used to lose everything the
        // run had produced so far, because nothing called save between the two.
        onChange?(self)
    }

    private func update(_ id: UUID, _ body: (inout ResearchTurn) -> Void) {
        guard let index = thread.turns.firstIndex(where: { $0.id == id }) else { return }
        body(&thread.turns[index])
        thread.updatedAt = Date()
    }

    private func finish(_ id: UUID, with turn: ResearchTurn) {
        // A cancelled or discarded run cannot overwrite Stop or a newer run's work.
        guard !isDiscarded, runningTurnID == id else { return }
        // The finished turn is the whole truth; any coalesced snapshot still waiting is
        // older by definition, and a scheduled flush firing after this would otherwise
        // repaint the turn as mid-answer.
        coalescer?.discardPending()
        applyNow(turn)
        runningTurnID = nil
        isRunning = false
        task = nil
        onRunningChange?(self)
        startNextQueued(after: turn)
    }

    /// Starts the next waiting question, or hands the queue back.
    ///
    /// Only a turn that *completed* pulls the next one. A failed turn usually means a
    /// provider, a key or a quota — conditions the next question would meet unchanged —
    /// so the queue goes back to the composer, where the user can fix the setting and
    /// press Return, instead of collecting the same error once per queued question.
    private func startNextQueued(after finished: ResearchTurn) {
        guard !queue.isEmpty else { return }
        guard finished.stage == .complete else {
            let pending = queue
            queue.removeAll()
            onChange?(self)
            onQueueReturned?(self, pending)
            return
        }
        let next = queue.removeFirst()
        // `start` republishes, which covers the queue shrinking too.
        start(next.question, mode: next.mode, attachments: next.attachments)
    }

    // MARK: Local turns and persistence

    /// Appends a turn the pipeline never sees — `/help` output, an error shown in
    /// place. Local turns have no question and are filtered out of both history and
    /// `persistableThread`.
    func appendLocalTurn(_ turn: ResearchTurn) {
        thread.turns.append(turn)
        // Local notices are not conversation activity: real turns advance `updatedAt`
        // in `start` and each applied snapshot, while this must leave history recency
        // untouched.
        onChange?(self)
    }

    /// The thread minus local turns. The archive writes this — a notice that exists
    /// only to answer a keystroke is not part of the conversation the user asked to
    /// keep, and a stored one would resurface as an empty bubble on reopen.
    ///
    /// While a second answer is being written, the first one is what is stored: quitting
    /// in the middle of it must not cost an answer the user has already read.
    var persistableThread: ResearchThread {
        var copy = thread
        copy.turns = copy.turns.filter { !$0.question.isEmpty }
            .map { $0.standing.first ?? $0 }
        return copy
    }

    /// Make the latest displayed progress durable before dismissal or termination.
    func flushProgress() {
        coalescer?.flush()
    }
}
