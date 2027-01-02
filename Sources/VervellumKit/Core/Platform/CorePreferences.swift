import Foundation

/// The settings both front ends share, with their defaults, keys and clamping in one
/// place.
///
/// Platform-specific settings deliberately stay out: the macOS panel's edge, width and
/// dismissal behaviour, its global shortcuts and its login item have no Linux
/// equivalent (a GNOME Wayland compositor will not let an application place its own
/// window, and the shortcut is registered with the desktop environment rather than
/// grabbed by the app). Each platform's own preferences type owns those and forwards
/// the shared ones here, so a change to a shared default reaches both.
///
/// Numeric values are clamped **on read as well as on write**, so a settings file
/// corrupted by a crash, an interrupted sync, or a hand edit cannot produce a state the
/// user can neither see nor fix.
///
/// Not thread-safe, and not meant to be: this is read and written from the UI thread on
/// both platforms. Three properties below keep mutable state across calls — the provider
/// memo, the theme memo, and the warned-about theme text — and none is synchronized,
/// because a settings object touched from two threads would have worse problems than
/// those three.
final class CorePreferences {

    enum PersistenceError: LocalizedError {
        case providerSettings

        var errorDescription: String? {
            "Could not make the provider settings durable. No replacement key was stored."
        }
    }

    /// Invoked after any change, so a platform can republish it — `objectWillChange` on
    /// macOS, a redraw on Linux.
    var onChange: (() -> Void)?

    private let store: SettingsStore

    /// The last assembled provider configuration.
    ///
    /// Assembling it now means decoding a JSON provider list, and the panel reads it on
    /// every SwiftUI render — which during a streamed answer is many times a second.
    /// This instance is the only thing that writes those keys, so the memo is invalidated
    /// by its own setter and by nothing else.
    private var cachedProviderSettings: ProviderSettings?

    init(store: SettingsStore) {
        self.store = store
    }

    // MARK: Defaults

    enum Default {
        static let modelEndpoint = ""
        static let modelName = ""
        static let searchEndpoint = ProviderSettings.defaultSearchEndpoint
        /// Pages behind the top sources are fetched and read.
        ///
        /// On, because a citation to a page nobody read is the weakest link in the whole
        /// chain — the app's own source rows say "search summary, not the full page" for
        /// exactly that reason. It is also the setting that changes *who Vervellum talks
        /// to*, so it is named in `PRIVACY.md` and switchable in one control; `.off` is
        /// what every build before it did.
        static let readerEndpoint = ProviderSettings.defaultReaderEndpoint
        /// A failing model provider hands the turn to the next one configured.
        ///
        /// On, because the alternative is a turn lost to someone else's rate limit and a
        /// question the user has to re-type. It is not a silent substitution: the turn
        /// records the provider that answered and carries a notice saying it happened.
        /// With one provider configured — which is most installs — it changes nothing.
        static let modelFallback = ProviderSettings.defaultModelFallback
        static let historyEnabled = true
        /// How many past threads are kept. See `ThreadLibrary.defaultKeptThreads`.
        static let keptThreads = ThreadLibrary.defaultKeptThreads
        /// The search-plan and sources trail above each answer.
        static let showProcessTrail = true
        /// Whether a bare Return submits or inserts a newline. Shift- and
        /// Option-Return break a line either way — the toggle governs Return alone,
        /// and ⌘Return (Ctrl on Linux) always submits, so "newline" mode keeps a
        /// keyboard way to ask. The inverse suits people who write long
        /// multi-paragraph questions.
        static let submitOnReturn = true
        /// On. A false positive costs a re-typed word; a false negative sends a live
        /// credential to a third party.
        static let redactSecrets = true
        static let textScale = 1.0
        /// Questions are researched in one pass unless the reader says otherwise.
        ///
        /// `.research` rather than anything cheaper: the app's whole claim is that it
        /// answers from sources it retrieved and then grades itself against them, and
        /// `.direct` does none of that. A default that skipped searching would make the
        /// first answer a new user ever sees the one kind this tool exists not to give.
        static let researchLevel = ResearchLevel.standard
    }

