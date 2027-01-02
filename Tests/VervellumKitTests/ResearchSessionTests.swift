import Foundation
import XCTest
#if canImport(VervellumKit)
// Linux: the portable code is its own SwiftPM module.
@testable import VervellumKit
#else
// macOS: it is compiled straight into the app target, so there is no separate module.
@testable import Vervellum
#endif

/// `ResearchSession` owns a thread's run state. These tests give it a `deliver` hop
/// that *queues* the runner's callbacks instead of running them, so the order in
/// which cancel, discard and a finishing run interleave is chosen by the test rather
/// than by the cooperative pool's scheduler. No run touches the network: the runner
/// is a `StubRunner` scripted to complete, fail, or hang until released.
final class ResearchSessionTests: XCTestCase {

    // MARK: Doubles

    /// A gate a stubbed run waits behind, so a test can hold a run in flight for as
    /// long as it needs to and then let it finish.
    private final class Gate: @unchecked Sendable {
        private let lock = NSLock()
        private var open = false
        private var waiters: [CheckedContinuation<Void, Never>] = []

        func wait() async {
            await withCheckedContinuation { continuation in
                lock.lock()
                if open {
                    lock.unlock()
                    continuation.resume()
                } else {
                    waiters.append(continuation)
                    lock.unlock()
                }
            }
        }

        func release() {
            lock.lock()
            open = true
            let pending = waiters
            waiters.removeAll()
            lock.unlock()
            pending.forEach { $0.resume() }
        }
    }

    /// A `ResearchRunning` whose run is a script, not a pipeline: it reports one
    /// mid-answer snapshot, waits behind its gate if it has one, and resolves to a
    /// completed or failed turn. `runCount` lets a test count starts — a queue that
    /// asked the same question twice would show up here.
    private final class StubRunner: ResearchRunning {
        let gate: Gate?
        let fails: Bool
        private(set) var runCount = 0

        init(gate: Gate? = nil, fails: Bool = false) {
            self.gate = gate
            self.fails = fails
        }

        func run(_ turn: ResearchTurn, mode: ResearchRunner.Mode,
                 history: [ResearchTurn],
                 onUpdate: @escaping (ResearchTurn) -> Void) async -> ResearchTurn {
            runCount += 1
            var streaming = turn
            streaming.stage = .answering
            streaming.answer = "partial"
            onUpdate(streaming)
            await gate?.wait()
            var finished = turn
            if fails {
                finished.stage = .failed
                finished.failure = "stub failure"
            } else {
                finished.stage = .complete
                finished.answer = "the answer"
            }
            return finished
        }
    }

    /// Records the one attachment-byte lookup a runner factory should make. Locked
    /// because the lookup now happens on the research task; the semaphore is the
    /// test's proof that a nil answer was a real refusal rather than a factory that
    /// never ran.
    private final class DataCapture {
        private let lock = NSLock()
        private let semaphore = DispatchSemaphore(value: 0)
        private var stored: Data?
        private var reads = 0

        var readCount: Int {
            lock.lock()
            defer { lock.unlock() }
            return reads
        }

        var value: Data? {
            lock.lock()
            defer { lock.unlock() }
            return stored
        }

        func record(_ data: Data?) {
            lock.lock()
            stored = data
            reads += 1
            lock.unlock()
            semaphore.signal()
        }

        func expectRead(file: StaticString = #filePath, line: UInt = #line) {
            XCTAssertEqual(semaphore.wait(timeout: .now() + 5), .success,
                           "timed out waiting for the attachment-byte lookup",
                           file: file, line: line)
        }
    }

    /// Wraps a `StubRunner` and records the history each run was handed.
    private final class RecordingRunner: ResearchRunning {
        let inner: StubRunner
        let record: ([ResearchTurn]) -> Void

        init(inner: StubRunner, record: @escaping ([ResearchTurn]) -> Void) {
            self.inner = inner
            self.record = record
        }

        func run(_ turn: ResearchTurn, mode: ResearchRunner.Mode,
                 history turns: [ResearchTurn],
                 onUpdate: @escaping (ResearchTurn) -> Void) async -> ResearchTurn {
            record(turns)
            return await inner.run(turn, mode: mode, history: turns, onUpdate: onUpdate)
        }
    }

