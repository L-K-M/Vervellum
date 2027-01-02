import XCTest
#if canImport(VervellumKit)
// Linux: the portable code is its own SwiftPM module.
@testable import VervellumKit
#else
// macOS: it is compiled straight into the app target, so there is no separate module.
@testable import Vervellum
#endif

/// The settings both platforms share, tested against an in-memory store so the suite
/// never touches a real user's preferences on either.
final class CorePreferencesTests: XCTestCase {

    private func preferences(_ initial: [String: Any] = [:]) -> CorePreferences {
        CorePreferences(store: MemorySettingsStore(initial))
    }

    func testDefaultsForAnEmptyStore() {
        let settings = preferences()
        XCTAssertTrue(settings.historyEnabled)
        XCTAssertTrue(settings.showProcessTrail)
        XCTAssertTrue(settings.submitOnReturn)
        XCTAssertEqual(settings.textScale, 1.0, accuracy: 0.001)
        XCTAssertEqual(settings.providerSettings.searchEndpoint, ProviderSettings.defaultSearchEndpoint)
    }

    /// The default, not the bottom of the range it is clamped into.
    ///
    /// The two are a long way apart — 200 against 10 — and only one thing separates
    /// them: `double(for:)` answers nil for an absent key rather than zero, so `clamped`
    /// takes its fallback instead of clamping a zero up to the floor. Every store
    /// implementation has to keep that promise, including the `UserDefaults` one, where
    /// `object(forKey:)` is doing the work that `double(forKey:)` would have got wrong.
    /// Pinned here because a fresh install silently keeping ten threads is not something
    /// anyone would notice quickly.
    func testAnEmptyStoreKeepsTheDefaultNumberOfThreads() {
        XCTAssertEqual(preferences().keptThreads, 200)
        XCTAssertNil(MemorySettingsStore().double(for: "keptThreads"),
                     "an absent key must read as nil, not as zero")
    }

    /// A stored value outside the range is clamped rather than replaced, which is what
    /// makes the picker offer the current value alongside its round numbers.
    func testAStoredLimitOutsideTheRangeIsClamped() {
        XCTAssertEqual(preferences(["keptThreads": 7.0]).keptThreads, 10)
        // The endpoints themselves, which the two out-of-range rows do not reach. A clamp
        // is wrong at its edges more often than in its middle, and this one also crosses a
        // Double-to-Int conversion on the way, so a reader who deliberately picked the
        // ceiling should get the ceiling.
        XCTAssertEqual(preferences(["keptThreads": 10.0]).keptThreads, 10)
        XCTAssertEqual(preferences(["keptThreads": 2000.0]).keptThreads, 2000)
        XCTAssertEqual(preferences(["keptThreads": 99_999.0]).keptThreads, 2000)
    }

    /// A number below the floor is damage, not a setting — nothing the picker offers is
    /// under ten — so it takes the default rather than the smallest legal value. Clamping
    /// a zero to ten would keep ten of up to two thousand threads and call that honouring
    /// the promise not to erase history.
    func testANonPositiveStoredLimitIsTreatedAsDamage() {
        XCTAssertEqual(preferences(["keptThreads": 0.0]).keptThreads, 200)
        XCTAssertEqual(preferences(["keptThreads": -5.0]).keptThreads, 200)
    }

    /// On by design: a false positive costs a re-typed word, a false negative sends a
    /// live credential to a third party.
    func testRedactionIsOnByDefault() {
        XCTAssertTrue(preferences().redactSecrets)
    }

