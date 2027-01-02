import XCTest
#if canImport(VervellumKit)
// Linux: the portable code is its own SwiftPM module.
@testable import VervellumKit
#else
// macOS: it is compiled straight into the app target, so there is no separate module.
@testable import Vervellum
#endif

final class ProviderSettingsTests: XCTestCase {

    // MARK: URL shaping

    /// Providers document their endpoint at three different levels of completeness,
    /// and users paste whichever their provider's docs show.
    func testAppendsChatCompletionsToAVersionedBase() {
        XCTAssertEqual(ProviderSettings.chatCompletionsURL(from: "https://api.example.com/v1")?.absoluteString,
                       "https://api.example.com/v1/chat/completions")
        XCTAssertEqual(ProviderSettings.chatCompletionsURL(from: "https://api.example.com/v1/")?.absoluteString,
                       "https://api.example.com/v1/chat/completions")
        XCTAssertEqual(ProviderSettings.chatCompletionsURL(from: "https://api.example.com/api/paas/v4")?.absoluteString,
                       "https://api.example.com/api/paas/v4/chat/completions")
    }

    func testAppendsChatCompletionsToABareHost() {
        XCTAssertEqual(ProviderSettings.chatCompletionsURL(from: "https://api.example.com")?.absoluteString,
                       "https://api.example.com/chat/completions")
    }

    func testPreservesAFullOrCustomPath() {
        XCTAssertEqual(
            ProviderSettings.chatCompletionsURL(from: "https://api.example.com/v1/chat/completions")?.absoluteString,
            "https://api.example.com/v1/chat/completions")
        XCTAssertEqual(
            ProviderSettings.chatCompletionsURL(from: "https://gateway.example.com/llm/route")?.absoluteString,
            "https://gateway.example.com/llm/route")
    }

    // MARK: Endpoint hygiene

    func testRejectsPlainHTTPToARemoteHost() {
        XCTAssertNil(ProviderSettings.chatCompletionsURL(from: "http://api.example.com/v1"))
    }

    /// A local model server has no certificate; refusing HTTP outright would make
    /// Ollama and llama.cpp unusable for no security gain.
    func testAllowsHTTPOnLoopback() {
        XCTAssertNotNil(ProviderSettings.chatCompletionsURL(from: "http://localhost:11434/v1"))
        XCTAssertNotNil(ProviderSettings.chatCompletionsURL(from: "http://127.0.0.1:8080/v1"))
    }

    /// A credential in the URL would leak into logs and Referer headers. Keys belong
    /// in a header.
    func testRejectsURLsCarryingUserInfo() {
        XCTAssertNil(ProviderSettings.chatCompletionsURL(from: "https://secret@api.example.com/v1"))
        XCTAssertNil(ProviderSettings.chatCompletionsURL(from: "https://user:pass@api.example.com/v1"))
    }

    func testRejectsEmptyAndHostlessInput() {
        XCTAssertNil(ProviderSettings.chatCompletionsURL(from: ""))
        XCTAssertNil(ProviderSettings.chatCompletionsURL(from: "   "))
        XCTAssertNil(ProviderSettings.chatCompletionsURL(from: "https:/v1"))
    }

    // MARK: Readiness

    func testReportsEveryMissingPiece() {
        let problems = ProviderSettings(modelEndpoint: "", modelName: "")
            .problems(hasModelKey: false, hasSearchKey: false)
        XCTAssertEqual(problems.count, 3)
    }

    /// A local model server needs no key, so a missing model key must not block a run.
    func testAModelKeyIsOptional() {
        let settings = ProviderSettings(modelEndpoint: "https://api.example.com/v1", modelName: "m")
        XCTAssertTrue(settings.problems(hasModelKey: false, hasSearchKey: true).isEmpty)
    }

    func testASearchKeyIsRequired() {
        let settings = ProviderSettings(modelEndpoint: "https://api.example.com/v1", modelName: "m")
        XCTAssertEqual(settings.problems(hasModelKey: true, hasSearchKey: false).count, 1)
    }

    /// `/direct` never contacts the search server, so a broken search endpoint — or no
    /// search key at all — must not block the one mode that still works when search is
    /// misconfigured. That is exactly when someone reaches for it.
    func testDirectModeIgnoresTheSearchConfiguration() {
        let settings = ProviderSettings(modelEndpoint: "https://api.example.com/v1",
                                        modelName: "m",
                                        searchEndpoint: "not-a-url")
        XCTAssertTrue(settings.problems(hasModelKey: true, hasSearchKey: false,
                                        requiresSearch: false).isEmpty)
        XCTAssertFalse(settings.problems(hasModelKey: true, hasSearchKey: false).isEmpty)
    }

    /// A missing *model* endpoint still blocks direct mode: that one it does contact.
    func testDirectModeStillNeedsTheModelEndpoint() {
        let settings = ProviderSettings(modelEndpoint: "", modelName: "")
        XCTAssertEqual(settings.problems(hasModelKey: true, hasSearchKey: true,
                                         requiresSearch: false).count, 2)
    }

    func testRejectsANonHTTPSSearchEndpoint() {
        let settings = ProviderSettings(modelEndpoint: "https://api.example.com/v1",
                                        modelName: "m",
                                        searchEndpoint: "http://search.example.com/mcp")
        XCTAssertFalse(settings.problems(hasModelKey: true, hasSearchKey: true).isEmpty)
    }