    enum Key {
        /// The selected provider's endpoint and model, kept as plain strings.
        ///
        /// These are the *only* provider keys a pre-profiles build ever wrote, and they
        /// are still both the fallback this one migrates from and a mirror it maintains:
        /// they are what `~/.config/vervellum/settings.json` documents for hand editing,
        /// and what a build downgraded onto the same file would look for.
        static let modelEndpoint = "modelEndpoint"
        static let modelName = "modelName"
        /// The full provider list, JSON-encoded. Authoritative when present.
        static let modelProviders = "modelProviders"
        static let selectedModelProvider = "selectedModelProvider"
        /// The selected search provider's endpoint, and — for a backend that is not an
        /// MCP server — which protocol it speaks. Mirrored like the model keys are.
        static let searchEndpoint = "searchEndpoint"
        static let searchProvider = "searchProvider"
        /// The full search-provider list, JSON-encoded. Authoritative when present.
        static let searchProviders = "searchProviders"
        static let selectedSearchProvider = "selectedSearchProvider"
        /// Whether a failing model provider hands the turn to the next one configured.
        static let modelFallback = "modelFallback"
        /// How much of each source is read, and where a reader service lives.
        static let pageReading = "pageReading"
        static let readerEndpoint = "readerEndpoint"
        /// The panel's theme, JSON-encoded. See `PanelPalette`.
        static let panelPalette = "panelPalette"
        static let historyEnabled = "historyEnabled"
        static let keptThreads = "keptThreads"
        static let showProcessTrail = "showProcessTrail"
        static let submitOnReturn = "submitOnReturn"
        static let redactSecrets = "redactSecrets"
        static let textScale = "textScale"
        /// How hard the next question looks things up. See `ResearchLevel`.
        static let researchLevel = "researchLevel"
    }

    /// Body-text scale for the thread. The panel is narrow and often sits on a display
    /// the user is not sitting square to; one slider beats guessing a good size.
    static let textScaleRange: ClosedRange<Double> = 0.85...1.4

    // MARK: Providers

    /// The provider configuration, assembled from the list when there is one and from
    /// the single-provider keys when there is not.
    ///
    /// The fallback is the migration: a settings file written before model providers
    /// were a list has only `modelEndpoint` and `modelName`, and
    /// `ProviderSettings.init(modelEndpoint:modelName:searchEndpoint:)` turns those into
    /// one profile on the `model-api-key` account — which is precisely where that
    /// build's Keychain item already is, so an existing user upgrades without re-pasting
    /// anything. It is also the path the Linux front end stays on, since it never writes
    /// a list; hand-editing `settings.json` therefore keeps working there.
    ///
    /// A list that will not parse falls back the same way rather than throwing: losing
    /// the extra profiles is bad, and refusing to launch over them is worse.
    var providerSettings: ProviderSettings {
        get {
            if let cachedProviderSettings { return cachedProviderSettings }
            let assembled = readProviderSettings()
            cachedProviderSettings = assembled
            return assembled
        }
        set {
            // Selection changes elsewhere in the app retain their historical
            // non-throwing interface. A failed barrier leaves the last durable value
            // authoritative rather than publishing a configuration a restart loses —
            // and is still worth a trace, because a `try?` here would leave a
            // provider transaction's only diagnostic in whatever the store logged.
            do {
                try persistProviderSettings(newValue)
            } catch {
                FileHandle.standardError.write(Data(
                    "vervellum warning: provider settings may not be durable\n".utf8))
            }
        }
    }

    /// Takes settings changed outside this process, as if they had been set here.
    ///
    /// The provider memo is dropped, because the only change it knew about was its
    /// own setter. `onChange` fires for the same reason the setters fire it: a
    /// front end republishes whatever it derives from these values, and the
    /// archive re-reads the two limits it was built with.
    func reload() {
        store.reload()
        cachedProviderSettings = nil
        onChange?()
    }

    /// Persists a provider configuration across a process restart before returning.
    ///
    /// A fixed Keychain slot is replaced only after this succeeds. `UserDefaults` makes
    /// values visible to this process immediately but writes them asynchronously; that
    /// is not a commit point for a destination/credential transaction.
    func persistProviderSettings(_ newValue: ProviderSettings) throws {
        let previous = providerSettings
        let settings = writeProviderSettings(newValue)
        guard store.synchronize() else {
            // Every SettingsStore serves reads from memory, so the failed write is
            // still visible to this process. Roll it back best-effort — the rollback
            // can fail too — and pin the memo to the durable snapshot either way, or
            // the next read would report a configuration a restart loses.
            _ = writeProviderSettings(previous)
            cachedProviderSettings = previous
            throw PersistenceError.providerSettings
        }
        cachedProviderSettings = settings
        onChange?()
    }

