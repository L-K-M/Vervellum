import Foundation
import Combine

/// The macOS front end's observable wrapper around the shared `ThreadArchive`.
///
/// The archive holds every persistence rule — atomic writes, the `.bak` rotation,
/// `0600` permissions, the read-only guard against a newer document, and the "history
/// off means the bytes are gone" behaviour — and is compiled into the Linux build too.
/// This class exists only because `ObservableObject` comes from Combine, which does not
/// exist on Linux.
final class ThreadStore: ObservableObject {

    /// Mirrors the archive's library so SwiftUI can observe it.
    @Published private(set) var library: ThreadLibrary

    private let archive: ThreadArchive
    /// The bytes behind the attachments the library's turns refer to. Owned here because
    /// this type is what knows when a thread stops existing, which is the only thing that
    /// can strand them.
    let attachmentStore: AttachmentStore
    /// Where those bytes are, for the one message that has to name it.
    private let attachmentsDirectory: URL
    /// Why the last erase left the attachment bytes in place, if it did. Kept beside the
    /// archive's own `eraseFailure` and reported through it, so Settings has one place
    /// to look and the user is never told "erased" over a directory of screenshots that
    /// are still there.
    private var attachmentEraseFailure: String?
    /// When the attachments were last asked to be erased, until they have been.
    ///
    /// Set even when the thread file's failure held the attachment erase back, so
    /// whatever later clears that failure can finish the job. A time rather than a
    /// flag: threads started after it keep their attachments when the erase is retried.
    private var pendingAttachmentErase: Date?
    /// The last published write/backup failures, main-thread only.
    ///
    /// `storageFailure` is read while SwiftUI evaluates a body, and a
    /// `queue.sync` there would park the main thread behind an in-flight
    /// debounced write. The snapshot is refreshed by `onFailureChanged`, the
    /// same hook that republishes, so the render reads a value that is never
    /// more than one publish behind and never waits for the archive's queue.
    private var publishedWriteFailures: (save: String?, backup: String?) = (nil, nil)

    init(fileURL: URL = ThreadStore.defaultURL,
         fileManager: FileManager = .default,
         historyEnabled: Bool = true,
         keptThreads: Int = ThreadLibrary.defaultKeptThreads,
         debounce: TimeInterval = 1.0) {
        archive = ThreadArchive(fileURL: fileURL, fileManager: fileManager,
                                historyEnabled: historyEnabled, keptThreads: keptThreads,
                                debounce: debounce)
        // Through a local, so the wiring never reaches through a partly built `self`.
        let directory = AttachmentStore.directory(besideThreadFile: fileURL)
        attachmentsDirectory = directory
        attachmentStore = AttachmentStore(directory: directory, fileManager: fileManager)
        library = archive.library
        // At launch, once, because this is the moment a crash between a delete and its
        // save shows up as bytes nothing refers to. Everything else that can strand an
        // attachment — a delete, a prune, an erase — sweeps as it happens. The
        // writability gate lives in `sweepAttachments` itself: launching with history
        // off empties the library in memory and erases the file
        // (ThreadArchive.swift:151, :161), and when that erase fails the file survives
        // with every thread in it, still naming these bytes — a sweep against the
        // empty library would take all of them, and the reader who fixes the
        // permissions and turns history back on would get their conversations back
        // with every picture gone.
        sweepAttachments()
        // A write or backup failure is not a library change, so `onChange` does not
        // fire for it. Without this hook the Settings warning would stay on screen
        // until something else republished the store.
        if archive.eraseFailure != nil { pendingAttachmentErase = Date() }
        // Always a hop, even on the main thread: the hook can be running inside the
        // archive's own `queue.sync`, where reading the failures back would deadlock.
        archive.onFailureChanged = { [weak self] in
            DispatchQueue.main.async {
                guard let self else { return }
                self.publishedWriteFailures = self.archive.storageFailures()
                self.objectWillChange.send()
            }
        }
        archive.onChange = { [weak self] in
            guard let self else { return }
            // The archive is driven from the main thread by this app, but the callback
            // is not contractually main-threaded — hop rather than assume.
            if Thread.isMainThread {
                self.library = self.archive.library
            } else {
                DispatchQueue.main.async { self.library = self.archive.library }
            }
        }
        publishedWriteFailures = archive.storageFailures()
    }