    // MARK: Provider profiles

    /// The single-provider initializer is the migration path for a settings file that
    /// predates the list, so the profile it makes has to land on the account the old
    /// build's Keychain item is already under.
    func testTheSingleProviderInitializerKeepsTheLegacyAccount() {
        let settings = ProviderSettings(modelEndpoint: "https://api.example.com/v1", modelName: "m")
        XCTAssertEqual(settings.modelProfiles.count, 1)
        XCTAssertEqual(settings.modelProfiles.first?.keyAccount, SecretAccount.modelAPIKey.rawValue)
        XCTAssertEqual(settings.selectedModel?.model, "m")
    }

    /// A second provider gets a slot of its own, or one key would answer for both.
    func testAnAddedProviderGetsItsOwnSecretAccount() {
        let added = ModelProfile.new(name: "Local", endpoint: "http://localhost:11434/v1", model: "llama")
        XCTAssertNotEqual(added.keyAccount, SecretAccount.modelAPIKey.rawValue)
        XCTAssertTrue(added.keyAccount.hasPrefix(SecretAccount.modelAPIKey.rawValue + "."))
        XCTAssertEqual(added.secretAccount.rawValue, added.keyAccount)
    }

    /// A settings file that lost its selection must degrade to "the one at the top",
    /// not to "not configured".
    func testAnUnknownSelectionFallsBackToTheFirstProvider() {
        let first = ModelProfile.new(name: "First", endpoint: "https://a.example.com/v1", model: "a")
        let second = ModelProfile.new(name: "Second", endpoint: "https://b.example.com/v1", model: "b")
        let settings = ProviderSettings(modelProfiles: [first, second], selectedModelID: UUID())
        XCTAssertEqual(settings.selectedModel?.id, first.id)
        XCTAssertEqual(settings.modelName, "a")
    }

    func testSelectingByNameMatchesTheNameTheIdentifierAndAPrefix() {
        let fast = ModelProfile.new(name: "Fast", endpoint: "https://a.example.com/v1", model: "gpt-4o-mini")
        let big = ModelProfile.new(name: "Careful", endpoint: "https://b.example.com/v1", model: "gpt-4o")
        var settings = ProviderSettings(modelProfiles: [fast, big], selectedModelID: fast.id)

        XCTAssertTrue(settings.selectModel(named: "careful"))
        XCTAssertEqual(settings.selectedModel?.id, big.id)

        XCTAssertTrue(settings.selectModel(named: "gpt-4o-mini"))
        XCTAssertEqual(settings.selectedModel?.id, fast.id)

        XCTAssertTrue(settings.selectModel(named: "car"))
        XCTAssertEqual(settings.selectedModel?.id, big.id)
    }

    /// An exact match wins over a prefix, or "/model gpt-4o" would land on whichever
    /// longer identifier happened to be listed first.
    func testAnExactMatchBeatsAPrefix() {
        let mini = ModelProfile.new(name: "Mini", endpoint: "https://a.example.com/v1", model: "gpt-4o-mini")
        let full = ModelProfile.new(name: "Full", endpoint: "https://b.example.com/v1", model: "gpt-4o")
        var settings = ProviderSettings(modelProfiles: [mini, full], selectedModelID: mini.id)
        XCTAssertTrue(settings.selectModel(named: "gpt-4o"))
        XCTAssertEqual(settings.selectedModel?.id, full.id)
    }

    /// Nothing changes when nothing matches: researching with a model the user did not
    /// name is worse than telling them there is no such model.
    func testAnUnmatchedNameChangesNothing() {
        let only = ModelProfile.new(name: "Only", endpoint: "https://a.example.com/v1", model: "a")
        var settings = ProviderSettings(modelProfiles: [only], selectedModelID: only.id)
        XCTAssertFalse(settings.selectModel(named: "something else"))
        XCTAssertFalse(settings.selectModel(named: "   "))
        XCTAssertEqual(settings.selectedModel?.id, only.id)
    }

    /// The single-provider accessors are how the Linux front end and every older
    /// settings file still write. They must edit the selected profile in place rather
    /// than flattening the list.
    func testWritingThroughTheSingleProviderAccessorsEditsOnlyTheSelectedProfile() {
        let first = ModelProfile.new(name: "First", endpoint: "https://a.example.com/v1", model: "a")
        let second = ModelProfile.new(name: "Second", endpoint: "https://b.example.com/v1", model: "b")
        var settings = ProviderSettings(modelProfiles: [first, second], selectedModelID: second.id)

        settings.modelName = "changed"
        settings.modelEndpoint = "https://c.example.com/v1"

        XCTAssertEqual(settings.modelProfiles.count, 2)
        XCTAssertEqual(settings.modelProfiles[0].model, "a", "The unselected profile is untouched")
        XCTAssertEqual(settings.modelProfiles[1].model, "changed")
        XCTAssertEqual(settings.modelProfiles[1].endpoint, "https://c.example.com/v1")
        XCTAssertEqual(settings.modelProfiles[1].keyAccount, second.keyAccount,
                       "Editing a profile must not move its key")
    }