    private func writeProviderSettings(_ newValue: ProviderSettings) -> ProviderSettings {
        // Normalised first, so the stored list and the mirrored keys cannot disagree
        // about an endpoint the rules rewrote. See `ProviderSettings.normalized()`.
        let settings = newValue.normalized()

        store.setString(ProviderSettings.encodeModelProfiles(settings.modelProfiles),
                        for: Key.modelProviders)
        store.setString(settings.selectedModel?.id.uuidString, for: Key.selectedModelProvider)
        store.setString(ProviderSettings.encodeSearchProfiles(settings.searchProfiles),
                        for: Key.searchProviders)
        store.setString(settings.selectedSearch?.id.uuidString, for: Key.selectedSearchProvider)

        // An older build reads these scalar keys together with the fixed Keychain
        // accounts. While a fixed slot has an owner, mirror that owner's destination;
        // otherwise a downgrade would send its credential to a selected derived-account
        // provider. Once no profile owns the slot, the transaction has deleted it and
        // the selected provider is a safe, useful fallback. On Linux the migrated single
        // profile is both owner and selected.
        let legacyModel = settings.modelProfiles.first {
            $0.secretAccount == .modelAPIKey
        } ?? settings.selectedModel
        let legacySearch = settings.searchProfiles.first {
            $0.secretAccount == .searchAPIKey
        } ?? settings.selectedSearch
        store.setString(legacyModel?.endpoint ?? settings.modelEndpoint, for: Key.modelEndpoint)
        store.setString(legacyModel?.model ?? settings.modelName, for: Key.modelName)
        store.setString(legacySearch?.endpoint ?? settings.searchEndpoint, for: Key.searchEndpoint)
        store.setString((legacySearch?.kind ?? settings.searchKind).rawValue,
                        for: Key.searchProvider)
        store.setBool(settings.modelFallback, for: Key.modelFallback)
        store.setString(settings.pageReading.rawValue, for: Key.pageReading)
        store.setString(settings.readerEndpoint, for: Key.readerEndpoint)
        return settings
    }

    private func readProviderSettings() -> ProviderSettings {
        // Assembled half by half: a settings file can have a model list and no search
        // list (an upgrade in between), and each half migrates on its own.
        let rawPageReading = store.string(for: Key.pageReading)
        var settings = ProviderSettings(
            modelEndpoint: store.string(for: Key.modelEndpoint) ?? Default.modelEndpoint,
            modelName: store.string(for: Key.modelName) ?? Default.modelName,
            searchEndpoint: store.string(for: Key.searchEndpoint) ?? Default.searchEndpoint,
            searchKind: store.string(for: Key.searchProvider)
                .flatMap { SearchProviderKind(rawValue: $0) } ?? .mcp,
            modelFallback: store.bool(for: Key.modelFallback) ?? Default.modelFallback,
            pageReading: PageReadingMode.persisted(rawPageReading,
                                                   isPresent: store.contains(Key.pageReading)),
            readerEndpoint: store.string(for: Key.readerEndpoint) ?? Default.readerEndpoint)

        if let encoded = store.string(for: Key.modelProviders),
           let profiles = ProviderSettings.decodeModelProfiles(encoded),
           !profiles.isEmpty {
            settings.modelProfiles = profiles
            settings.selectedModelID = store.string(for: Key.selectedModelProvider)
                .flatMap { UUID(uuidString: $0) }
        }
        if let encoded = store.string(for: Key.searchProviders),
           let profiles = ProviderSettings.decodeSearchProfiles(encoded),
           !profiles.isEmpty {
            settings.searchProfiles = profiles
            settings.selectedSearchID = store.string(for: Key.selectedSearchProvider)
                .flatMap { UUID(uuidString: $0) }
        }
        return settings
    }

    // MARK: Behaviour

    var historyEnabled: Bool {
        get { store.bool(for: Key.historyEnabled) ?? Default.historyEnabled }
        set { store.setBool(newValue, for: Key.historyEnabled); onChange?() }
    }

