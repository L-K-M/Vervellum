#if os(Linux)
import Foundation

/// Assembles the platform pieces the shared core needs on Linux: where settings live,
/// where secrets live, where threads live.
///
/// The macOS app does the same assembly in its `AppDelegate` with `UserDefaults`, the
/// Keychain and Application Support. Everything above this line — the pipeline, the
/// prompts, the parsers, the archive — is identical between them; this is the whole of
/// the difference.
final class LinuxEnvironment {

    /// Shared by the panel and the command line, so both see the same settings and the
    /// same thread history within one process.
    static let shared = LinuxEnvironment()

    let settingsStore: SettingsStore
    let preferences: CorePreferences
    let secrets: SecretStore
    let archive: ThreadArchive
    /// The bytes behind the attachments the threads refer to, beside the thread file.
    let attachments: AttachmentStore
    /// The archive's own path, kept so deletion warnings can name the folder truthfully.
    private let archiveFile: URL
    private var eraseCutoff: Date?
    private(set) var attachmentEraseFailure: String?

    init(settingsFile: URL = LinuxPaths.settingsFile,
         threadsFile: URL = LinuxPaths.threadsFile,
         secrets: SecretStore = LinuxSecretStore(),
         fileManager: FileManager = .default) {
        // Built through locals so the wiring below never has to reach through a
        // partially initialised `self`.
        let store = JSONFileSettingsStore(url: settingsFile)
        let corePreferences = CorePreferences(store: store)
        let threadArchive = ThreadArchive(fileURL: threadsFile, fileManager: fileManager,
                                          historyEnabled: corePreferences.historyEnabled,
                                          keptThreads: corePreferences.keptThreads)

        let attachmentDirectory = AttachmentStore.directory(besideThreadFile: threadsFile)
        let attachmentStore = AttachmentStore(directory: attachmentDirectory, fileManager: fileManager)

        settingsStore = store
        preferences = corePreferences
        self.secrets = secrets
        archive = threadArchive
        attachments = attachmentStore
        archiveFile = threadsFile

        // Once, at launch, and only here. A thread stops being referenced when the
        // archive prunes it or a crash interrupted a write, and neither says so out
        // loud; sweeping by reachability at the one moment the whole library is in hand
        // costs a directory listing and cannot delete anything a thread still names.
        //
        // Never on a library that could not be read. A corrupt or half-written thread
        // file leaves an empty library behind, and sweeping against that would delete
        // every attachment while the file — and its `.bak` — still name them. Deleting
        // is the one thing here that cannot be undone.
        if corePreferences.historyEnabled, threadArchive.libraryIsTrustworthy {
            // Not while the file still holds threads the list leaves out: raising the
            // limit brings them back, and their pictures have to be there then.
            if !threadArchive.hidesStoredThreads, let recovery = threadArchive.recoveryAttachmentIDs {
                attachmentStore.sweep(keeping: Set(threadArchive.library.threads
                    .flatMap { $0.turns }
                    .flatMap { $0.attachments }
                    .map { $0.id }).union(recovery))
            }
        } else if corePreferences.historyEnabled {
            // The library could not be read, so nothing here can say what a thread still
            // names, so keep all of their bytes.
            StandardErrorLog().write(.warning, "Could not read the thread library, so "
                + "nothing in \(attachmentDirectory.path) was removed: an attachment "
                + "cannot be shown to be unreferenced while the threads that would "
                + "name it are unreadable.")
        } else if !LinuxEnvironment.threadFileSurvives(threadsFile) {
            // History off means the stored conversation is gone — not merely unwritten.
            // `ThreadArchive.eraseEverything` removes the thread file *and* its `.bak`
            // when history is off, and this is the check that it actually did: with both
            // gone there is no record left that could still name these bytes.
            //
            // Checked rather than assumed, because "history is off" and "the thread file
            // is gone" are two facts written at two moments, and the second can fail on
            // its own. An erase refused by a read-only folder sets `eraseFailure` on an
            // archive that does not survive the process — so the *next* launch reads a
            // setting that says off, finds a thread file nobody erased, and would delete
            // every picture those threads still name. That is the same hazard the
            // `libraryIsTrustworthy` guard above exists for, arriving down the other
            // branch, and deleting is the one thing here that cannot be undone.
            //
            // A directory of screenshots beside an erased thread file is the part of
            // "off" that nobody thinks to check.
            //
            // Said out loud when it fails, on the same channel the archive uses for the
            // thread file: a start-up that leaves the pictures behind under a setting
            // that promises otherwise should not be silent about it.
            do {
                try attachmentStore.removeAll()
            } catch {
                eraseCutoff = Date()
                attachmentEraseFailure = "Some saved attachments could not be removed."
                // The error, not only the guess after it: EACCES, ENOSPC and EBUSY all
                // land here and want different answers, and the path is already in this
                // line — so naming the cause adds nothing the message did not disclose.
                //
                // "Whatever is left", not "the images are still there": `removeAll` is a
                // recursive remove, which can fail part-way with some of the directory
                // already gone. A log that promised survival would send whoever reads it
                // looking for pictures that are not there.
                StandardErrorLog().write(.warning, "Could not delete "
                    + "\(attachmentDirectory.path): \(ResearchError.safeLabel(for: error)). "
                    + "The folder may be read-only, or a "
                    + "file in it locked; whatever is still in it was left in place.")
            }
        } else {
            eraseCutoff = Date()
            // History is off but the thread file outlived the erase that should have
            // taken it. The pictures stay: they are named by threads that still exist,
            // and the next erase — a toggle, or a `deleteAll` — takes both together.
            StandardErrorLog().write(.warning, "\(threadsFile.path) is still there with "
                + "history off, so nothing in \(attachmentDirectory.path) was removed: "
                + "a thread that survived an erase still names these images.")
        }

        // `historyEnabled` is read once when the archive is built, so without this the
        // archive would keep writing after the user turned history off — the setting
        // would appear to work and change nothing until the next launch.
        corePreferences.onChange = { [weak self] in
            self?.synchronizeArchiveSettings()
        }
    }