    /// The level is sticky, so it has to survive the write — and it has to survive a
    /// file that a hand edit, an interrupted sync, or a newer build left holding a word
    /// this build does not know. A panel that could not ask anything because a settings
    /// file said "exhaustive" would be unfixable from inside the app.
    ///
    /// The write is read back through a *second* `CorePreferences` over the same store,
    /// which is the only arrangement that tests what the property is for. Reading the
    /// instance that was just written to proves nothing: a setter that persisted under
    /// the wrong key, or never persisted at all, would answer from the same value in
    /// memory and pass — while the setting silently failed to survive a relaunch, which
    /// is the entire point of it being sticky.
    func testTheResearchLevelSurvivesTheWrite() {
        XCTAssertEqual(preferences().researchLevel, .research,
                       "a new install researches in one pass")

        let store = MemorySettingsStore()
        let writer = CorePreferences(store: store)
        writer.researchLevel = .deep
        XCTAssertEqual(CorePreferences(store: store).researchLevel, .deep,
                       "the write has to land where a fresh instance reads")

        XCTAssertEqual(preferences(["researchLevel": "agent"]).researchLevel, .agent,
                       "the stored word is the level's own raw value")
    }

    /// A stored word this build cannot read falls back rather than failing. All three
    /// shapes damage takes: a level a newer build wrote, an empty string, and a value
    /// that is not a string at all.
    func testAnUnreadableResearchLevelFallsBackToTheDefault() {
        XCTAssertEqual(preferences(["researchLevel": "exhaustive"]).researchLevel, .research)
        XCTAssertEqual(preferences(["researchLevel": ""]).researchLevel, .research)
        XCTAssertEqual(preferences(["researchLevel": 7]).researchLevel, .research)
    }

    /// A change made to the store behind the preferences' back, which is what a
    /// hand edit to the Linux settings file is, is invisible to the provider memo
    /// until a reload: the memo knew only its own setter.
    func testReloadTakesAChangeMadeOutsideThePreferences() throws {
        let store = MemorySettingsStore()
        let settings = CorePreferences(store: store)
        settings.providerSettings = ProviderSettings(modelEndpoint: "https://api.example.com/v1",
                                                     modelName: "first",
                                                     searchEndpoint: "https://search.example.com/mcp")

        // The file now lists its providers; an editor changes the model in that list.
        let encoded = try XCTUnwrap(store.string(for: CorePreferences.Key.modelProviders))
        var profiles = try XCTUnwrap(ProviderSettings.decodeModelProfiles(encoded))
        profiles[0].model = "second"
        store.setString(ProviderSettings.encodeModelProfiles(profiles), for: CorePreferences.Key.modelProviders)

        XCTAssertEqual(settings.providerSettings.modelName, "first", "memoised until told otherwise")

        var notified = false
        settings.onChange = { notified = true }
        settings.reload()

        XCTAssertEqual(settings.providerSettings.modelName, "second")
        XCTAssertTrue(notified, "a front end republishes what it derives from the settings")
    }

    func testRoundTripsThroughTheStore() {
        let store = MemorySettingsStore()
        let settings = CorePreferences(store: store)
        settings.textScale = 1.25
        settings.submitOnReturn = false
        settings.redactSecrets = false
        settings.providerSettings = ProviderSettings(modelEndpoint: "https://api.example.com/v1",
                                                     modelName: "some-model",
                                                     searchEndpoint: "https://search.example.com/mcp")

        let reloaded = CorePreferences(store: store)
        XCTAssertEqual(reloaded.textScale, 1.25, accuracy: 0.001)
        XCTAssertFalse(reloaded.submitOnReturn)
        XCTAssertFalse(reloaded.redactSecrets)
        XCTAssertEqual(reloaded.providerSettings.modelName, "some-model")
    }

    /// Clamping on *read* is what makes a corrupted settings file survivable without a
    /// reset — the alternative is an app the user has to delete a file to recover.
    func testClampsCorruptedValuesOnRead() {
        XCTAssertEqual(preferences(["textScale": 99.0]).textScale, 1.4, accuracy: 0.001)
        XCTAssertEqual(preferences(["textScale": 0.0]).textScale, 0.85, accuracy: 0.001)
        XCTAssertEqual(preferences(["textScale": Double.nan]).textScale, 1.0, accuracy: 0.001)
        XCTAssertEqual(preferences(["textScale": Double.infinity]).textScale, 1.0, accuracy: 0.001)
    }

    func testClampsOnWrite() {
        let settings = preferences()
        settings.textScale = -5
        XCTAssertEqual(settings.textScale, 0.85, accuracy: 0.001)
    }