    var showProcessTrail: Bool {
        get { store.bool(for: Key.showProcessTrail) ?? Default.showProcessTrail }
        set { store.setBool(newValue, for: Key.showProcessTrail); onChange?() }
    }

    var submitOnReturn: Bool {
        get { store.bool(for: Key.submitOnReturn) ?? Default.submitOnReturn }
        set { store.setBool(newValue, for: Key.submitOnReturn); onChange?() }
    }

    /// How hard the next question looks things up, until it is changed again.
    ///
    /// Sticky, like the selected model and unlike a typed `/no-search`, because it is a
    /// setting rather than a property of one question — a reader who wants deep rounds
    /// wants them for the thread, not for one turn. What the *commands* do instead is
    /// documented on `ComposerCommand.ask`.
    ///
    /// An unreadable or unknown value falls back to the default rather than failing,
    /// the way every other bounded value here does: a settings file holding
    /// `"researchLevel": "exhaustive"` — a hand edit, or a level a later build had and
    /// this one does not — must not be able to produce a panel that cannot ask anything.
    var researchLevel: ResearchLevel {
        get {
            store.string(for: Key.researchLevel).flatMap(ResearchLevel.init(rawValue:))
                ?? Default.researchLevel
        }
        set { store.setString(newValue.rawValue, for: Key.researchLevel); onChange?() }
    }

    /// Whether text captured from another application is scanned for credentials before
    /// it reaches the composer. See `SecretRedactor`.
    var redactSecrets: Bool {
        get { store.bool(for: Key.redactSecrets) ?? Default.redactSecrets }
        set { store.setBool(newValue, for: Key.redactSecrets); onChange?() }
    }

    /// How many past threads are kept on disk.
    ///
    /// Stored as a double because that is the only number `SettingsStore` carries, and
    /// clamped on read as well as on write like every other bound value here: a
    /// settings file left holding a zero by a crash or a hand edit must not be able to
    /// erase the history.
    ///
    /// Which is why a non-positive value falls back to the default rather than being
    /// clamped. Clamping honoured the letter of that promise and broke its spirit: zero
    /// became ten, and ten of two thousand kept threads is not meaningfully better than
    /// none. A zero or a negative is not a setting anything can have produced, so it
    /// says the file is damaged, and the answer to damage is the default rather than the
    /// smallest legal setting.
    ///
    /// Only those. A positive number under the floor — a `7` from an older build or a
    /// hand edit that meant it — is still clamped up to ten, because it reads as a
    /// setting rather than as damage. This paragraph used to say "below the floor" and
    /// describe the `7` case as damage too, which is not what the code does and not
    /// what `testAStoredLimitOutsideTheRangeIsClamped` pins.
    var keptThreads: Int {
        get {
            let range = ThreadLibrary.keptThreadsRange
            guard let stored = store.double(for: Key.keptThreads), stored > 0 else {
                return Default.keptThreads
            }
            let bounded = Self.clamped(stored,
                                       Double(Default.keptThreads),
                                       Double(range.lowerBound)...Double(range.upperBound))
            return Int(bounded.rounded())
        }
        set {
            store.setDouble(Double(ThreadLibrary.clampedKeptThreads(newValue)),
                            for: Key.keptThreads)
            onChange?()
        }
    }