    func testWritingThroughTheAccessorsCreatesAProfileWhenTheListIsEmpty() {
        var settings = ProviderSettings(modelProfiles: [])
        settings.modelEndpoint = "https://api.example.com/v1"
        settings.modelName = "m"
        XCTAssertEqual(settings.modelProfiles.count, 1)
        XCTAssertEqual(settings.modelProfiles.first?.keyAccount, SecretAccount.modelAPIKey.rawValue)
        XCTAssertEqual(settings.selectedModel?.model, "m")
    }

    /// Only the selected provider is validated: a second one the user is halfway
    /// through configuring must not block a question asked with the first.
    func testValidationLooksOnlyAtTheSelectedProvider() {
        let good = ModelProfile.new(name: "Good", endpoint: "https://a.example.com/v1", model: "a")
        let halfDone = ModelProfile.new(name: "Half", endpoint: "", model: "")
        let settings = ProviderSettings(modelProfiles: [good, halfDone], selectedModelID: good.id)
        XCTAssertTrue(settings.problems(hasModelKey: true, hasSearchKey: true).isEmpty)
    }

    /// Provider ids key both the credential snapshot and the model-client cache. Two
    /// rows sharing one would make the later row's secret available to the earlier
    /// row's endpoint, so damaged settings have to fail before either can be contacted.
    func testDuplicateProviderIDsBlockAResearchTurn() {
        let model = ModelProfile.new(name: "First", endpoint: "https://a.example.com/v1",
                                     model: "a")
        var duplicateModel = ModelProfile.new(name: "Second",
                                              endpoint: "https://b.example.com/v1", model: "b")
        duplicateModel.id = model.id

        let search = SearchProfile.new(name: "First search", kind: .searxng,
                                       endpoint: "https://search-a.example.com")
        var duplicateSearch = SearchProfile.new(name: "Second search", kind: .searxng,
                                                endpoint: "https://search-b.example.com")
        duplicateSearch.id = search.id

        let settings = ProviderSettings(modelProfiles: [model, duplicateModel],
                                        selectedModelID: model.id,
                                        searchProfiles: [search, duplicateSearch],
                                        selectedSearchID: search.id)

        XCTAssertEqual(settings.problems(hasModelKey: true, hasSearchKey: true), [
            "Two or more model providers have the same internal identifier. Remove and re-add one in \(SettingsGuidance.window).",
            "Two or more search providers have the same internal identifier. Remove and re-add one in \(SettingsGuidance.window).",
        ])
        XCTAssertEqual(settings.problems(hasModelKey: true, hasSearchKey: true,
                                         requiresSearch: false), [
            "Two or more model providers have the same internal identifier. Remove and re-add one in \(SettingsGuidance.window).",
        ], "an unused search configuration does not block a no-search turn")
    }

    /// A damaged search list must not take away the one mode that can still answer.
    func testDuplicateSearchIDsAloneDoNotBlockANoSearchTurn() {
        let model = ModelProfile.new(name: "Only", endpoint: "https://a.example.com/v1",
                                     model: "a")
        let search = SearchProfile.new(name: "First search", kind: .searxng,
                                       endpoint: "https://search-a.example.com")
        var duplicateSearch = SearchProfile.new(name: "Second search", kind: .searxng,
                                                endpoint: "https://search-b.example.com")
        duplicateSearch.id = search.id

        let settings = ProviderSettings(modelProfiles: [model], selectedModelID: model.id,
                                        searchProfiles: [search, duplicateSearch],
                                        selectedSearchID: search.id)

        XCTAssertEqual(settings.problems(hasModelKey: true, hasSearchKey: true,
                                         requiresSearch: false), [],
                       "an unused search configuration does not block a no-search turn")
    }

    func testProfilesRoundTripThroughTheEncodedForm() throws {
        let profiles = [
            ModelProfile.new(name: "First", endpoint: "https://a.example.com/v1", model: "a"),
            ModelProfile.new(name: "", endpoint: "http://localhost:11434/v1", model: "llama"),
        ]
        let encoded = try XCTUnwrap(ProviderSettings.encodeModelProfiles(profiles))
        XCTAssertEqual(ProviderSettings.decodeModelProfiles(encoded), profiles)
    }

    /// A list that will not parse costs the extra profiles, never the ability to launch.
    func testAnUnreadableProfileListDecodesToNil() {
        XCTAssertNil(ProviderSettings.decodeModelProfiles("{ not json"))
        XCTAssertNil(ProviderSettings.decodeModelProfiles(""))
    }

    /// A nonempty array where not one row can be read is damaged, not a deliberate
    /// request for no providers. Preserve the pre-salvage nil result so callers can use
    /// the legacy single-provider mirror; an actually empty array remains readable.
    func testAProfileListWhereNothingSurvivesFallsBackAsUnreadable() {
        XCTAssertNil(ProviderSettings.decodeModelProfiles("[17, true]"))
        XCTAssertNil(ProviderSettings.decodeSearchProfiles("[17, true]"))
        XCTAssertEqual(ProviderSettings.decodeModelProfiles("[]"), [])
        XCTAssertEqual(ProviderSettings.decodeSearchProfiles("[]"), [])
    }

    /// A field added later must not make an existing settings file unreadable — the
    /// recovery from that is a user re-pasting every endpoint they had configured.
    func testAProfileMissingFieldsStillDecodes() {
        let sparse = #"[{"endpoint":"https://a.example.com/v1","model":"a"}]"#
        let decoded = ProviderSettings.decodeModelProfiles(sparse)
        XCTAssertEqual(decoded?.count, 1)
        XCTAssertEqual(decoded?.first?.endpoint, "https://a.example.com/v1")
        XCTAssertFalse(decoded?.first?.keyAccount.isEmpty ?? true,
                       "A profile with no recorded account still gets one")
    }