    /// An emptied search endpoint reverts to the documented default rather than leaving
    /// the app with no search at all.
    func testAnEmptySearchEndpointRevertsToTheDefault() {
        let settings = preferences()
        settings.providerSettings = ProviderSettings(modelEndpoint: "https://api.example.com/v1",
                                                     modelName: "m",
                                                     searchEndpoint: "   ")
        XCTAssertEqual(settings.providerSettings.searchEndpoint, ProviderSettings.defaultSearchEndpoint)
    }

    /// Missing means a pre-page-reading install and keeps the documented default. A
    /// value this build does not understand is different: fetching directly would turn
    /// a future proxy mode into an undisclosed connection from the user's own address.
    func testAnUnknownStoredPageReadingModeFailsClosed() {
        XCTAssertEqual(preferences().providerSettings.pageReading, .direct)
        XCTAssertEqual(preferences(["pageReading": "reader"]).providerSettings.pageReading,
                       .reader)
        XCTAssertEqual(preferences(["pageReading": "future-proxy"]).providerSettings.pageReading,
                       .off)
        XCTAssertEqual(preferences(["pageReading": 7]).providerSettings.pageReading, .off)
        // Every mode this build knows survives the scalar store unchanged.
        for mode in PageReadingMode.allCases {
            XCTAssertEqual(preferences(["pageReading": mode.rawValue])
                .providerSettings.pageReading, mode)
        }
    }

    func testChangesAreAnnounced() {
        let settings = preferences()
        var announcements = 0
        settings.onChange = { announcements += 1 }
        settings.textScale = 1.1
        settings.historyEnabled = false
        settings.providerSettings = ProviderSettings(modelEndpoint: "https://a.example.com/v1",
                                                     modelName: "m")
        XCTAssertEqual(announcements, 3)
    }

    // MARK: Provider profiles

    /// The upgrade path. A settings file written before providers were a list has only
    /// `modelEndpoint` and `modelName`, and must become one profile on the account that
    /// build's Keychain item is already under — or the user re-pastes their key.
    func testASettingsFileWithoutAListMigratesToOneProfileOnTheLegacyAccount() {
        let settings = preferences(["modelEndpoint": "https://api.example.com/v1",
                                    "modelName": "legacy-model"]).providerSettings
        XCTAssertEqual(settings.modelProfiles.count, 1)
        XCTAssertEqual(settings.modelProfiles.first?.keyAccount, SecretAccount.modelAPIKey.rawValue)
        XCTAssertEqual(settings.modelName, "legacy-model")
        XCTAssertEqual(settings.modelEndpoint, "https://api.example.com/v1")
    }

    func testAStoredListIsAuthoritativeAndKeepsItsSelection() {
        let store = MemorySettingsStore()
        let settings = CorePreferences(store: store)
        let first = ModelProfile.new(name: "First", endpoint: "https://a.example.com/v1", model: "a")
        let second = ModelProfile.new(name: "Second", endpoint: "https://b.example.com/v1", model: "b")
        settings.providerSettings = ProviderSettings(modelProfiles: [first, second],
                                                     selectedModelID: second.id)

        let reloaded = CorePreferences(store: store).providerSettings
        XCTAssertEqual(reloaded.modelProfiles.map(\.name), ["First", "Second"])
        XCTAssertEqual(reloaded.selectedModel?.id, second.id)
        XCTAssertEqual(reloaded.modelName, "b")
    }

    /// With no fixed-account owner, the scalar keys mirror the selected provider so the
    /// Linux settings file stays readable and a downgraded keyless/local setup keeps its
    /// selection. Fixed-account ownership is covered separately below.
    func testTheSelectedProviderIsMirroredIntoTheSingleProviderKeys() {
        let store = MemorySettingsStore()
        let settings = CorePreferences(store: store)
        let first = ModelProfile.new(name: "First", endpoint: "https://a.example.com/v1", model: "a")
        let second = ModelProfile.new(name: "Second", endpoint: "https://b.example.com/v1", model: "b")
        settings.providerSettings = ProviderSettings(modelProfiles: [first, second],
                                                     selectedModelID: second.id)

        XCTAssertEqual(store.string(for: "modelEndpoint"), "https://b.example.com/v1")
        XCTAssertEqual(store.string(for: "modelName"), "b")
    }