    /// How the panel looks.
    ///
    /// Stored as one JSON blob rather than a key per colour: a theme is a set that has
    /// to be applied or replaced whole, and twenty loose keys would let a half-written
    /// file produce a palette that is half Terminal and half Paper. Unreadable text
    /// falls back to the default for the same reason `modelProviders` does — losing a
    /// theme is a bad afternoon, refusing to launch is worse.
    var panelPalette: PanelPalette {
        get {
            guard let text = store.string(for: Key.panelPalette) else { return .ember }
            // Memoised on the stored text, for the reason `cachedProviderSettings` is:
            // the comment below already says the theme pane reads this for every control
            // on it, on every keystroke of a colour well, and each of those reads was a
            // full `JSONDecoder` pass over the same bytes. Keyed on the text rather than
            // invalidated by hand, so a store written from anywhere still decodes once.
            if let memo = paletteMemo, memo.text == text { return memo.palette }
            guard let decoded = PanelPalette.decode(text) else {
                // Falling back is right; falling back in silence is not. "My theme keeps
                // resetting itself" is unanswerable without knowing a stored value was
                // there and would not parse.
                //
                // Once per bad value, not once per read: the theme pane reads this
                // property for every control on it, on every keystroke of a colour well,
                // so an unconditional write here turns one corrupt file into a stream
                // that buries whatever else stderr was carrying.
                if complainedAboutTheme != text {
                    complainedAboutTheme = text
                    // Built as one string first, like `ThreadArchive`'s warning and for
                    // the reason its comment gives: `.utf8` binds tighter than `+`, so
                    // applying it to the last literal of a concatenation is a type error
                    // rather than a byte view of the whole thing.
                    let warning = "vervellum warning: the stored theme could not be read "
                        + "and the default was used. It began: \(text.prefix(100))\n"
                    FileHandle.standardError.write(Data(warning.utf8))
                }
                paletteMemo = (text, .ember)
                return .ember
            }
            paletteMemo = (text, decoded)
            return decoded
        }
        set {
            // `setString(nil)` clears the key, and a cleared key reads back as Ember — so
            // forwarding the optional straight through turned "this palette would not
            // encode" into "your theme is gone", in silence, which is the failure the
            // getter's own comment refuses to ship. Nothing can reach it today: every
            // `ThemeColor` component and now `cornerScale` too are finite by
            // construction, which is what `JSONEncoder` was refusing. It is here so a
            // field added later that forgets that rule costs a save rather than a theme.
            guard let encoded = PanelPalette.encode(newValue) else {
                let warning = "vervellum warning: the theme could not be saved, so the "
                    + "stored one was kept.\n"
                FileHandle.standardError.write(Data(warning.utf8))
                return
            }
            store.setString(encoded, for: Key.panelPalette)
            // Seeded with the value rather than left for the next read to decode. Sound
            // only because encode and decode round trip exactly, which
            // `testAThemeSurvivesBeingStoredAndReadBack` pins for every preset and for a
            // palette that states every field — if that ever stops being true, that test
            // fails before this memo can hand anybody the wrong theme.
            paletteMemo = (encoded, newValue)
            // A good value clears the complaint, so a file that is corrupted *again*
            // later warns again. Recording it forever would have made the second
            // occurrence the silent one, which is the case the warning exists for.
            complainedAboutTheme = nil

            onChange?()
        }
    }

    /// The stored theme text already complained about, so the warning above fires once
    /// per bad value rather than once per read.
    private var complainedAboutTheme: String?

    /// The last decoded theme, with the text it came from.
    ///
    /// Two fields rather than one, because the text is what makes the memo safe: a stored
    /// value written by anything at all is noticed by the comparison, so there is no
    /// invalidation to remember. The corrupt path is memoised too — the warning is
    /// already once-per-value, so a second read of the same bad text has nothing to say
    /// and nothing to decode.
    private var paletteMemo: (text: String, palette: PanelPalette)?

    var textScale: Double {
        get { Self.clamped(store.double(for: Key.textScale), Default.textScale, Self.textScaleRange) }
        set {
            store.setDouble(Self.clamp(newValue, Self.textScaleRange), for: Key.textScale)
            onChange?()
        }
    }

    // MARK: Platform escape hatch

    /// Reads a flag that has no shared meaning — a platform's own bookkeeping.
    ///
    /// Deliberately unglamorous and deliberately narrow. Every setting a user can see
    /// belongs above, where its default and clamping are shared; this exists so a
    /// platform does not have to stand up a second settings file for one boolean, such
    /// as "the desktop shortcut has been installed once".
    func rawBool(_ key: String) -> Bool? { store.bool(for: key) }

    func setRawBool(_ value: Bool, _ key: String) {
        store.setBool(value, for: key)
        onChange?()
    }

    // MARK: Clamping

    /// Substitutes the default for a missing, non-finite, or out-of-range value.
    /// Clamping on *read* is what makes a corrupted settings file survivable without a
    /// reset — the alternative is an app the user has to delete a plist to recover.
    static func clamped(_ stored: Double?, _ fallback: Double, _ range: ClosedRange<Double>) -> Double {
        guard let stored, stored.isFinite else { return fallback }
        return clamp(stored, range)
    }

    static func clamp(_ value: Double, _ range: ClosedRange<Double>) -> Double {
        min(max(value, range.lowerBound), range.upperBound)
    }
}