    /// Lenient means present-but-wrong-typed too, and one non-object element must cost
    /// only itself. Otherwise one damaged row makes CorePreferences abandon the whole
    /// list and expose only the legacy single-provider mirror.
    func testMalformedModelProfileFieldsDoNotDiscardTheirNeighbours() throws {
        let valid = ModelProfile.new(name: "Kept", endpoint: "https://kept.example/v1",
                                     model: "kept")
        let encodedValid = try XCTUnwrap(ProviderSettings.encodeModelProfiles([valid]))
        let validObject = String(encodedValid.dropFirst().dropLast())
        let damaged = """
            [17, {
              "id": 42,
              "name": false,
              "endpoint": ["wrong shape"],
              "model": 7,
              "keyAccount": {},
              "sendsImages": "yes"
            }, \(validObject)]
            """

        let decoded = try XCTUnwrap(ProviderSettings.decodeModelProfiles(damaged))
        XCTAssertEqual(decoded.count, 2, "only the non-object entry is dropped")
        XCTAssertEqual(decoded[0].name, "")
        XCTAssertEqual(decoded[0].endpoint, "")
        XCTAssertEqual(decoded[0].model, "")
        XCTAssertTrue(decoded[0].sendsImages)
        XCTAssertFalse(decoded[0].keyAccount.isEmpty)
        XCTAssertEqual(decoded[1], valid)

        let document = "{\"modelProfiles\":\(damaged),\"searchProfiles\":[]}"
        let whole = try JSONDecoder().decode(ProviderSettings.self, from: Data(document.utf8))
        XCTAssertEqual(whole.modelProfiles.count, 2,
                       "the whole-settings Codable path contains the same bad element")
        XCTAssertEqual(whole.modelProfiles.last, valid)
    }

    /// A damaged sibling field defaults on its own; the profile keeps its identity, so
    /// its derived keychain account (and therefore its key) survives. From #167.
    func testACorruptSiblingFieldKeepsTheProfileIdentity() throws {
        let id = UUID()
        let listing = #"[{"id":"\#(id.uuidString)","name":false,"endpoint":"https://kept.example/v1","model":"kept"}]"#

        let decoded = try XCTUnwrap(ProviderSettings.decodeModelProfiles(listing))

        XCTAssertEqual(decoded.count, 1)
        XCTAssertEqual(decoded[0].id, id)
        XCTAssertEqual(decoded[0].name, "")
        XCTAssertEqual(decoded[0].endpoint, "https://kept.example/v1")
        XCTAssertEqual(decoded[0].model, "kept")
        XCTAssertTrue(decoded[0].sendsImages)
        XCTAssertEqual(decoded[0].keyAccount,
                       SecretAccount.derived(from: .modelAPIKey, for: id).rawValue)
    }

    /// A kind that is present but not a string is as unknown as an unrecognised name:
    /// inert, never MCP. Only an absent kind keeps the original MCP default.
    func testANonStringSearchKindIsInertNotMCP() throws {
        let listing = #"[{"name":"Odd","kind":7,"endpoint":"https://odd.example"},{"name":"Old","endpoint":"https://old.example"}]"#
        let decoded = try XCTUnwrap(ProviderSettings.decodeSearchProfiles(listing))
        XCTAssertEqual(decoded.count, 2)
        XCTAssertEqual(decoded[0].kind, .unsupported(""))
        XCTAssertEqual(decoded[1].kind, .mcp)
    }

    /// A profile is never listed as a blank row.
    func testDisplayNameFallsBackThroughTheModelToTheHost() {
        XCTAssertEqual(ModelProfile.new(name: "Named", endpoint: "https://a.example.com", model: "m")
            .displayName, "Named")
        XCTAssertEqual(ModelProfile.new(endpoint: "https://a.example.com", model: "m")
            .displayName, "m")
        XCTAssertEqual(ModelProfile.new(endpoint: "https://api.example.com/v1")
            .displayName, "api.example.com")
        XCTAssertEqual(ModelProfile.new().displayName, "Unnamed provider")
    }

    // MARK: Search providers

    /// The migration path for the search half: a settings file that predates the list
    /// becomes one MCP provider on the account its Keychain item is already under.
    func testTheSingleProviderInitializerMakesAnMCPSearchProviderOnTheLegacyAccount() {
        let settings = ProviderSettings(modelEndpoint: "https://api.example.com/v1", modelName: "m")
        XCTAssertEqual(settings.searchProfiles.count, 1)
        XCTAssertEqual(settings.searchProfiles.first?.kind, .mcp)
        XCTAssertEqual(settings.searchProfiles.first?.keyAccount, SecretAccount.searchAPIKey.rawValue)
        XCTAssertEqual(settings.searchEndpoint, ProviderSettings.defaultSearchEndpoint)
    }