    /// A pre-profiles build reads the scalar endpoint together with the fixed Keychain
    /// account. Selecting a newer, derived-account profile must not make that old build
    /// pair the first provider's key with the selected provider's endpoint.
    func testTheLegacyModelMirrorFollowsTheFixedAccountOwner() {
        let store = MemorySettingsStore()
        let settings = CorePreferences(store: store)
        let first = ModelProfile(
            id: UUID(), name: "Legacy", endpoint: "https://legacy.example.com/v1",
            model: "legacy", keyAccount: SecretAccount.modelAPIKey.rawValue)
        let second = ModelProfile.new(
            name: "Selected", endpoint: "https://selected.example.com/v1", model: "selected")

        settings.providerSettings = ProviderSettings(
            modelProfiles: [first, second], selectedModelID: second.id)

        XCTAssertEqual(store.string(for: "modelEndpoint"), "https://legacy.example.com/v1")
        XCTAssertEqual(store.string(for: "modelName"), "legacy")
        XCTAssertEqual(CorePreferences(store: store).providerSettings.selectedModel?.id, second.id)
    }

    /// Losing the extra profiles is bad; refusing to launch over them is worse.
    func testAnUnreadableProviderListFallsBackToTheSingleProviderKeys() {
        let settings = preferences(["modelProviders": "{ not json",
                                    "modelEndpoint": "https://api.example.com/v1",
                                    "modelName": "fallback"]).providerSettings
        XCTAssertEqual(settings.modelProfiles.count, 1)
        XCTAssertEqual(settings.modelName, "fallback")
    }

    /// A readable list with one damaged row is not an unreadable list. Falling back here
    /// would hide every valid additional provider and make the next save overwrite them.
    func testAProfileWithWrongTypedFieldsDoesNotCollapseTheStoredList() {
        let listing = """
            [
              {"name": 12, "endpoint": false, "model": [], "sendsImages": "yes"},
              {"name": "Kept", "endpoint": "https://kept.example/v1", "model": "kept"}
            ]
            """
        let settings = preferences([
            "modelProviders": listing,
            "modelEndpoint": "https://legacy.example/v1",
            "modelName": "legacy",
        ]).providerSettings

        XCTAssertEqual(settings.modelProfiles.count, 2)
        XCTAssertEqual(settings.modelProfiles.last?.name, "Kept")
        XCTAssertEqual(settings.modelProfiles.last?.model, "kept")
    }

    /// The memo behind `providerSettings` must not outlive a write, or Settings would
    /// save a new provider and the panel would keep asking with the old one.
    func testAWriteIsVisibleToTheNextRead() {
        let settings = preferences()
        let added = ModelProfile.new(name: "Added", endpoint: "https://a.example.com/v1", model: "a")
        XCTAssertNotEqual(settings.providerSettings.modelName, "a")
        settings.providerSettings = ProviderSettings(modelProfiles: [added], selectedModelID: added.id)
        XCTAssertEqual(settings.providerSettings.modelName, "a")
        XCTAssertEqual(settings.providerSettings.selectedModel?.name, "Added")
    }

    /// The search half migrates on its own: a settings file can have a model list and
    /// no search list, because the two arrived in different releases.
    func testTheSearchHalfMigratesIndependentlyOfTheModelHalf() {
        let store = MemorySettingsStore(["searchEndpoint": "https://search.example.com/mcp"])
        let model = ModelProfile.new(name: "Only", endpoint: "https://a.example.com/v1", model: "a")
        store.setString(ProviderSettings.encodeModelProfiles([model]), for: "modelProviders")

        let settings = CorePreferences(store: store).providerSettings
        XCTAssertEqual(settings.modelProfiles.count, 1)
        XCTAssertEqual(settings.searchProfiles.count, 1)
        XCTAssertEqual(settings.searchEndpoint, "https://search.example.com/mcp")
        XCTAssertEqual(settings.searchKind, .mcp)
    }

