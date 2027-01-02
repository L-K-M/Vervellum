#if os(Linux)
import Foundation
import Glibc

/// Stores API keys on Linux, using the best backend actually available.
///
/// There is no single equivalent of the macOS Keychain, and the obvious candidate
/// fails in ways that are common rather than exotic: the Secret Service needs a running
/// keyring daemon and an *unlocked* collection, which a machine set up for automatic
/// login, a headless session, or a fresh container does not have. An app that refused
/// to start in those cases would be broken for a large minority of users.
///
/// So this is a ladder, tried in order, and the tier in use is reported to the user
/// rather than glossed over:
///
/// 1. **The Secret Service**, through `secret-tool`. Encrypted at rest and unlocked
///    with the login password — the closest thing to the Keychain.
/// 2. **An environment variable** (`VERVELLUM_MODEL_KEY`, `VERVELLUM_SEARCH_KEY`).
///    Read-only, and the right answer for a scripted or containerised setup.
/// 3. **A mode-0600 file** in the config directory, labelled in the interface as
///    unencrypted. Weaker than the other two, and the app says so.
///
/// `secret-tool` is invoked rather than linking libsecret because the CLI is a stable,
/// tiny contract and the alternative is variadic C interop for a feature that must
/// degrade gracefully anyway. Its cost is that it cannot distinguish "no such key" from
/// "the keyring is broken" — the man page documents only "0 on success, non-zero
/// otherwise" — so lookup and store failures move down the ladder. Deletion is stricter:
/// an unconfirmed clear throws rather than claiming every copy was removed.
final class LinuxSecretStore: SecretStore {

    private enum Backend {
        case secretService
        case file
    }

    typealias CommandRunner = (String?, [String], String?) -> String?
    typealias RenameCommand = (String, String) -> Int32

    private let service: String
    private let fileURL: URL
    private let toolPath: String?
    private let renameFile: RenameCommand
    private let runCommand: CommandRunner

    /// What the last successful write actually used. There is no reliable way to *probe*
    /// the Secret Service — `secret-tool lookup` reports "not found" and "the keyring is
    /// broken" with the same non-zero exit — so the ladder is walked for real on each
    /// operation and the outcome is recorded rather than predicted.
    private var lastWriteBackend: Backend?

    init(service: String = AppIdentity.bundleIdentifier,
         fileURL: URL = LinuxPaths.secretsFile,
         toolPath: String? = LinuxSecretStore.secretToolPath,
         renameFile: @escaping RenameCommand = LinuxSecretStore.rename,
         runCommand: @escaping CommandRunner = { path, arguments, input in
             LinuxSecretStore.run(path, arguments, input: input)
         }) {
        self.service = service
        self.fileURL = fileURL
        self.toolPath = toolPath
        self.renameFile = renameFile
        self.runCommand = runCommand
    }

    var backendDescription: String {
        let directory = LinuxPaths.display(fileURL.deletingLastPathComponent())
        switch lastWriteBackend {
        case .secretService: return "your login keyring"
        case .file: return "an unencrypted file in \(directory) (no keyring was available)"
        case nil:
            return toolPath == nil
                ? "an unencrypted file in \(directory) (install libsecret-tools for a keyring)"
                : "your login keyring, or an unencrypted file if none is running"
        }
    }

    // MARK: SecretStore

    func value(for account: SecretAccount) -> String? {
        // The environment always wins: someone who exported a key meant it to be used,
        // and it is the documented way to run without a keyring.
        if let name = Self.environmentKey(account),
           let fromEnvironment = ProcessInfo.processInfo.environment[name],
           !fromEnvironment.isEmpty {
            return fromEnvironment
        }
        // The ladder, walked for real. `secret-tool lookup` cannot distinguish "no such
        // key" from "no keyring", so a failure simply moves to the next tier.
        if let stored = runCommand(toolPath, ["lookup", "service", service,
                                             "account", account.rawValue], nil)?
            .trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty {
            return stored
        }
        return (try? fileValues())?[account.rawValue]?.nonEmpty
    }

    func set(_ secret: String, for account: SecretAccount) throws {
        let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { try delete(account); return }

        // Written on stdin, not as an argument: an argument is visible in `ps` to every
        // process on the machine. `secret-tool store` reads to EOF, which is also why
        // the value must not be echoed with a trailing newline — that newline would
        // become part of the stored secret, and every request would then carry a
        // malformed header.
        if runCommand(toolPath,
                      ["store", "--label", "Vervellum \(account.rawValue)",
                       "service", service, "account", account.rawValue], trimmed) != nil {
            lastWriteBackend = .secretService
            // Remove any earlier file copy, so the weaker tier does not keep a stale key
            // that would silently win nothing but still sit on disk.
            var values = try fileValues()
            if values.removeValue(forKey: account.rawValue) != nil { try writeFile(values) }
            return
        }

        var values = try fileValues()
        values[account.rawValue] = trimmed
        try writeFile(values)
        lastWriteBackend = .file
    }