    /// A SearXNG instance is usually open, or fronted by a proxy rather than a token.
    /// Demanding a key would block the most common self-hosted setup.
    func testSearXNGDoesNotRequireAKeyButMCPDoes() {
        var settings = ProviderSettings(modelEndpoint: "https://api.example.com/v1", modelName: "m",
                                        searchEndpoint: "https://searx.example.org",
                                        searchKind: .searxng)
        XCTAssertTrue(settings.problems(hasModelKey: true, hasSearchKey: false).isEmpty)

        settings.searchKind = .mcp
        settings.searchEndpoint = ProviderSettings.defaultSearchEndpoint
        XCTAssertEqual(settings.problems(hasModelKey: true, hasSearchKey: false),
                       ["The web-search key is missing."])
    }

    /// The address is validated the way SearXNG will be reached, not as a bare endpoint:
    /// a home-page URL is valid for SearXNG and would otherwise have to be typed with
    /// `/search` by hand.
    func testASearXNGAddressIsValidatedAsAnInstanceAddress() {
        var settings = ProviderSettings(modelEndpoint: "https://api.example.com/v1", modelName: "m",
                                        searchEndpoint: "https://searx.example.org",
                                        searchKind: .searxng)
        XCTAssertTrue(settings.problems(hasModelKey: true, hasSearchKey: false).isEmpty)

        settings.searchEndpoint = "http://searx.example.org"
        XCTAssertEqual(settings.problems(hasModelKey: true, hasSearchKey: false).count, 1)
    }

    /// The Kagi backend is a command, not a URL, so the rule that every other search
    /// provider is held to — an HTTPS address — is the wrong rule here. What has to be
    /// true is only that there is something to look for; whether a program of that name
    /// exists is asked on the machine that will run it.
    func testAKagiProviderIsValidatedAsACommandRatherThanAURL() {
        var settings = ProviderSettings(modelEndpoint: "https://api.example.com/v1", modelName: "m",
                                        searchEndpoint: "kagi", searchKind: .kagiCLI)
        XCTAssertTrue(settings.problems(hasModelKey: true, hasSearchKey: false).isEmpty)

        // An absolute path is the other thing someone types here, and it is not a URL
        // either.
        settings.searchEndpoint = "/opt/homebrew/bin/kagi"
        XCTAssertTrue(settings.problems(hasModelKey: true, hasSearchKey: false).isEmpty)

        settings.searchEndpoint = "   "
        XCTAssertEqual(settings.problems(hasModelKey: true, hasSearchKey: false),
                       ["The Kagi command is empty."])
    }

    /// `kagi auth` holds the credential, and Vervellum never sees it. Demanding a second
    /// copy would be asking for a secret the app does not need.
    func testAKagiProviderDoesNotRequireAKey() {
        XCTAssertFalse(SearchProviderKind.kagiCLI.requiresKey)
        let settings = ProviderSettings(modelEndpoint: "https://api.example.com/v1", modelName: "m",
                                        searchEndpoint: "kagi", searchKind: .kagiCLI)
        XCTAssertTrue(settings.problems(hasModelKey: true, hasSearchKey: false).isEmpty)
    }

    /// The raw value is what a human types into `settings.json` on Linux, so it is
    /// hyphenated rather than the case name — and it is pinned, because changing it later
    /// would silently drop every configured Kagi provider back to the default.
    func testTheKagiKindIsSpelledTheWayTheSettingsFileSpellsIt() {
        XCTAssertEqual(SearchProviderKind.kagiCLI.rawValue, "kagi-cli")
        XCTAssertEqual(SearchProviderKind(rawValue: "kagi-cli"), .kagiCLI)
        XCTAssertTrue(SearchProviderKind.allCases.contains(.kagiCLI))
    }

    /// An app with no search at all is worse than one pointed at the documented default
    /// — but a blank SearXNG address must stay blank, or the row would name one provider
    /// and research against another.
    func testNormalizationFillsInABlankMCPEndpointOnly() {
        let mcp = ProviderSettings(modelEndpoint: "https://a.example.com/v1", modelName: "m",
                                   searchEndpoint: "   ").normalized()
        XCTAssertEqual(mcp.searchEndpoint, ProviderSettings.defaultSearchEndpoint)

        let searxng = ProviderSettings(modelEndpoint: "https://a.example.com/v1", modelName: "m",
                                       searchEndpoint: "   ", searchKind: .searxng).normalized()
        XCTAssertEqual(searxng.searchEndpoint, "")

        // Kagi fills in, for the opposite reason to SearXNG's: there is exactly one name
        // the tool installs itself under, so a blank field is the common case rather than
        // an unfinished one, and filling it in names the provider the row already names.
        let kagi = ProviderSettings(modelEndpoint: "https://a.example.com/v1", modelName: "m",
                                    searchEndpoint: "   ", searchKind: .kagiCLI).normalized()
        XCTAssertEqual(kagi.searchEndpoint, ProviderSettings.defaultKagiCommand)
    }

    func testSearchProfilesRoundTripThroughTheEncodedForm() throws {
        let profiles = [
            SearchProfile.new(name: "z.ai", kind: .mcp, endpoint: ProviderSettings.defaultSearchEndpoint),
            SearchProfile.new(name: "Mine", kind: .searxng, endpoint: "https://searx.example.org"),
        ]
        let encoded = try XCTUnwrap(ProviderSettings.encodeSearchProfiles(profiles))
        XCTAssertEqual(ProviderSettings.decodeSearchProfiles(encoded), profiles)
    }