    /// A hand-edited Linux settings file is the only way to reach SearXNG there, so the
    /// scalar `searchProvider` key has to be honoured on the no-list path.
    func testAHandEditedSearchProviderKindIsHonouredWithoutAList() {
        let settings = preferences(["searchEndpoint": "https://searx.example.org",
                                    "searchProvider": "searxng"]).providerSettings
        XCTAssertEqual(settings.searchKind, .searxng)
        XCTAssertEqual(settings.searchEndpoint, "https://searx.example.org")
    }

    /// The scalar mirror is the Linux settings format and the downgrade path. A future
    /// kind has to survive a read/write cycle there too, without becoming MCP.
    func testAnUnknownScalarSearchProviderKindIsPreserved() {
        let store = MemorySettingsStore([
            "searchEndpoint": "https://future.example",
            "searchProvider": "quantum",
        ])
        let preferences = CorePreferences(store: store)

        let settings = preferences.providerSettings
        XCTAssertEqual(settings.searchKind.rawValue, "quantum")
        preferences.providerSettings = settings
        XCTAssertEqual(store.string(for: "searchProvider"), "quantum")
        XCTAssertTrue(store.string(for: "searchProviders")?.contains(#""kind":"quantum""#)
                      == true)
    }

    func testSearchProvidersRoundTripAndMirrorTheSelectedOne() {
        let store = MemorySettingsStore()
        let settings = CorePreferences(store: store)
        let hosted = SearchProfile.new(name: "z.ai", kind: .mcp,
                                       endpoint: ProviderSettings.defaultSearchEndpoint)
        let mine = SearchProfile.new(name: "Mine", kind: .searxng,
                                     endpoint: "https://searx.example.org")
        var value = ProviderSettings(modelEndpoint: "https://a.example.com/v1", modelName: "m")
        value.searchProfiles = [hosted, mine]
        value.selectedSearchID = mine.id
        settings.providerSettings = value

        XCTAssertEqual(store.string(for: "searchEndpoint"), "https://searx.example.org")
        XCTAssertEqual(store.string(for: "searchProvider"), "searxng")

        let reloaded = CorePreferences(store: store).providerSettings
        XCTAssertEqual(reloaded.searchProfiles.map(\.name), ["z.ai", "Mine"])
        XCTAssertEqual(reloaded.selectedSearch?.id, mine.id)
        XCTAssertEqual(reloaded.searchKind, .searxng)
    }

    func testTheLegacySearchMirrorFollowsTheFixedAccountOwner() {
        let store = MemorySettingsStore()
        let settings = CorePreferences(store: store)
        let legacy = SearchProfile(
            id: UUID(), name: "Legacy", kind: .mcp,
            endpoint: "https://legacy.example.com/mcp",
            keyAccount: SecretAccount.searchAPIKey.rawValue)
        let selected = SearchProfile.new(
            name: "Selected", kind: .searxng, endpoint: "https://selected.example.com")
        var value = ProviderSettings(modelEndpoint: "https://model.example.com/v1",
                                     modelName: "model")
        value.searchProfiles = [legacy, selected]
        value.selectedSearchID = selected.id

        settings.providerSettings = value

        XCTAssertEqual(store.string(for: "searchEndpoint"), "https://legacy.example.com/mcp")
        XCTAssertEqual(store.string(for: "searchProvider"), "mcp")
        XCTAssertEqual(CorePreferences(store: store).providerSettings.selectedSearch?.id,
                       selected.id)
    }

    /// The file store must survive a number that round-tripped as an integer, which is
    /// what happens to `1.0` in a hand-edited settings file — and what JSON gives back
    /// for `1`. Tested against the real file store, because the in-memory one does no
    /// coercion and the assertion would pass vacuously through the default instead.
    func testTheFileStoreReadsAnIntegerAsADouble() throws {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("VervellumSettingsTest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let file = directory.appendingPathComponent("settings.json")
        try #"{"textScale": 1, "historyEnabled": false}"#.write(to: file, atomically: true, encoding: .utf8)

        let store = JSONFileSettingsStore(url: file)
        XCTAssertEqual(store.double(for: "textScale"), 1.0)
        XCTAssertEqual(CorePreferences(store: store).textScale, 1.0, accuracy: 0.001)
        XCTAssertFalse(CorePreferences(store: store).historyEnabled)
    }

    func testTheFileStorePersistsAcrossInstances() throws {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("VervellumSettingsTest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let file = directory.appendingPathComponent("settings.json")
        CorePreferences(store: JSONFileSettingsStore(url: file)).textScale = 1.3
        XCTAssertEqual(CorePreferences(store: JSONFileSettingsStore(url: file)).textScale,
                       1.3, accuracy: 0.001)
    }

    /// A settings file that will not parse must not stop the app launching.
    func testAnUnreadableFileReadsAsEmpty() throws {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("VervellumSettingsTest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let file = directory.appendingPathComponent("settings.json")
        try "{ not json".write(to: file, atomically: true, encoding: .utf8)
        XCTAssertEqual(CorePreferences(store: JSONFileSettingsStore(url: file)).textScale,
                       1.0, accuracy: 0.001)
    }

    // MARK: Fallback

    /// On by default: a turn lost to someone else's rate limit, and a question the user
    /// has to re-type, is the worse default. With one provider it changes nothing.
    func testFallbackIsOnUntilItIsTurnedOff() {
        let preferences = CorePreferences(store: MemorySettingsStore())
        XCTAssertTrue(preferences.providerSettings.modelFallback)

        var settings = preferences.providerSettings
        settings.modelFallback = false
        preferences.providerSettings = settings
        XCTAssertFalse(preferences.providerSettings.modelFallback)
    }

    /// The memo in front of `providerSettings` is invalidated by its own setter and
    /// nothing else, so a new field has to be proven to survive a real read-back.
    func testFallbackSurvivesAFreshRead() {
        let store = MemorySettingsStore()
        var settings = CorePreferences(store: store).providerSettings
        settings.modelFallback = false
        CorePreferences(store: store).providerSettings = settings
        XCTAssertFalse(CorePreferences(store: store).providerSettings.modelFallback)
    }

    /// A failed durability barrier must not leave this process reporting the
    /// configuration that failed to persist. Every real store serves reads from
    /// memory — the failed write is still sitting in it — so the setter's rollback
    /// is what keeps the last durable configuration authoritative.
    func testAFailedBarrierLeavesThePreviousConfigurationReporting() throws {
        let store = UnreliableSettingsStore()
        let settings = CorePreferences(store: store)
        let kept = ModelProfile.new(name: "Kept",
                                    endpoint: "https://a.example.com/v1", model: "a")
        try settings.persistProviderSettings(ProviderSettings(
            modelProfiles: [kept], selectedModelID: kept.id, searchProfiles: []))

        store.synchronizeSucceeds = false
        let lost = ModelProfile.new(name: "Lost",
                                    endpoint: "https://b.example.com/v1", model: "b")
        XCTAssertThrowsError(try settings.persistProviderSettings(ProviderSettings(
            modelProfiles: [lost], selectedModelID: lost.id, searchProfiles: [])))

        XCTAssertEqual(settings.providerSettings.modelProfiles.map(\.id), [kept.id],
                       "the next read must report the durable configuration")
        XCTAssertEqual(store.string(for: CorePreferences.Key.modelEndpoint),
                       "https://a.example.com/v1",
                       "the failed write must be rolled back in the store itself")
    }

    // MARK: The theme

    /// The setter used to hand `encode`'s optional straight to the store, and a nil there
    /// clears the key — so a palette that would not encode replaced the stored theme with
    /// the default. Nothing can be made to fail encoding any more, which is the fix; what
    /// is left to check here is that the ordinary path writes something the next launch
    /// reads back as the same theme.
    func testAThemeSurvivesBeingStoredAndReadBack() {
        // Every preset, not one: Solarized states neither `fontDesign` nor `cornerScale`,
        // so it was the round trip least able to notice a field that stopped encoding.
        // Terminal carries `.monospaced` and a zero scale, Paper `.serif`, Bubblegum 1.8.
        for preset in PanelPalette.presets {
            let store = MemorySettingsStore()
            CorePreferences(store: store).panelPalette = preset
            XCTAssertEqual(CorePreferences(store: store).panelPalette, preset,
                           "\(preset.name) did not survive a round trip through the store")
            // `matchingPreset` answers with the first preset holding these values, so a
            // preset that duplicated an earlier one's colours would be shadowed by it and
            // the picker would tick the wrong card for a theme the reader chose.
            XCTAssertEqual(preset.matchingPreset, preset,
                           "\(preset.name) is shadowed by an earlier preset with the same values")
        }

        // Every preset is also a preset: each one omits some field and takes its default,
        // and a field whose *encoding* disappeared would still read back as that default
        // — passing precisely in the case it was meant to catch. Only a palette that
        // states all of them can notice, so here is one, with nothing at a default.
        let everything = PanelPalette(
            name: "Everything",
            accent: ThemeColor(0.9, 0.8, 0.7),
            primaryText: ThemeColor(0.1, 0.2, 0.3),
            secondaryText: ThemeColor(0.4, 0.5, 0.6),
            surface: ThemeColor(0.2, 0.3, 0.4),
            cardFill: ThemeColor(0.5, 0.6, 0.7, 0.2),
            chipFill: ThemeColor(0.5, 0.6, 0.7, 0.3),
            hairline: ThemeColor(0.5, 0.6, 0.7, 0.4),
            scrim: ThemeColor(0, 0, 0, 0.5),
            supported: ThemeColor(0.1, 0.9, 0.2),
            contradicted: ThemeColor(0.9, 0.1, 0.2),
            mixed: ThemeColor(0.9, 0.6, 0.1),
            insufficient: ThemeColor(0.2, 0.4, 0.9),
            opinion: ThemeColor(0.6, 0.2, 0.9),
            fontDesign: .rounded,
            cornerScale: 1.25,
            backdrop: .solid)
        let fullStore = MemorySettingsStore()
        CorePreferences(store: fullStore).panelPalette = everything
        XCTAssertEqual(CorePreferences(store: fullStore).panelPalette, everything,
                       "a palette that states every field did not survive the round trip")
    }

    /// Losing a theme is a bad afternoon; refusing to launch is worse.
    func testAStoredThemeThatWillNotParseReadsAsEmber() {
        // The key by name rather than by literal: a rename would otherwise leave this
        // test seeding a key nothing reads, and it would still pass.
        XCTAssertEqual(preferences([CorePreferences.Key.panelPalette: "{ not json"]).panelPalette,
                       .ember)
        // The other layer: this parses as JSON and is still not a palette, so it fails
        // one step further in — inside `decode` rather than at the parse — and has to
        // reach the same fallback. Only the first was pinned.
        XCTAssertEqual(preferences([CorePreferences.Key.panelPalette: "[]"]).panelPalette,
                       .ember)
    }
}

/// A `MemorySettingsStore` whose durability barrier can be made to fail. It keeps the
/// same contract the file and `UserDefaults` stores keep: writes land in memory
/// immediately whether or not the barrier later reports they reached disk.
private final class UnreliableSettingsStore: SettingsStore {
    private var values: [String: Any]
    var synchronizeSucceeds = true

    init(_ initial: [String: Any] = [:]) { values = initial }

    func contains(_ key: String) -> Bool { values[key] != nil }
    func string(for key: String) -> String? { values[key] as? String }
    func double(for key: String) -> Double? { values[key] as? Double }
    func bool(for key: String) -> Bool? { values[key] as? Bool }

    func setString(_ value: String?, for key: String) { values[key] = value }
    func setDouble(_ value: Double?, for key: String) { values[key] = value }
    func setBool(_ value: Bool?, for key: String) { values[key] = value }
    func synchronize() -> Bool { synchronizeSucceeds }
}