    /// Clears the key from every tier the process can control. `secret-tool` does not
    /// distinguish an absent item from a broken keyring, so an unconfirmed clear is an
    /// error, not success: the file copy remains untouched for a later attempt.
    func delete(_ account: SecretAccount) throws {
        if let name = Self.environmentKey(account),
           let value = ProcessInfo.processInfo.environment[name], !value.isEmpty {
            throw ResearchError("Vervellum cannot delete a key supplied by \(name). "
                + "Unset that environment variable and try again.")
        }
        if toolPath != nil {
            guard runCommand(toolPath, ["clear", "service", service,
                                       "account", account.rawValue], nil) != nil else {
                throw ResearchError("Vervellum could not confirm that the keyring copy was "
                    + "removed. The file copy was left unchanged. Check the login keyring "
                    + "and try again.")
            }
        }

        var values = try fileValues()
        guard values.removeValue(forKey: account.rawValue) != nil else { return }
        do {
            try writeFile(values)
        } catch {
            throw ResearchError("Vervellum could not remove \(fileURL.path). Check the login "
                + "keyring and remove any remaining copy manually.")
        }
    }

    // MARK: File backend

    private func fileValues() throws -> [String: String] {
        // A missing file is empty. Treating any other failure that way would
        // acknowledge a deletion we cannot verify, or overwrite other keys.
        do {
            return try JSONDecoder().decode([String: String].self, from: Data(contentsOf: fileURL))
        } catch CocoaError.fileReadNoSuchFile {
            return [:]
        } catch {
            throw ResearchError("Could not read the saved keys. Repair the secrets file and try again.")
        }
    }

    private func writeFile(_ values: [String: String]) throws {
        let manager = FileManager.default
        let directory = fileURL.deletingLastPathComponent()
        try manager.createDirectory(at: directory, withIntermediateDirectories: true,
                                    attributes: [.posixPermissions: 0o700])
        let data = try JSONSerialization.data(withJSONObject: values, options: [.sortedKeys])

        // Written to a temporary file created 0600 and then moved into place, rather
        // than with `Data.write(options: .atomic)`. An atomic write creates its own
        // temporary file under the process umask and renames it over the destination,
        // which *discards* whatever permissions the destination had — so pre-creating
        // the file 0600 and then writing atomically would leave the secret
        // world-readable on a default umask.
        let temporary = directory.appendingPathComponent(".secrets-\(UUID().uuidString)")
        guard manager.createFile(atPath: temporary.path, contents: nil,
                                 attributes: [.posixPermissions: 0o600]) else {
            throw ResearchError("Vervellum could not create a file to store the key in.")
        }
        do {
            try data.write(to: temporary)
            try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: temporary.path)
            // POSIX rename replaces the destination atomically within this directory.
            // Unlike replaceItemAt on corelibs-foundation, it needs no destination unlink;
            // a failure leaves the prior secrets file and its other accounts untouched.
            guard renameFile(temporary.path, fileURL.path) == 0 else {
                throw ResearchError("Vervellum could not replace \(fileURL.path) atomically.")
            }
        } catch {
            try? manager.removeItem(at: temporary)
            throw error
        }
    }

    // MARK: secret-tool

    /// The environment variable a key may be supplied in, for the three documented
    /// accounts.
    ///
    /// Only those three have one. A provider profile added in the macOS interface gets
    /// a derived account with a UUID in it (`SecretAccount.derived(from:for:)`), and an
    /// environment variable named after a UUID would be undocumentable — those profiles
    /// use the keyring or the file tier. Returning nil rather than synthesising a name
    /// keeps `value(for:)` from reading an unrelated variable that happens to collide.
    private static func environmentKey(_ account: SecretAccount) -> String? {
        switch account.rawValue {
        case SecretAccount.modelAPIKey.rawValue: return "VERVELLUM_MODEL_KEY"
        case SecretAccount.searchAPIKey.rawValue: return "VERVELLUM_SEARCH_KEY"
        case SecretAccount.readerAPIKey.rawValue: return "VERVELLUM_READER_KEY"
        default: return nil
        }
    }

    private static func rename(_ oldPath: String, _ newPath: String) -> Int32 {
        oldPath.withCString { old in
            newPath.withCString { new in Glibc.rename(old, new) }
        }
    }

    private static let secretToolPath: String? = {
        ["/usr/bin/secret-tool", "/bin/secret-tool", "/usr/local/bin/secret-tool"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
    }()

    /// Runs a command, returning its standard output, or nil if it could not run or
    /// exited non-zero.
    private static func run(_ path: String?, _ arguments: [String], input: String? = nil) -> String? {
        LinuxDesktopCommand.run(path, arguments, input: input)
    }
}

private extension String {
    /// The string, or nil when it is empty. Keeps "stored but blank" from reading as
    /// "configured".
    var nonEmpty: String? { isEmpty ? nil : self }
}
#endif