    func testMalformedSearchProfileFieldsDoNotDiscardTheirNeighbours() throws {
        let valid = SearchProfile.new(name: "Kept", kind: .searxng,
                                      endpoint: "https://kept.example")
        let encodedValid = try XCTUnwrap(ProviderSettings.encodeSearchProfiles([valid]))
        let validObject = String(encodedValid.dropFirst().dropLast())
        let damaged = """
            [true, {
              "id": [],
              "name": 12,
              "kind": "searxng",
              "endpoint": false,
              "keyAccount": 99
            }, \(validObject)]
            """

        let decoded = try XCTUnwrap(ProviderSettings.decodeSearchProfiles(damaged))
        XCTAssertEqual(decoded.count, 2, "only the non-object entry is dropped")
        XCTAssertEqual(decoded[0].name, "")
        XCTAssertEqual(decoded[0].kind, .searxng)
        XCTAssertEqual(decoded[0].endpoint, "")
        XCTAssertFalse(decoded[0].keyAccount.isEmpty)
        XCTAssertEqual(decoded[1], valid)

        let document = "{\"modelProfiles\":[],\"searchProfiles\":\(damaged)}"
        let whole = try JSONDecoder().decode(ProviderSettings.self, from: Data(document.utf8))
        XCTAssertEqual(whole.searchProfiles.count, 2,
                       "the whole-settings Codable path contains the same bad element")
        XCTAssertEqual(whole.searchProfiles.last, valid)
    }