    /// Holds the first credential read until the test lets it continue. The wait is
    /// synchronous because the production read is too; the point is to put a real
    /// cancellation boundary inside that blocking work rather than to simulate it
    /// with a clock.
    private final class BlockingSecretStore: SecretStore {
        let returnsAccount: Bool
        init(returnsAccount: Bool = false) { self.returnsAccount = returnsAccount }
        private let lock = NSLock()
        private var reads = 0
        private let started = DispatchSemaphore(value: 0)
        private let release = DispatchSemaphore(value: 0)

        var backendDescription: String { "test" }

        var readCount: Int {
            lock.lock()
            defer { lock.unlock() }
            return reads
        }

        func waitForFirstLookup(file: StaticString = #filePath, line: UInt = #line) {
            XCTAssertEqual(started.wait(timeout: .now() + 5), .success,
                           "timed out waiting for the first credential lookup",
                           file: file, line: line)
        }

        func releaseFirstLookup() { release.signal() }

        func value(for account: SecretAccount) -> String? {
            lock.lock()
            reads += 1
            let first = reads == 1
            lock.unlock()
            if first {
                started.signal()
                release.wait()
            }
            return returnsAccount ? account.rawValue : nil
        }

        func set(_ secret: String, for account: SecretAccount) throws {}
        func delete(_ account: SecretAccount) throws {}
    }

    /// Records which thread credential reads arrive on. The store itself is locked
    /// because the point of the move under test is that these reads no longer have
    /// the interface thread's implicit confinement.
    private final class ThreadRecordingSecretStore: SecretStore {
        private let lock = NSLock()
        private var firstLookup: ObjectIdentifier?

        var backendDescription: String { "test" }

        var firstLookupThread: ObjectIdentifier? {
            lock.lock()
            defer { lock.unlock() }
            return firstLookup
        }

        func value(for account: SecretAccount) -> String? {
            lock.lock()
            if firstLookup == nil { firstLookup = ObjectIdentifier(Thread.current) }
            lock.unlock()
            return nil
        }

        func set(_ secret: String, for account: SecretAccount) throws {}
        func delete(_ account: SecretAccount) throws {}
    }

    /// A `deliver` that enqueues callbacks rather than running them. The semaphore
    /// signals each enqueue, so a test can wait until the runner has reported and
    /// then deliver the callbacks by hand.
    private final class HopQueue {
        private var work: [() -> Void] = []
        private let lock = NSLock()
        private let semaphore = DispatchSemaphore(value: 0)

        var deliver: (@escaping () -> Void) -> Void {
            { [self] block in
                self.lock.lock()
                self.work.append(block)
                self.lock.unlock()
                self.semaphore.signal()
            }
        }

        /// Waits for `count` runner callbacks to be enqueued.
        func expect(_ count: Int, file: StaticString = #filePath, line: UInt = #line) {
            for _ in 0..<count {
                XCTAssertEqual(semaphore.wait(timeout: .now() + 5), .success,
                               "timed out waiting for a runner callback",
                               file: file, line: line)
            }
        }

        /// Delivers everything enqueued so far.
        func drain() {
            lock.lock()
            let pending = work
            work.removeAll()
            lock.unlock()
            pending.forEach { $0() }
        }
    }

    /// A `SnapshotCoalescer` `after` that fires immediately. The coalescer's own
    /// pacing is covered by its tests; here the session is what matters, and a
    /// timer that ran on a real clock would only make these tests slow and flaky.
    private func immediateAfter(_: TimeInterval, _ work: @escaping () -> Void) {
        work()
    }

    /// `deliver` has no default: the synchronous shortcut (`{ $0() }`) runs the
    /// runner's callbacks on the task's own thread, and the session relies on the
    /// hop for confinement. A test that took the shortcut would be the suite's one
    /// unsynchronized mutation path — so there isn't one.
    private func makeSession(
        runner: StubRunner,
        deliver: @escaping (@escaping () -> Void) -> Void
    ) -> ResearchSession {
        ResearchSession(
            thread: ResearchThread(),
            preferences: CorePreferences(store: MemorySettingsStore()),
            secrets: EphemeralSecretStore(),
            logSink: SilentLog(),
            attachmentStore: AttachmentStore(
                directory: FileManager.default.temporaryDirectory
                    .appendingPathComponent(UUID().uuidString)),
            makeRunner: { _, _, _ in runner },
            deliver: deliver,
            after: immediateAfter)
    }