    /// Where this app's attachment bytes go, under the default configuration.
    ///
    /// A default argument and nothing more. The live engine is handed *this* store's
    /// `attachmentStore` at the composition root, because "the directory the engine
    /// writes to" and "the directory this type sweeps" have to be the same directory and
    /// this is computed from `defaultURL` — so a store built over some other `fileURL`,
    /// as a test or a preview does, would sweep one folder while an engine holding the
    /// default swept another. One instance per directory is the only version of that
    /// which cannot drift.
    static var attachmentDirectory: URL {
        AttachmentStore.directory(besideThreadFile: defaultURL)
    }

    /// `~/Library/Application Support/Vervellum/threads.json`.
    static var defaultURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Vervellum", isDirectory: true)
            .appendingPathComponent("threads.json")
    }

    // MARK: Forwarding

    var isReadOnly: Bool { archive.isReadOnly }
    /// Why the last erase left something in place, if it did. Read after `library`
    /// republishes, which every erase triggers.
    ///
    /// The thread file's failure first: it is the larger part of what the user asked to
    /// be gone, and a folder of pictures beside a file that would not delete is the
    /// smaller half of the same problem.
    ///
    /// Both of them, when both failed. `??` reported the thread file and said nothing
    /// about the folder of screenshots that was also still there — and broken permissions
    /// on the container above them is one cause that fails both at once. A reader who
    /// fixes the file and sees the warning clear would never learn the images survived.
    ///
    /// The unreadable-document failure joins them: it is the same sentence shape, the
    /// same Settings line, and a different problem from erasure — nothing is being
    /// deleted, and nothing will be written until the file can be read.
    var eraseFailure: String? {
        let failures = [archive.eraseFailure, archive.readFailure, attachmentEraseFailure]
            .compactMap { $0 }
        return failures.isEmpty ? nil : failures.joined(separator: " ")
    }

    /// Why the stored document could not be read. Not retryable from here — the
    /// reader has to repair the file or its permissions — so it is shown without
    /// the retry button the actionable failures carry.
    var readFailure: String? { archive.readFailure }

    /// Every storage problem the retry button can act on: the write, the backup
    /// copy, the erase and the attachment sweep. One string because Settings shows
    /// one line; the retry is one action because it re-runs whichever failed.
    var storageFailure: String? {
        // The write/backup pair is the main-thread snapshot above; the erase
        // failures are main-thread state. Nothing here touches the archive queue.
        let writeFailures = publishedWriteFailures
        let failures = [writeFailures.save, writeFailures.backup,
                        archive.eraseFailure, attachmentEraseFailure]
            .compactMap { $0 }
        return failures.isEmpty ? nil : failures.joined(separator: " ")
    }

    /// Re-runs the operation behind `storageFailure`.
    ///
    /// A failed erase is retried first, and the attachment bytes only once the thread
    /// file actually went: an erase that could not remove the threads leaves them
    /// naming those bytes. That half takes only what was stored when the erase was
    /// asked for, never the attachments of threads started since.
    func retryStorage() {
        var erased = false
        if archive.eraseFailure != nil {
            archive.retryErase()
            erased = archive.eraseFailure == nil
        }
        finishPendingAttachmentErase()
        defer { objectWillChange.send() }
        guard !erased else {
            // The erase made the write failures moot and dropped their snapshot, and
            // the archive schedules its own save of anything started since. Drop the
            // published copy too, so the banner clears without waiting for the hop.
            publishedWriteFailures = (nil, nil)
            return
        }
        // The snapshot, not the queue: this runs from a button tap, and the
        // warning the reader is answering was published through it.
        let writeFailures = publishedWriteFailures
        if writeFailures.save != nil || writeFailures.backup != nil {
            archive.retrySave()
        }
    }

    var isHistoryEnabled: Bool {
        get { archive.isHistoryEnabled }
        set {
            // Guarded for the reason `keptThreads` below is: `AppDelegate` forwards this
            // on *every* preference change, and most of them are a width drag or a text
            // size step. The archive's own observer already ignores a repeat, so this is
            // about not redrawing the thread list for a setting that never moved.
            guard archive.isHistoryEnabled != newValue else { return }
            objectWillChange.send()
            archive.isHistoryEnabled = newValue
            // The thread file first, and the bytes only if it actually went. Turning
            // history off erases the thread file, so the bytes beside it go too — "off"
            // has always meant the stored conversation is gone, and a directory of
            // screenshots left behind would be the part of it nobody thought to check.
            //
            // But an erase that *failed* leaves those threads on disk still naming these
            // bytes, and taking the pictures anyway would answer a refusal with the one
            // loss the refusal was reporting had not happened. In this order every way
            // this can end badly ends in bytes nothing refers to, which the launch sweep
            // collects; the other order ended in threads that survived pointing at
            // nothing, which nothing heals. A crash between the two lines lands the same
            // way round.
            //
            // The ordering costs the failure no visibility. The announcement above
            // covers every mutation made synchronously after it, because the read
            // happens once this call has returned.
            //
            // And it rests on one thing worth naming, because the archive takes a
            // `debounce` and a reader is right to wonder: **`ThreadArchive` erases
            // synchronously**. It is the *save* that is debounced there; the erase goes
            // through the same write queue with `queue.sync` — cancelling any pending
            // save on the way — and records the outcome before returning. So the line
            // above has already set, or cleared, `eraseFailure` by the time the line
            // below reads it. If that ever stops being true this gate reads the
            // *previous* operation's nil and takes the pictures out of threads that
            // survived the failure, so the erase would have to move into whatever
            // completion the archive grew instead.
            guard !newValue else {
                // Switching history on retries a failed thread erase, so the half that
                // failure held back may now be able to finish.
                finishPendingAttachmentErase()
                return
            }
            pendingAttachmentErase = Date()
            if archive.eraseFailure == nil { eraseAttachments() }
        }
    }

    /// How many past threads are kept. Setting it prunes at once — see
    /// `ThreadArchive.keptThreads`.
    var keptThreads: Int {
        get { archive.keptThreads }
        set {
            // `AppDelegate` assigns this on *every* preference change, because the archive
            // reads the limit when it is built. Most of those changes are a width drag or
            // a text-size step, and announcing one as a thread change would redraw the
            // thread list and its counter for a setting that never moved.
            guard archive.keptThreads != newValue else { return }
            objectWillChange.send()
            // No re-read of `library` after this. The archive's own observer calls
            // `onChange` when the prune drops something, and this type's handler is what
            // assigns `library` — synchronously, because the assignment above happens on
            // the main thread and the handler only hops when it is not. A defensive
            // re-read here would be a second path doing the first one's job.
            archive.keptThreads = newValue
            // A lower limit drops threads, and their attachments go with them.
            sweepAttachments()
        }
    }

    /// Called once a thread is gone — `delete` with its id, `deleteAll` with nil —
    /// so whoever owns the running sessions can discard the one that was working on
    /// it. Wired by `AppDelegate`; nil until then.
    ///
    /// Fired *after* the archive has tombstoned the id, which is the order that keeps
    /// the guarantee: the discard can produce a save of another thread on its way out,
    /// and that save must find the tombstone already standing.
    var onRemove: ((UUID?) -> Void)?

    func save(_ thread: ResearchThread) { archive.save(thread) }

    func delete(id: UUID) {
        if archive.isHistoryEnabled, archive.libraryIsTrustworthy, !archive.isReadOnly,
           archive.eraseFailure == nil, archive.library.threads.contains(where: { $0.id == id }) {
            guard archive.deleteDurably(id: id) else { return }
        } else {
            // Session-only threads still need a tombstone for late callbacks.
            archive.delete(id: id)
        }
        onRemove?(id)
        sweepAttachments()
    }

    func deleteAll() {
        // Everything, rather than a sweep: a sweep keeps what is still referenced, and
        // after this nothing is. A library the user asked to be gone should not leave
        // the pictures behind.
        archive.deleteAll()
        onRemove?(nil)
        pendingAttachmentErase = Date()
        // And the thread file first, for the reason `isHistoryEnabled` gives: a delete
        // that could not remove the threads leaves them naming these bytes, so taking
        // the bytes would destroy pictures out of conversations the user still has.
        // On the same synchronous-erase invariant recorded there.
        guard archive.eraseFailure == nil else { return }
        objectWillChange.send()
        eraseAttachments()
    }

    func flush() { archive.flush() }

    // MARK: Attachments

    /// The bytes for one of a turn's attachments, for a panel that wants to show it
    /// again. Nil when they are gone, which a reopened thread has to be able to survive.
    func attachmentData(for attachment: Attachment) -> Data? {
        attachmentStore.data(for: attachment)
    }

    /// Erases the attachment bytes, keeping the outcome for `eraseFailure`.
    ///
    /// Vervellum's own words rather than the file manager's, exactly as `ThreadArchive`
    /// does it: the message is shown in Settings, and the folder is the one thing the
    /// user needs in order to go and fix it.
    private func eraseAttachments() {
        do {
            try attachmentStore.removeAll()
            pendingAttachmentErase = nil
            attachmentEraseFailure = nil
        } catch {
            attachmentEraseFailure = attachmentEraseMessage
        }
        objectWillChange.send()
    }

    /// Finishes an attachment erase that could not complete when it was asked for.
    ///
    /// Never `removeAll`, which is only right at the moment of asking.
    private func finishPendingAttachmentErase() {
        guard let cutoff = pendingAttachmentErase, archive.eraseFailure == nil else { return }
        do {
            try attachmentStore.removeStored(notNewerThan: cutoff, keeping: liveAttachmentIDs)
            pendingAttachmentErase = nil
            attachmentEraseFailure = nil
        } catch {
            attachmentEraseFailure = attachmentEraseMessage
        }
        objectWillChange.send()
    }

    private var attachmentEraseMessage: String {
        "Could not delete everything in \(attachmentsDirectory.path). The "
            + "folder may be read-only, or a file in it locked; the images in it are "
            + "still there."
    }

    /// Deletes the bytes of every attachment no thread in the library refers to any more.
    ///
    /// Called where something can *stop* being referenced — a delete, a prune, an erase,
    /// and once at launch — rather than on every save. A save happens for each streamed
    /// chunk of an answer, and a directory listing per chunk would buy nothing: no chunk
    /// has ever dropped an attachment.
    ///
    /// Two different things are safe here for two different reasons, and the comment
    /// used to name only one of them. The *run* is safe because a running turn is sent
    /// the bytes it was given rather than the bytes on disk — see `ResearchEngine.start`.
    /// The *record* is safe because `sweep` spares files younger than its grace window:
    /// bytes are written when the turn is created, and the first save that puts that turn
    /// in the library rides the first streamed chunk, so there is a gap in which they are
    /// on disk and referred to by nothing this can see. Without the grace window a delete
    /// landing in that gap would take them, and the transcript would keep a turn naming a
    /// file whose bytes are gone.
    private func sweepAttachments() {
        // Never on a library that could not be read. A corrupt or half-written thread
        // file leaves an empty library behind, and sweeping against that would delete
        // every attachment while the file — and its `.bak` — still name them. Deleting
        // is the one thing here that cannot be undone.
        guard archive.libraryIsTrustworthy else { return }
        // Never when the change that prompted the sweep may not reach disk. `delete` and
        // the `keptThreads` prune drop the thread in memory and schedule a debounced
        // save; on a read-only archive, or after an erase that failed, the on-disk
        // threads.json still names the attachments, and sweeping now would resurrect
        // the thread on the next launch with its pictures gone. `deleteAll` already
        // gates on the same invariant — this puts it in the one place every caller
        // shares, and the launch sweep above (in `init`) no longer needs its own.
        // The `isReadOnly` half is belt-and-braces: a newer-version document already
        // fails `libraryIsTrustworthy` above, so the sweep never reached here for it.
        guard !archive.isReadOnly, archive.eraseFailure == nil else { return }
        // Never while the file still holds threads the list leaves out. Raising the limit
        // brings them back, which is what the archive's own warning advises, and doing
        // that in Settings ends up here as well.
        archive.flush()
        guard !archive.hidesStoredThreads, archive.storageFailures().save == nil else { return }
        // `archive.library`, not the published mirror beside it. `onChange` hops to the
        // main thread when it is not on it, so the copy this object publishes can be one
        // delivery behind the archive that a delete has already changed — and a sweep
        // reading it would find a deleted thread's attachments still referenced and keep
        // them until the next launch. The error direction is safe, which is exactly why
        // it would never be noticed.
        guard let recovery = archive.recoveryAttachmentIDs else { return }
        attachmentStore.sweep(keeping: liveAttachmentIDs.union(recovery))
    }

    /// The attachments the library's turns still name.
    private var liveAttachmentIDs: Set<UUID> {
        Set(archive.library.threads
            .flatMap(\.turns)
            .flatMap(\.attachments)
            .map(\.id))
    }
}