    /// A settings file written by a newer build must keep its provider row without
    /// silently treating that provider as MCP. Coercion could send its endpoint and key
    /// through a protocol the user never selected, while losing the original spelling
    /// on the next save would make a later upgrade unable to recover it.
    func testAnUnknownSearchKindIsPreservedButCannotRun() throws {
        let listing = #"[{"name":"Future","kind":"quantum","endpoint":"https://x.example.org"}]"#
        let decoded = try XCTUnwrap(ProviderSettings.decodeSearchProfiles(listing))
        let profile = try XCTUnwrap(decoded.first)
        XCTAssertEqual(decoded.count, 1)
        XCTAssertEqual(profile.kind, .unsupported("quantum"))
        XCTAssertEqual(profile.kind.rawValue, "quantum")
        XCTAssertEqual(profile.kind.label, "quantum (unsupported)")
        XCTAssertEqual(profile.name, "Future")
        XCTAssertEqual(SearchProviderKind.unsupported("future\n\u{202E}kind").label,
                       "future kind (unsupported)",
                       "a stored spelling cannot add rows or reorder the settings UI")

        let reencoded = try XCTUnwrap(ProviderSettings.encodeSearchProfiles(decoded))
        XCTAssertTrue(reencoded.contains(#""kind":"quantum""#), reencoded)
        XCTAssertEqual(ProviderSettings.decodeSearchProfiles(reencoded), decoded)
        XCTAssertFalse(SearchProviderKind.allCases.contains(profile.kind))

        var settings = ProviderSettings(modelEndpoint: "https://model.example/v1",
                                        modelName: "model")
        settings.searchProfiles = decoded
        settings.selectedSearchID = profile.id
        XCTAssertEqual(settings.problems(hasModelKey: true, hasSearchKey: true), [
            "The selected search provider type is not supported by this version. "
                + "Choose a supported provider in \(SettingsGuidance.window).",
        ])
        XCTAssertTrue(settings.problems(hasModelKey: true, hasSearchKey: true,
                                        requiresSearch: false).isEmpty)

        let commandRunner = StubCommandRunner { _ in .unrouted }
        let testCredential = UUID().uuidString
        XCTAssertThrowsError(try SearchBackendFactory.make(
            profile: profile, apiKey: testCredential,
            trace: ResearchTrace(sink: SilentLog()), commandRunner: commandRunner))
        XCTAssertTrue(commandRunner.resolved.isEmpty)

        settings.searchProfiles[0].kind = .searxng
        let replaced = try XCTUnwrap(ProviderSettings.encodeSearchProfiles(settings.searchProfiles))
        XCTAssertTrue(replaced.contains(#""kind":"searxng""#), replaced)
        XCTAssertFalse(replaced.contains("quantum"), replaced)
    }

    /// The backends are told apart by protocol, not by guessing from the address.
    func testTheBackendFactoryBuildsTheKindTheProfileNames() throws {
        let trace = ResearchTrace(sink: SilentLog())
        let mcp = try SearchBackendFactory.make(
            profile: SearchProfile.new(kind: .mcp, endpoint: ProviderSettings.defaultSearchEndpoint),
            apiKey: "k", trace: trace)
        XCTAssertTrue(mcp is SearchMCPClient)

        let searxng = try SearchBackendFactory.make(
            profile: SearchProfile.new(kind: .searxng, endpoint: "https://searx.example.org"),
            apiKey: nil, trace: trace)
        XCTAssertTrue(searxng is SearXNGClient)

        let runner = StubCommandRunner { _ in .unrouted }
        let kagi = try SearchBackendFactory.make(
            profile: SearchProfile.new(kind: .kagiCLI, endpoint: "kagi"),
            apiKey: nil, trace: trace, commandRunner: runner)
        XCTAssertTrue(kagi is KagiCLIClient)
        // The command it looked for is the one the profile holds, not a hardcoded name.
        XCTAssertEqual(runner.resolved, ["kagi"])
    }

    /// A Kagi provider whose tool is not installed fails while the settings are being
    /// read — before the turn's first billable call — and the message has to be one
    /// somebody can act on, because "not found" is the failure most users will hit first.
    func testTheBackendFactoryRefusesAKagiProviderWithNoTool() {
        let runner = StubCommandRunner(executable: nil) { _ in .unrouted }
        XCTAssertThrowsError(try SearchBackendFactory.make(
            profile: SearchProfile.new(kind: .kagiCLI, endpoint: "kagi"),
            apiKey: nil, trace: ResearchTrace(sink: SilentLog()),
            commandRunner: runner)) { error in
            let message = (error as? ResearchError)?.message ?? "\(error)"
            XCTAssertTrue(message.contains("kagi-cli"), message)
            XCTAssertTrue(message.contains("full path"), message)
        }
        XCTAssertEqual(runner.resolved, ["kagi"])
    }

    /// A missing MCP key fails before the billable planning call, which is why the
    /// backend is built first.
    func testTheBackendFactoryRefusesAnMCPProviderWithNoKey() {
        XCTAssertThrowsError(try SearchBackendFactory.make(
            profile: SearchProfile.new(kind: .mcp, endpoint: ProviderSettings.defaultSearchEndpoint),
            apiKey: nil, trace: ResearchTrace(sink: SilentLog())))
    }

    // MARK: Fallback chain

    private func chainProfile(_ name: String) -> ModelProfile {
        ModelProfile.new(name: name, endpoint: "https://\(name).example.com/v1", model: name)
    }

    /// The chain starts at the selection, because the picker claims that provider
    /// answers — and the rest follow in the order the Providers list shows.
    func testTheChainStartsAtTheSelectionAndKeepsListOrder() {
        let alpha = chainProfile("alpha")
        let beta = chainProfile("beta")
        let gamma = chainProfile("gamma")
        var settings = ProviderSettings(modelProfiles: [alpha, beta, gamma],
                                        selectedModelID: beta.id)
        XCTAssertEqual(settings.modelChain.map(\.model), ["beta", "alpha", "gamma"])

        settings.selectedModelID = alpha.id
        XCTAssertEqual(settings.modelChain.map(\.model), ["alpha", "beta", "gamma"])
    }

    /// Off is the single-provider behaviour, expressed as a one-element chain so every
    /// caller can be written against a chain rather than branching.
    /// `PRIVACY.md` and the README both state that fallback is on unless the reader
    /// turns it off, and a privacy document that describes where a question goes has to
    /// be right about that. Pinned mechanically rather than by the convention that
    /// somebody rereads two files after changing a constant.
    func testFallbackIsOnByDefaultAsThePrivacyDocumentSays() {
        XCTAssertTrue(ProviderSettings.defaultModelFallback)
        XCTAssertTrue(ProviderSettings(modelProfiles: []).modelFallback,
                      "and the initialiser takes that default rather than its own")
    }

    /// The upgrade path, which the two assertions above do not cover: a settings file
    /// written before this key existed has to read as on, not as the `false` a synthesized
    /// `Bool` decode would hand back. Everybody upgrading arrives through this line, and
    /// they would lose the feature silently.
    func testFallbackIsOnWhenTheStoredSettingsPredateTheKey() throws {
        let before = #"{"modelProfiles":[],"searchProfiles":[]}"#
        let decoded = try JSONDecoder().decode(ProviderSettings.self, from: Data(before.utf8))
        XCTAssertTrue(decoded.modelFallback)
        // And a value of the wrong type reads as the default rather than costing the
        // reader the whole document — the leniency every other field here has.
        let wrong = #"{"modelProfiles":[],"searchProfiles":[],"modelFallback":"yes"}"#
        let salvaged = try JSONDecoder().decode(ProviderSettings.self, from: Data(wrong.utf8))
        XCTAssertTrue(salvaged.modelFallback)
    }

    /// An absent mode predates page reading and retains its old default. A mode written
    /// by a newer build, or a damaged value, must not unexpectedly expose direct page
    /// requests when this build cannot honour what the user selected.
    func testUnknownDecodedPageReadingModesFailClosed() throws {
        let before = #"{"modelProfiles":[],"searchProfiles":[]}"#
        XCTAssertEqual(try JSONDecoder().decode(ProviderSettings.self,
                                                from: Data(before.utf8)).pageReading,
                       .direct)

        let future = #"{"modelProfiles":[],"searchProfiles":[],"pageReading":"future-proxy"}"#
        XCTAssertEqual(try JSONDecoder().decode(ProviderSettings.self,
                                                from: Data(future.utf8)).pageReading,
                       .off)

        let damaged = #"{"modelProfiles":[],"searchProfiles":[],"pageReading":7}"#
        XCTAssertEqual(try JSONDecoder().decode(ProviderSettings.self,
                                                from: Data(damaged.utf8)).pageReading,
                       .off)

        let explicitNull = #"{"modelProfiles":[],"searchProfiles":[],"pageReading":null}"#
        XCTAssertEqual(try JSONDecoder().decode(ProviderSettings.self,
                                                from: Data(explicitNull.utf8)).pageReading,
                       .off, "an explicit but unusable value fails closed")

        for mode in PageReadingMode.allCases {
            let document = "{\"modelProfiles\":[],\"searchProfiles\":[],"
                + "\"pageReading\":\"\(mode.rawValue)\"}"
            XCTAssertEqual(try JSONDecoder().decode(ProviderSettings.self,
                                                    from: Data(document.utf8)).pageReading,
                           mode)
        }
    }

    func testFallbackOffLeavesOnlyTheSelection() {
        let alpha = chainProfile("alpha")
        let beta = chainProfile("beta")
        let settings = ProviderSettings(modelProfiles: [alpha, beta],
                                        selectedModelID: beta.id,
                                        modelFallback: false)
        XCTAssertEqual(settings.modelChain.map(\.model), ["beta"])
    }

    /// A stale selection degrades to "the one at the top" everywhere else, and the chain
    /// must not be the exception that researches with nothing.
    func testAStaleSelectionStillProducesAChain() {
        let alpha = chainProfile("alpha")
        let beta = chainProfile("beta")
        let settings = ProviderSettings(modelProfiles: [alpha, beta], selectedModelID: UUID())
        XCTAssertEqual(settings.modelChain.map(\.model), ["alpha", "beta"])
    }

    /// The same degradation from the other direction: nothing selected at all. It runs
    /// through `selectedModel`'s `?? modelProfiles.first`, exactly as a stale id does —
    /// pinned so the two cannot drift apart into separate paths later.
    func testANilSelectionStillProducesAChain() {
        let alpha = chainProfile("alpha")
        let beta = chainProfile("beta")
        let settings = ProviderSettings(modelProfiles: [alpha, beta], selectedModelID: nil)
        XCTAssertEqual(settings.modelChain.map(\.model), ["alpha", "beta"])
    }

    /// The Settings caption prints the order back to the reader through this same
    /// helper. Pinned as one rule so a caption cannot describe a chain the runner does
    /// not walk — including when the saved selection no longer exists, where both have
    /// to degrade to the first profile rather than disagree about which is the head.
    func testTheSharedOrderingIsTheChainsOwn() {
        let alpha = chainProfile("alpha")
        let beta = chainProfile("beta")
        let gamma = chainProfile("gamma")
        let profiles = [alpha, beta, gamma]

        let settings = ProviderSettings(modelProfiles: profiles, selectedModelID: beta.id)
        XCTAssertEqual(
            ProviderSettings.chainOrder(profiles, selectedID: beta.id).map(\.model),
            settings.modelChain.map(\.model))
        XCTAssertEqual(settings.modelChain.map(\.model), ["beta", "alpha", "gamma"])

        // The raw id rather than `stale.selectedModelID`, so this keeps testing the stale
        // case if the initializer ever starts normalizing an unknown selection down to
        // the first profile. Read back, it would quietly become the ordinary alpha-first
        // check and still pass, while the scenario named above lost its coverage.
        let staleID = UUID()
        let stale = ProviderSettings(modelProfiles: profiles, selectedModelID: staleID)
        XCTAssertEqual(
            ProviderSettings.chainOrder(profiles, selectedID: staleID).map(\.model),
            stale.modelChain.map(\.model))

        XCTAssertTrue(ProviderSettings.chainOrder([], selectedID: nil).isEmpty)
    }

    func testNoProvidersIsAnEmptyChain() {
        XCTAssertTrue(ProviderSettings(modelProfiles: []).modelChain.isEmpty)
    }

    /// The chain reaches endpoints the selected provider's key was never issued for, so
    /// each profile's own slot has to be read.
    func testEveryProvidersKeyIsCollectedByProfile() throws {
        let alpha = chainProfile("alpha")
        let beta = chainProfile("beta")
        let unkeyed = chainProfile("local")
        let settings = ProviderSettings(modelProfiles: [alpha, beta, unkeyed],
                                        selectedModelID: alpha.id)
        let secrets = EphemeralSecretStore()
        try secrets.set("alpha-key", for: alpha.secretAccount)
        try secrets.set("beta-key", for: beta.secretAccount)

        let keys = secrets.modelKeys(for: settings)
        // The count as well as the entries: three assertions about three known ids say
        // nothing about a fourth, and a map with a slot for a profile that is not in the
        // settings would be a key sent to an endpoint the chain never walks.
        XCTAssertEqual(keys.count, 2, "two keyed profiles, and nothing else in the map")
        XCTAssertEqual(keys[alpha.id], "alpha-key")
        XCTAssertEqual(keys[beta.id], "beta-key")
        XCTAssertNil(keys[unkeyed.id], "a local server takes no key, and sends no header")
    }

    /// With fallback off there is nowhere to fall back to, so the spare's key is neither
    /// read nor held. `Environment` carries this map for the length of a turn and is the
    /// value this app documents as the most expensive thing it owns to print — a secret
    /// kept in it for a provider the turn cannot dial is a keychain read spent to widen
    /// what one hurried `print` could spill.
    func testOnlyTheSelectionsKeyIsCollectedWhenFallbackIsOff() throws {
        let alpha = chainProfile("alpha")
        let beta = chainProfile("beta")
        let settings = ProviderSettings(modelProfiles: [alpha, beta], selectedModelID: beta.id,
                                        modelFallback: false)
        let secrets = EphemeralSecretStore()
        try secrets.set("alpha-key", for: alpha.secretAccount)
        try secrets.set("beta-key", for: beta.secretAccount)

        XCTAssertEqual(secrets.modelKeys(for: settings), [beta.id: "beta-key"],
                       "only the provider the chain can reach")
    }
}