    private func makeRetrySession(
        attachment: Attachment,
        storedData: Data,
        deliver: @escaping (@escaping () -> Void) -> Void
    ) throws -> (session: ResearchSession, capture: DataCapture, turnID: UUID) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("vervellum-retry-\(UUID().uuidString)")
        addTeardownBlock {
            try? FileManager.default.removeItem(at: directory)
        }
        let store = AttachmentStore(directory: directory)
        try store.write(storedData, for: attachment)

        var failed = ResearchTurn(question: "retry this")
        failed.level = .standard
        failed.stage = .failed
        failed.failure = "stub failure"
        failed.attachments = [attachment]
        var thread = ResearchThread()
        thread.turns = [failed]

        let runner = StubRunner()
        let capture = DataCapture()
        let session = ResearchSession(
            thread: thread,
            preferences: CorePreferences(store: MemorySettingsStore()),
            secrets: EphemeralSecretStore(),
            logSink: SilentLog(),
            attachmentStore: store,
            makeRunner: { _, _, bytes in
                capture.record(bytes(attachment))
                return runner
            },
            deliver: deliver,
            after: immediateAfter)
        return (session, capture, failed.id)
    }

    /// Settings with two key-bearing model profiles in the fallback chain, one search
    /// profile, and the reader account: four underlying secret reads when nothing is
    /// cancelled. The count matters because cancellation inside the first read must
    /// not merely stop runner construction after all the rest have already launched.
    private func multiCredentialSettings() -> ProviderSettings {
        let first = ModelProfile.new(name: "first", endpoint: "https://one.example", model: "model")
        let second = ModelProfile.new(name: "second", endpoint: "https://two.example", model: "model")
        let search = SearchProfile.new(name: "search", kind: .mcp,
                                       endpoint: "https://search.example")
        return ProviderSettings(modelProfiles: [first, second],
                                selectedModelID: first.id,
                                searchProfiles: [search],
                                selectedSearchID: search.id,
                                modelFallback: true)
    }

    // MARK: Tests

    /// Linux keyring reads are synchronous child processes. They belong to the
    /// research task: pressing Ask must not donate the interface thread to them.
    func testConcurrentTurnsKeepTheirOwnProviderWhileKeyLookupWaits() throws {
        let preferences = CorePreferences(store: MemorySettingsStore())
        let secrets = BlockingSecretStore(returnsAccount: true)
        let settings = multiCredentialSettings()
        let first = try XCTUnwrap(settings.modelProfiles.first)
        let second = try XCTUnwrap(settings.modelProfiles.last)
        preferences.providerSettings = settings
        let firstHops = HopQueue()
        let secondHops = HopQueue()
        func make(_ hops: HopQueue, expecting profile: ModelProfile) -> ResearchSession {
            ResearchSession(thread: ResearchThread(), preferences: preferences,
                            secrets: secrets, logSink: SilentLog(),
                            attachmentStore: AttachmentStore(directory: FileManager.default.temporaryDirectory
                                .appendingPathComponent(UUID().uuidString)),
                            makeRunner: { environment, _, _ in
                                XCTAssertEqual(environment.settings.selectedModel?.id, profile.id)
                                XCTAssertEqual(environment.modelKey, profile.secretAccount.rawValue)
                                return StubRunner()
                            }, deliver: hops.deliver, after: immediateAfter)
        }
        let earlier = make(firstHops, expecting: first)
        XCTAssertEqual(earlier.ask("first"), .started)
        secrets.waitForFirstLookup()
        var changed = settings
        changed.selectedModelID = second.id
        preferences.providerSettings = changed
        let later = make(secondHops, expecting: second)
        XCTAssertEqual(later.ask("second"), .started)
        secrets.releaseFirstLookup()
        firstHops.expect(2)
        secondHops.expect(2)
        firstHops.drain()
        secondHops.drain()
    }

    func testCredentialLookupRunsOffTheAskingThread() {
        let hops = HopQueue()
        let secrets = ThreadRecordingSecretStore()
        let runner = StubRunner()
        let session = ResearchSession(
            thread: ResearchThread(),
            preferences: CorePreferences(store: MemorySettingsStore()),
            secrets: secrets,
            logSink: SilentLog(),
            attachmentStore: AttachmentStore(
                directory: FileManager.default.temporaryDirectory
                    .appendingPathComponent(UUID().uuidString)),
            makeRunner: { _, _, _ in runner },
            deliver: hops.deliver,
            after: immediateAfter)
        let askingThread = ObjectIdentifier(Thread.current)

        XCTAssertEqual(session.ask("question"), .started)
        hops.expect(2)
        hops.drain()

        XCTAssertNotNil(secrets.firstLookupThread,
                        "credential lookup never happened")
        XCTAssertNotEqual(secrets.firstLookupThread, askingThread,
                          "the first key lookup still happened on the asking thread")
    }

    /// Cancellation before the first keyring read must stop that read from starting.
    /// The task is parked on a test semaphore first, so cancelling it is deterministic
    /// rather than a race with the cooperative pool's startup scheduling.
    func testCredentialEnvironmentDoesNotStartAfterCancellation() async {
        let secrets = BlockingSecretStore()
        let started = DispatchSemaphore(value: 0)
        let proceed = DispatchSemaphore(value: 0)
        let settings = CorePreferences(store: MemorySettingsStore()).providerSettings
        let construction: Task<ResearchRunner.Environment?, Never> = Task {
            started.signal()
            proceed.wait()
            return ResearchSession.uncancelledCredentialEnvironment(settings: settings,
                                                                      secrets: secrets)
        }

        XCTAssertEqual(started.wait(timeout: .now() + 5), .success,
                       "timed out waiting for the credential task to start")
        construction.cancel()
        proceed.signal()

        let environment = await construction.value
        XCTAssertNil(environment)
        XCTAssertEqual(secrets.readCount, 0,
                       "a cancelled task still launched a credential lookup")
    }

    /// An uncancelled construction walks every credential the settings can reach,
    /// including the fallback entries inside the model loop.
    func testCredentialEnvironmentCompletesWhenUncancelled() async {
        let secrets = BlockingSecretStore()
        let settings = multiCredentialSettings()
        let construction: Task<ResearchRunner.Environment?, Never> = Task {
            ResearchSession.uncancelledCredentialEnvironment(settings: settings,
                                                             secrets: secrets)
        }

        secrets.waitForFirstLookup()
        secrets.releaseFirstLookup()

        let environment = await construction.value
        XCTAssertNotNil(environment)
        XCTAssertEqual(secrets.readCount, 4,
                       "uncancelled construction did not read every configured credential")
    }

    /// Cancellation cannot interrupt the synchronous read itself, but it must bound
    /// what happens next: once the read returns, the cancelled turn starts neither
    /// runner construction nor any of the remaining credential reads.
    func testCredentialEnvironmentStopsAfterCancellationDuringLookup() async {
        let secrets = BlockingSecretStore()
        let settings = multiCredentialSettings()
        let construction: Task<ResearchRunner.Environment?, Never> = Task {
            ResearchSession.uncancelledCredentialEnvironment(settings: settings,
                                                             secrets: secrets)
        }

        secrets.waitForFirstLookup()
        construction.cancel()
        secrets.releaseFirstLookup()

        let environment = await construction.value
        XCTAssertNil(environment)
        XCTAssertEqual(secrets.readCount, 1,
                       "cancellation allowed later credential lookups to start")
    }

    func testACompletedRunSettlesTheSession() {
        let hops = HopQueue()
        let session = makeSession(runner: StubRunner(), deliver: hops.deliver)
        var changes = 0
        session.onChange = { _ in changes += 1 }

        XCTAssertEqual(session.ask("question"), .started)
        XCTAssertTrue(session.isRunning)
        XCTAssertEqual(changes, 1)   // the appended turn

        // One snapshot, then the finishing delivery.
        hops.expect(2)
        hops.drain()

        XCTAssertEqual(session.thread.turns.count, 1)
        XCTAssertEqual(session.thread.turns.first?.stage, .complete)
        XCTAssertEqual(session.thread.turns.first?.answer, "the answer")
        XCTAssertFalse(session.isRunning)
    }

    func testAskWhileRunningQueues() {
        // `deliver` is the session's confinement — the production hops land every
        // callback on one serial loop — so the synchronous default would let the
        // runner's callbacks mutate state on a pool thread while the test thread
        // calls `discard`. Every test routes through the queue for that reason.
        let hops = HopQueue()
        let gate = Gate()
        let runner = StubRunner(gate: gate)
        let session = makeSession(runner: runner, deliver: hops.deliver)

        XCTAssertEqual(session.ask("first"), .started)
        XCTAssertEqual(session.ask("second"), .queued)
        XCTAssertEqual(session.queue.count, 1)
        XCTAssertEqual(session.queue.first?.question, "second")
        hops.expect(1)   // the snapshot proves the runner is started and parked on the gate
        session.discard()
        // `Gate.wait` is not cancellation-aware: the cancelled task stays parked on
        // the gate unless it is released. The first callback is already counted above;
        // after the gate opens only the finish is still due. HopQueue's semaphore
        // counts arrivals whenever they land, so an early delivery is never missed.
        gate.release()
        hops.expect(1)   // the finish, dropped by the seal like the snapshot
        hops.drain()
    }

    func testTheFourthQuestionIsRefused() {
        // See `testAskWhileRunningQueues` for why `deliver` is never the
        // synchronous default: callbacks must not run on the runner's thread.
        let hops = HopQueue()
        let gate = Gate()
        let session = makeSession(runner: StubRunner(gate: gate), deliver: hops.deliver)
        session.ask("first")
        for i in 1...ResearchSession.maxQueued {
            XCTAssertEqual(session.ask("queued \(i)"), .queued)
        }
        XCTAssertEqual(session.ask("one too many"), .queueFull)
        XCTAssertEqual(session.queue.count, ResearchSession.maxQueued)
        hops.expect(1)   // as above, prove the runner is started before discarding it
        session.discard()
        // Release before waiting for the finish, as above — it arrives only after
        // the gate opens.
        gate.release()   // let the cancelled run finish rather than leak a parked task
        hops.expect(1)
        hops.drain()
    }

    func testACompletedRunStartsTheNextQueuedQuestion() {
        let hops = HopQueue()
        let runner = StubRunner()
        let session = makeSession(runner: runner, deliver: hops.deliver)

        session.ask("first")
        XCTAssertEqual(session.ask("second"), .queued)

        hops.expect(2)
        hops.drain()

        // The finish of "first" starts "second" inside the same drain, so a second
        // pair of callbacks is enqueued for it.
        hops.expect(2)
        hops.drain()

        XCTAssertEqual(runner.runCount, 2)
        XCTAssertEqual(session.queue.count, 0)
        XCTAssertEqual(session.thread.turns.map(\.question), ["first", "second"])
        XCTAssertTrue(session.thread.turns.allSatisfy { $0.stage == .complete })
        XCTAssertFalse(session.isRunning)
    }

    func testAFailedRunHandsTheQueueBack() {
        let hops = HopQueue()
        let session = makeSession(runner: StubRunner(fails: true), deliver: hops.deliver)
        var returned: [ResearchSession.QueuedQuestion] = []
        session.onQueueReturned = { _, questions in returned = questions }

        session.ask("first")
        session.ask("second")
        session.ask("third")

        hops.expect(2)
        hops.drain()

        XCTAssertEqual(session.thread.turns.first?.stage, .failed)
        XCTAssertTrue(session.queue.isEmpty)
        XCTAssertEqual(returned.map(\.question), ["second", "third"])
        XCTAssertFalse(session.isRunning)
    }

    func testCancelReturnsTheQueueAndMarksTheTurnCancelled() {
        let hops = HopQueue()
        let gate = Gate()
        let session = makeSession(runner: StubRunner(gate: gate), deliver: hops.deliver)
        var returned: [ResearchSession.QueuedQuestion] = []
        session.onQueueReturned = { _, questions in returned = questions }

        session.ask("first")
        session.ask("second")
        hops.expect(1)   // the runner is parked behind the gate before Stop races it
        session.cancel()

        XCTAssertEqual(returned.map(\.question), ["second"])
        XCTAssertTrue(session.queue.isEmpty)
        XCTAssertFalse(session.isRunning)
        XCTAssertEqual(session.thread.turns.first?.stage, .cancelled)

        // The cancelled run still reports back; its landing changes nothing. The
        // snapshot was already counted before Stop, so only the finish is due here.
        gate.release()
        hops.expect(1)
        hops.drain()
        XCTAssertEqual(session.thread.turns.first?.stage, .cancelled)
        XCTAssertFalse(session.isRunning)
    }

    func testReturnedAttachmentsMustFitOneQuestionBeforeSendingOrQueuing() {
        let hops = HopQueue()
        let session = makeSession(runner: StubRunner(), deliver: hops.deliver)
        let files = (0...AttachmentIntake.maximumPerQuestion).map { i in
            let file = Attachment(kind: .image, name: "file-\(i).png", mediaType: "image/png", byteCount: 1)
            return PendingAttachment(attachment: file, data: Data([UInt8(i)]))
        }
        XCTAssertEqual(session.ask("combined", attachments: files), .ignored)
        XCTAssertFalse(session.isRunning)
        XCTAssertTrue(session.thread.turns.isEmpty)
        XCTAssertEqual(session.ask("first"), .started)
        XCTAssertEqual(session.ask("combined", attachments: files), .ignored)
        XCTAssertTrue(session.queue.isEmpty)
        XCTAssertEqual(session.ask("smaller", attachments: Array(files.dropLast())), .queued)
        XCTAssertEqual(session.queue.first?.attachments.count, AttachmentIntake.maximumPerQuestion)
        session.discard()
    }

    func testCancelReturnsAttachmentsBeforePublishingTheStoppedRun() {
        let hops = HopQueue()
        let gate = Gate()
        let runner = StubRunner(gate: gate)
        let session = makeSession(runner: runner, deliver: hops.deliver)
        let attachment = Attachment(kind: .image, name: "waiting.png", mediaType: "image/png", byteCount: 4)
        let pending = PendingAttachment(attachment: attachment, data: Data([0x89, 0x50, 0x4E, 0x47]))
        session.ask("first")
        hops.expect(1)
        hops.drain()
        session.ask("second", mode: .deep, attachments: [pending])
        session.ask("third", mode: .direct)
        var events: [String] = []
        session.onChange = {
            events.append("change:\($0.queue.count):\($0.isRunning):\($0.thread.turns.last?.stage.rawValue ?? "missing")")
        }
        session.onQueueReturned = { state, questions in
            events.append("returned")
            XCTAssertTrue(state.queue.isEmpty)
            XCTAssertTrue(state.isRunning)
            XCTAssertEqual(questions.map(\.question), ["second", "third"])
            XCTAssertEqual(questions.map(\.mode), [.deep, .direct])
            XCTAssertEqual(questions.first?.attachments.first?.attachment, attachment)
            XCTAssertEqual(questions.first?.attachments.first?.data, pending.data)
        }
        session.onRunningChange = { events.append("running:\($0.isRunning)") }

        session.cancel()
        session.cancel()

        XCTAssertEqual(events, ["change:0:true:answering", "returned",
                                "change:0:false:cancelled", "running:false"])
        XCTAssertEqual(session.thread.turns.first?.answer, "partial")
        gate.release()
        hops.expect(1)
        hops.drain()
        XCTAssertEqual(session.thread.turns.first?.stage, .cancelled)
        XCTAssertEqual(runner.runCount, 1, "Neither Stop nor late completion may start queued work")
        XCTAssertEqual(events.count, 4, "Late completion must not publish over Stop")
    }

    func testCancelAnIdleSessionDoesNotPublishChanges() {
        let hops = HopQueue()
        let session = makeSession(runner: StubRunner(), deliver: hops.deliver)
        session.onChange = { _ in XCTFail("An idle Stop changed the thread") }
        session.onRunningChange = { _ in XCTFail("An idle Stop changed running state") }
        session.onQueueReturned = { _, _ in XCTFail("An idle Stop returned a question") }

        session.cancel()
        session.cancel()

        XCTAssertTrue(session.thread.turns.isEmpty)
        XCTAssertFalse(session.isRunning)
    }

    func testDiscardStopsTheRunAndSealsIt() {
        let hops = HopQueue()
        let gate = Gate()
        let runner = StubRunner(gate: gate)
        let session = makeSession(runner: runner, deliver: hops.deliver)
        var changes = 0
        session.onChange = { _ in changes += 1 }
        var returned: [ResearchSession.QueuedQuestion] = []
        session.onQueueReturned = { _, questions in returned = questions }

        session.ask("first")
        session.ask("second")
        hops.expect(1)   // prove the runner is started before discarding its session
        session.discard()

        XCTAssertTrue(session.isDiscarded)
        XCTAssertFalse(session.isRunning)
        XCTAssertTrue(session.queue.isEmpty)
        XCTAssertTrue(returned.isEmpty)   // a deleted thread's queue is not handed back

        // A discarded session takes no new questions…
        XCTAssertEqual(session.ask("later"), .ignored)
        // …and the finishing run's callbacks change nothing: the turn keeps the
        // `.queued` stage it was appended with, which is why a deleted thread cannot
        // be re-saved with its late answer attached.
        gate.release()
        hops.expect(1)
        hops.drain()
        XCTAssertEqual(session.thread.turns.first?.stage, .queued)
    }

    func testRetryAsksTheTurnsQuestionAgain() {
        let hops = HopQueue()
        let runner = StubRunner(fails: true)
        let session = makeSession(runner: runner, deliver: hops.deliver)

        session.ask("question")
        hops.expect(2)
        hops.drain()
        XCTAssertEqual(session.thread.turns.first?.stage, .failed)

        // Now a succeeding runner for the retry — `makeRunner` answers whatever the
        // session asks for, so the second attempt gets its own script.
        let retryRunner = StubRunner()
        let retried = ResearchSession(
            thread: session.thread,
            preferences: CorePreferences(store: MemorySettingsStore()),
            secrets: EphemeralSecretStore(),
            logSink: SilentLog(),
            attachmentStore: AttachmentStore(
                directory: FileManager.default.temporaryDirectory
                    .appendingPathComponent(UUID().uuidString)),
            makeRunner: { _, _, _ in retryRunner },
            deliver: hops.deliver,
            after: immediateAfter)
        retried.retry(session.thread.turns.first!.id)

        hops.expect(2)
        hops.drain()
        XCTAssertEqual(retryRunner.runCount, 1)
        XCTAssertEqual(retried.thread.turns.count, 1)
        XCTAssertEqual(retried.thread.turns.first?.stage, .complete)
    }

    func testRetryRestoresOnlyBytesThatStillMatchTheirRecord() throws {
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        let valid = Attachment(kind: .image, name: "shot.png", mediaType: "image/png",
                               byteCount: png.count)
        let validHops = HopQueue()
        let restored = try makeRetrySession(attachment: valid, storedData: png,
                                            deliver: validHops.deliver)

        restored.session.retry(restored.turnID)

        XCTAssertEqual(restored.session.thread.turns.last?.attachments, [valid])
        XCTAssertFalse(restored.session.thread.turns.last?.notices.contains(.attachmentMissing)
                       ?? true)
        restored.capture.expectRead()
        XCTAssertEqual(restored.capture.value, png)
        validHops.expect(2)
        validHops.drain()
        XCTAssertEqual(restored.capture.readCount, 1)

        let mismatches: [(String, Attachment)] = [
            ("size", Attachment(kind: .image, name: "shot.png", mediaType: "image/png",
                                byteCount: png.count - 1)),
            ("media type", Attachment(kind: .image, name: "shot.png",
                                      mediaType: "image/jpeg", byteCount: png.count)),
            ("kind", Attachment(kind: .text, name: "shot.png", mediaType: "image/png",
                                byteCount: png.count)),
        ]
        for (label, record) in mismatches {
            let hops = HopQueue()
            let setup = try makeRetrySession(attachment: record, storedData: png,
                                             deliver: hops.deliver)
            setup.session.retry(setup.turnID)

            XCTAssertTrue(setup.session.thread.turns.last?.attachments.isEmpty == true, label)
            XCTAssertTrue(setup.session.thread.turns.last?.notices.contains(.attachmentMissing)
                          == true, label)
            setup.capture.expectRead()
            XCTAssertNil(setup.capture.value, label)
            hops.expect(2)
            hops.drain()
            XCTAssertEqual(setup.capture.readCount, 1, label)
        }
    }

    /// Editing a question brings back what it was asked with, as copies of their own.
    func testEditingRestoresVerifiedCopiesOfAttachments() throws {
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        let record = Attachment(kind: .image, name: "shot.png", mediaType: "image/png",
                                byteCount: png.count)
        let hops = HopQueue()
        let setup = try makeRetrySession(attachment: record, storedData: png, deliver: hops.deliver)
        var turn = try XCTUnwrap(setup.session.thread.turns.first { $0.id == setup.turnID })

        let copy = try XCTUnwrap(setup.session.restoredAttachments(for: turn).first)
        XCTAssertEqual(copy.data, png)
        XCTAssertEqual(copy.attachment.name, record.name)
        XCTAssertNotEqual(copy.attachment.id, record.id)

        turn.attachments = [Attachment(kind: .text, name: "shot.png", mediaType: "image/png",
                                       byteCount: png.count)]
        XCTAssertTrue(setup.session.restoredAttachments(for: turn).isEmpty,
                      "bytes that do not match their record stay out")
    }

    func testLocalTurnsStayOutOfHistoryAndPersistence() {
        let hops = HopQueue()
        var seenHistory: [[String]] = []
        let runner = StubRunner()
        let session = ResearchSession(
            thread: ResearchThread(),
            preferences: CorePreferences(store: MemorySettingsStore()),
            secrets: EphemeralSecretStore(),
            logSink: SilentLog(),
            attachmentStore: AttachmentStore(
                directory: FileManager.default.temporaryDirectory
                    .appendingPathComponent(UUID().uuidString)),
            makeRunner: { _, _, _ in
                RecordingRunner(inner: runner, record: { seenHistory.append($0.map(\.question)) })
            },
            deliver: hops.deliver,
            after: immediateAfter)

        var turn = ResearchTurn(question: "")
        turn.answer = "help text"
        turn.stage = .complete
        session.appendLocalTurn(turn)

        XCTAssertEqual(session.thread.turns.count, 1)
        XCTAssertTrue(session.persistableThread.turns.isEmpty)

        session.ask("real question")
        hops.expect(2)
        hops.drain()
        XCTAssertEqual(seenHistory, [[]])   // the local turn was not sent as history
    }

    func testALocalTurnDoesNotAgeTheConversation() {
        let hops = HopQueue()
        let original = Date(timeIntervalSince1970: 1_700_000_000)
        var thread = ResearchThread()
        thread.updatedAt = original
        var real = ResearchTurn(question: "Earlier question")
        real.stage = .complete
        real.answer = "Earlier answer."
        thread.turns = [real]
        let session = ResearchSession(
            thread: thread,
            preferences: CorePreferences(store: MemorySettingsStore()),
            secrets: EphemeralSecretStore(),
            logSink: SilentLog(),
            attachmentStore: AttachmentStore(
                directory: FileManager.default.temporaryDirectory
                    .appendingPathComponent(UUID().uuidString)),
            makeRunner: { _, _, _ in StubRunner() },
            deliver: hops.deliver,
            after: immediateAfter)

        var notice = ResearchTurn(question: "")
        notice.answer = "Copied the answer."
        notice.stage = .complete
        session.appendLocalTurn(notice)

        XCTAssertEqual(session.thread.turns.count, 2)
        XCTAssertEqual(session.persistableThread.turns, [real])
        XCTAssertEqual(session.persistableThread.updatedAt, original)
    }

    func testARealTurnStillAdvancesUpdatedAt() {
        let hops = HopQueue()
        let original = Date(timeIntervalSince1970: 1_700_000_000)
        var thread = ResearchThread()
        thread.updatedAt = original
        let session = ResearchSession(
            thread: thread,
            preferences: CorePreferences(store: MemorySettingsStore()),
            secrets: EphemeralSecretStore(),
            logSink: SilentLog(),
            attachmentStore: AttachmentStore(
                directory: FileManager.default.temporaryDirectory
                    .appendingPathComponent(UUID().uuidString)),
            makeRunner: { _, _, _ in StubRunner() },
            deliver: hops.deliver,
            after: immediateAfter)

        session.ask("Real question")

        XCTAssertGreaterThan(session.thread.updatedAt, original)
        hops.expect(2)
        hops.drain()
    }
}