    /// Re-reads the JSON settings file before the next Linux question. A failed parse
    /// keeps the last valid configuration rather than replacing it with defaults.
    @discardableResult
    func reloadSettings() -> Bool {
        guard let store = settingsStore as? JSONFileSettingsStore,
              store.reloadFromDisk() else { return false }
        preferences.reloadFromStore()
        // A hand edit must stay recoverable. Applying a lowered keptThreads here would
        // permanently prune history; that limit lands on the memory-only load path at
        // the next launch instead. The explicit history toggle still takes effect now.
        synchronizeArchiveSettings()
        return true
    }

    private func synchronizeArchiveSettings() {
        // `historyEnabled` is read once when the archive is built, so without this the
        // archive would keep writing after the user turned history off — the setting
        // would appear to work and change nothing until the next launch.
        if archive.isHistoryEnabled != preferences.historyEnabled {
            if !preferences.historyEnabled { eraseCutoff = Date() }
            archive.isHistoryEnabled = preferences.historyEnabled
            finishAttachmentErase()
        }
        // The Linux limit comes from a hand-edited file. Only apply it on
        // launch, including after an unrelated level or provider change.
    }

    /// Deletes every thread and, once the thread erase has succeeded, every stored
    /// attachment byte. Returns the warning a panel should show when either half failed.
    ///
    /// The order is the privacy order, even though it looks backwards: the thread file
    /// is the evidence that a picture still belongs to a conversation. If that file
    /// cannot be removed, deleting the attachments first would leave the user with
    /// threads that still exist and point at missing pictures. Once the erase has
    /// succeeded nothing references the bytes, so keeping them would be the part of
    /// "delete all" nobody thinks to check.
    func deleteAllThreads(confirmedIDs: Set<UUID>) -> String? {
        guard !confirmedIDs.isEmpty, confirmedIDs == Set(archive.library.threads.map(\.id)) else {
            return "History changed. Review the list and try again."
        }
        guard archive.isHistoryEnabled, archive.libraryIsTrustworthy, !archive.isReadOnly,
              !archive.hidesStoredThreads, archive.eraseFailure == nil,
              archive.storageFailures().save == nil, archive.storageFailures().backup == nil else {
            return "History is unavailable or contains hidden threads. Check the settings and restart before deleting."
        }
        eraseCutoff = Date()
        archive.deleteAll()
        finishAttachmentErase()
        return archive.eraseFailure ?? attachmentEraseFailure
    }

    func retryErase() {
        archive.retryErase()
        finishAttachmentErase()
    }

    /// A failed thread erase must keep its files intact. After a retry there
    /// may already be newer questions whose attachments must survive.
    private func finishAttachmentErase() {
        guard let cutoff = eraseCutoff, archive.eraseFailure == nil,
              archive.libraryIsTrustworthy, !archive.isReadOnly,
              let recovery = archive.recoveryAttachmentIDs else { return }
        let live = Set(archive.library.threads.flatMap(\.turns).flatMap(\.attachments).map(\.id))
        do {
            try attachments.removeStored(notNewerThan: cutoff, keeping: live.union(recovery))
            eraseCutoff = nil
            attachmentEraseFailure = nil
        } catch {
            let directory = AttachmentStore.directory(besideThreadFile: archiveFile).path
            attachmentEraseFailure = "Some saved attachments could not be deleted from \(directory)."
        }
    }

    /// Whether a thread file — or the backup that stands in for one — is still on disk.
    ///
    /// Every copy `ThreadArchive.eraseEverything` removes, the staged backup included:
    /// any one alone is still a record naming attachments. The names are
    /// derived the same way the archive derives them, which is the one coupling here; a
    /// mismatch would read as "erased" for a backup that is sitting right there.
    static func threadFileSurvives(_ threadsFile: URL,
                                           fileManager: FileManager = .default) -> Bool {
        let backup = threadsFile.appendingPathExtension("bak")
        return [threadsFile, backup, backup.appendingPathExtension("tmp")]
            .contains { fileManager.fileExists(atPath: $0.path) }
    }

}
#endif
