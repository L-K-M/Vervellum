import XCTest
#if canImport(VervellumKit)
// Linux: the portable code is its own SwiftPM module.
@testable import VervellumKit
#else
// macOS: it is compiled straight into the app target, so there is no separate module.
@testable import Vervellum
#endif

/// `ResearchRunner` driven end to end over a scripted transport.
///
/// Everything else about the pipeline was already testable — the parsers, the context
/// budget, the citation rules, the numbering — and every one of those is a *piece*. What
/// no test could reach was the order the pieces run in and what each stage is actually
/// sent, which is where the two most recent features live: a question's links are read
/// before the planner so that the plan can be informed by them, and the pages they
/// produce become the turn's first numbered sources. Both of those are claims about
/// sequence, and a unit test of a pure function cannot make them.
///
/// The transport is the only thing faked. Requests are built, search arguments validated
/// against the advertised schema, replies parsed and evidence assembled by the real code
/// — see `StubTransport` for why the seam is there and not higher up.
final class ResearchRunnerTests: XCTestCase {

    // MARK: Fixtures

    /// Counts account reads, so the environment constructor cannot quietly go back to
    /// probing the selected provider once for its scalar key and again for its chain.
    private final class CountingSecretStore: SecretStore {
        private var values: [SecretAccount: String] = [:]
        private(set) var reads: [SecretAccount: Int] = [:]
        var backendDescription: String { "test" }

        func value(for account: SecretAccount) -> String? {
            reads[account, default: 0] += 1
            return values[account]
        }

        func set(_ secret: String, for account: SecretAccount) throws {
            values[account] = secret
        }

        func delete(_ account: SecretAccount) throws {
            values.removeValue(forKey: account)
        }
    }

    private static let modelEndpoint = "https://model.test/v1"
    private static let modelURL = "https://model.test/v1/chat/completions"
    private static let searchEndpoint = "https://search.test"

    private func settings(pageReading: PageReadingMode = .direct,
                          searchKind: SearchProviderKind = .searxng,
                          searchEndpoint: String = ResearchRunnerTests.searchEndpoint,
                          sendsImages: Bool = false,
                          extraSearchEndpoints: [String] = []) -> ProviderSettings {
        var settings = ProviderSettings(modelEndpoint: Self.modelEndpoint,
                                        modelName: "test-model",
                                        searchEndpoint: searchEndpoint,
                                        searchKind: searchKind,
                                        pageReading: pageReading)
        // Without a profile to stamp, `sendsImages` would be a silently ignored
        // argument and every image test would run on the default configuration.
        XCTAssertFalse(settings.modelProfiles.isEmpty,
                       "no model profile to configure; sendsImages would do nothing")
        for index in settings.modelProfiles.indices {
            settings.modelProfiles[index].sendsImages = sendsImages
        }
        // Deep mode asks every compatible configured engine; the extra profiles share the
        // selected one's kind and carry no key, which SearXNG tolerates.
        for (offset, endpoint) in extraSearchEndpoints.enumerated() {
            settings.searchProfiles.append(
                SearchProfile(id: UUID(), name: "spare-\(offset)", kind: searchKind,
                              endpoint: endpoint,
                              keyAccount: "test.spare.\(offset)"))
        }
        return settings
    }

    private func environment(pageReading: PageReadingMode = .direct,
                             searchKind: SearchProviderKind = .searxng,
                             searchEndpoint: String = ResearchRunnerTests.searchEndpoint,
                             sendsImages: Bool = false,
                             extraSearchEndpoints: [String] = [])
        -> ResearchRunner.Environment {
        ResearchRunner.Environment(settings: settings(pageReading: pageReading,
                                                      searchKind: searchKind,
                                                      searchEndpoint: searchEndpoint,
                                                      sendsImages: sendsImages,
                                                      extraSearchEndpoints: extraSearchEndpoints),
                                   modelKey: "model-key", searchKey: nil)
    }

    private func run(_ question: String,
                     mode: ResearchRunner.Mode = .research,
                     pageReading: PageReadingMode = .direct,
                     searchKind: SearchProviderKind = .searxng,
                     searchEndpoint: String = ResearchRunnerTests.searchEndpoint,
                     transport: StubTransport,
                     logSink: LogSink = SilentLog(),
                     commandRunner: StubCommandRunner = StubCommandRunner { _ in .unrouted },
                     sendsImages: Bool = false,
                     attachments: [Attachment] = [],
                     extraSearchEndpoints: [String] = [],
                     attachmentBytes: @escaping (Attachment) -> Data? = { _ in nil })
        async -> ResearchTurn {
        let runner = ResearchRunner(environment: environment(pageReading: pageReading,
                                                             searchKind: searchKind,
                                                             searchEndpoint: searchEndpoint,
                                                             sendsImages: sendsImages,
                                                             extraSearchEndpoints: extraSearchEndpoints),
                                    trace: ResearchTrace(sink: logSink),
                                    transport: transport,
                                    commandRunner: commandRunner,
                                    attachmentBytes: attachmentBytes)
        var turn = ResearchTurn(question: question)
        turn.attachments = attachments
        return await runner.run(turn, mode: mode, history: [], onUpdate: { _ in })
    }

    /// The stage a chat-completions request belongs to, read off its system prompt.
    ///
    /// The stages share one endpoint, so the prompt is what tells them apart — which is
    /// also a small guard on the prompts themselves: a stage that stopped sending the
    /// prompt it is named for would stop being routed here.
    private enum Stage {
        case plan, deepPlan, answer, assess, revise, regatherPlan, agentStep
    }

    private static func stage(of call: StubTransport.Call) -> Stage? {
        guard let prompt = call.systemPrompt else { return nil }
        // The deep round is tested first even though the two phrases do not currently
        // overlap: they are two spellings of the same job, and a later round's prompt
        // that borrowed a clause from the first would be classified as round one and fed
        // round one's reply — which surfaces as a wrong search count several assertions
        // away from the cause.
        if prompt.contains("TASK: this is round") { return .deepPlan }
        if prompt.contains("TASK: plan the web searches") { return .plan }
        if prompt.contains("TASK: answer the user's question using the numbered evidence") {
            return .answer
        }
        if prompt.contains("TASK: assess the material claims") { return .assess }
        // Answered before this one and by a longer phrase, because both stages talk
        // about "the answer": the revision prompt repeats the citation rule "exactly as
        // it was for the answer", and a looser answer test would swallow it and feed the
        // revision the answer's script.
        if prompt.contains("TASK: correct an answer you are given") { return .revise }
        if prompt.contains("TASK: the answer has been written and checked") {
            return .regatherPlan
        }
        if prompt.contains("TASK: gather the evidence to answer the user's question") {
            return .agentStep
        }
        return nil
    }

    private static func plan(_ query: String,
                            purpose: String = "settle the question") -> [String: Any] {
        let search: [String: Any] = ["purpose": purpose, "arguments": ["q": query]]
        return ["reading": "The question asks about a documented fact.", "searches": [search]]
    }

    private static func searxng(_ hits: [(url: String, title: String)]) -> [String: Any] {
        ["results": hits.map { ["url": $0.url, "title": $0.title, "content": "A summary of \($0.title)."] }]
    }

    /// One complete MCP search-server script, parameterised by the schema it advertises.
    /// The runner tests need the real handshake so projection is exercised against the
    /// descriptor `SearchMCPClient` actually retained, not a higher-level fake.
    private static func mcpReply(_ call: StubTransport.Call,
                                 properties: [String: Any],
                                 required: [String]) -> StubTransport.Reply {
        guard let method = call.body?["method"] as? String else { return .unrouted }
        if method == "notifications/initialized" { return .json([:]) }
        guard let id = call.body?["id"] as? Int else { return .unrouted }

        let result: [String: Any]
        switch method {
        case "initialize":
            result = ["protocolVersion": "2025-03-26"]
        case "tools/list":
            result = ["tools": [[
                "name": "web_search_prime",
                "inputSchema": [
                    "type": "object", "properties": properties,
                    "required": required,
                ] as [String: Any],
            ]]]
        case "tools/call":
            result = ["structuredContent": Self.searxng([(
                url: "https://mcp.example/hit", title: "MCP hit")])]
        default:
            return .unrouted
        }
        return .json(["jsonrpc": "2.0", "id": id, "result": result])
    }

    private static let assessment: [String: Any] = {
        let finding: [String: Any] = [
            "claim": "The page says what the answer says it says.",
            "verdict": "supported",
            "reasoning": "The page text states it directly.",
            "sources": [1],
        ]
        return [
            "findings": [finding],
            "limitations": "Only one page was consulted.",
            "followups": ["What does the other side say?"],
        ]
    }()

    /// An assessment with one finding of the given verdict, for the revision tests.
    private static func assessment(verdict: String,
                                   claim: String = "Parallax is measured in arcseconds.",
                                   sources: [Int] = [1],
                                   alongside: [(verdict: String, claim: String)] = [])
        -> [String: Any] {
        func finding(_ verdict: String, _ claim: String) -> [String: Any] {
            [
                "claim": claim,
                "verdict": verdict,
                "reasoning": "What the evidence does and does not carry.",
                "sources": sources,
            ]
        }
        // `alongside` exists so a fixture can carry a second verdict. Every one of these
        // used to hold exactly one finding, which meant `isShownToReviser` was only ever
        // asked what it returns and never what it *does*.
        return ["findings": [finding(verdict, claim)] + alongside.map { finding($0.verdict, $0.claim) },
                "limitations": "", "followups": []]
    }

    // MARK: Direct answers

    private final class RecordingLog: LogSink {
        private let lock = NSLock()
        private var lines: [String] = []

        var messages: [String] {
            lock.lock()
            defer { lock.unlock() }
            return lines
        }

        func write(_ level: LogLevel, _ message: String) {
            lock.lock()
            defer { lock.unlock() }
            lines.append(message)
        }
    }

    /// The scalar selected keys and the fallback-chain dictionaries describe the same
    /// accounts. Reading them separately costs a second keyring round trip per selected
    /// provider on Linux and can never produce a different correct answer.
    func testEnvironmentReadsEachSelectedCredentialOnce() throws {
        let configured = settings()
        let secrets = CountingSecretStore()
        let model = try XCTUnwrap(configured.selectedModel)
        let search = try XCTUnwrap(configured.selectedSearch)
        try secrets.set("model-key", for: model.secretAccount)
        try secrets.set("search-key", for: search.secretAccount)

        let environment = ResearchRunner.Environment(settings: configured, secrets: secrets)

        XCTAssertEqual(environment.modelKey, "model-key")
        XCTAssertEqual(environment.searchKey, "search-key")
        XCTAssertEqual(secrets.reads[model.secretAccount], 1)
        XCTAssertEqual(secrets.reads[search.secretAccount], 1)
    }

    func testDirectAnswerKeepsItsContextProgressWarningsAndTraceLabel() async throws {
        let transport = StubTransport { call in
            call.kind == .stream
                ? .stream(["First [9]. ", "See https://invented.example/."])
                : .unrouted
        }
        var captured = environment()
        captured.settings.searchEndpoint = "not a search endpoint"
        let log = RecordingLog()
        let runner = ResearchRunner(environment: captured,
                                    trace: ResearchTrace(id: "direct", sink: log),
                                    transport: transport, attachmentBytes: { _ in nil })
        var prior = ResearchTurn(question: "Earlier question")
        prior.stage = .complete
        prior.answer = "Earlier answer."
        var submitted = ResearchTurn(question: "Explain this https://linked.example/page")
        submitted.level = .direct
        submitted.addNotice(.noEvidence)
        var snapshots: [ResearchTurn] = []

        let finished = await runner.run(submitted, mode: .direct, history: [prior]) {
            snapshots.append($0)
        }

        XCTAssertEqual(finished.stage, .complete)
        XCTAssertEqual(finished.answer, "First [9]. See https://invented.example/.")
        XCTAssertEqual(finished.model, "test-model")
        XCTAssertEqual(finished.notices, [.noEvidence, .invalidCitation, .literalURL])
        XCTAssertTrue(finished.sources.isEmpty)
        XCTAssertTrue(finished.findings.isEmpty)
        XCTAssertTrue(snapshots.contains { $0.stage == .answering && $0.answer == "First [9]. " })
        XCTAssertEqual(snapshots.last, finished)

        XCTAssertEqual(transport.calls.count, 1, "Direct answers never search or read pasted links")
        let call = try XCTUnwrap(transport.calls.first)
        XCTAssertEqual(call.systemPrompt, ResearchPrompts.direct)
        XCTAssertEqual(call.body?["model"] as? String, "test-model")
        XCTAssertEqual(call.body?["stream"] as? Bool, true)
        let content = try XCTUnwrap(call.userContent)
        let payload = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(content.utf8)) as? [String: Any])
        XCTAssertEqual(Set(payload.keys), ["question", "today", "thread"])
        XCTAssertEqual(payload["question"] as? String, submitted.question)
        let history = try XCTUnwrap(payload["thread"] as? [[String: String]])
        XCTAssertEqual(history, [["question": "Earlier question", "answer": "Earlier answer."]])
        XCTAssertTrue(log.messages.contains("[direct] Direct answer started"))
        XCTAssertTrue(log.messages.contains { $0.hasPrefix("[direct] Direct answer completed in ") })
        XCTAssertFalse(log.messages.contains { $0.hasPrefix("[direct] Answer ") })
    }

    func testDirectAnswerFallbackReplacesPartialProseBeforeTheNextProviderWrites() async throws {
        let transport = StubTransport { call in
            guard call.kind == .stream else { return .unrouted }
            if call.body?["model"] as? String == "test-model" {
                return .events([["choices": [["delta": ["content": "Discarded fragment"]]]]])
            }
            return .stream(["Replacement answer"])
        }
        var captured = environment(pageReading: .off)
        captured.settings.modelProfiles.append(ModelProfile.new(
            name: "Backup", endpoint: "https://backup.test/v1", model: "backup-model"))
        let runner = ResearchRunner(environment: captured, trace: ResearchTrace(sink: SilentLog()),
                                    transport: transport, attachmentBytes: { _ in nil })
        var snapshots: [ResearchTurn] = []
        let finished = await runner.run(ResearchTurn(question: "Question"), mode: .direct, history: []) {
            snapshots.append($0)
        }

        XCTAssertEqual(finished.stage, .complete)
        XCTAssertEqual(finished.answer, "Replacement answer")
        XCTAssertEqual(finished.model, "backup-model")
        XCTAssertEqual(finished.notices, [.modelFellBack])
        XCTAssertEqual(transport.calls.compactMap { $0.body?["model"] as? String },
                       ["test-model", "backup-model"])
        XCTAssertEqual(transport.calls.first?.userContent, transport.calls.last?.userContent)
        let partial = try XCTUnwrap(snapshots.firstIndex { $0.answer == "Discarded fragment" })
        let replacement = try XCTUnwrap(snapshots.firstIndex { $0.answer == "Replacement answer" })
        XCTAssertLessThan(partial, replacement)
        XCTAssertTrue(snapshots[(partial + 1)..<replacement].contains { $0.answer.isEmpty },
                      "The dead provider's prose must disappear before its replacement arrives")
    }

    func testDirectAnswerRetainsIncompleteProseAndItsCitationWarnings() async {
        let transport = StubTransport { call in
            call.kind == .stream
                ? .events([["choices": [["delta": ["content": "Partial [9] https://invented.example/"]]]]])
                : .unrouted
        }
        let finished = await run("Question", mode: .direct, transport: transport)

        XCTAssertEqual(finished.stage, .failed)
        XCTAssertEqual(finished.failure, ResearchError.streamInterrupted.message)
        XCTAssertEqual(finished.answer, "Partial [9] https://invented.example/")
        XCTAssertEqual(finished.notices, [.invalidCitation, .literalURL])
        XCTAssertEqual(transport.calls.count, 1)
    }

    // MARK: A whole turn

    func testAResearchTurnRunsItsStagesInOrder() async throws {
        let transport = StubTransport { call in
            switch call.kind {
            case .json where call.url.absoluteString.hasPrefix(Self.modelURL):
                switch Self.stage(of: call) {
                case .plan: return .completion(json: Self.plan("stellar parallax"))
                case .assess: return .completion(json: Self.assessment)
                default: return .unrouted
                }
            case .json where call.url.path == "/search":
                return .json(Self.searxng([(url: "https://a.example/one", title: "One"),
                                           (url: "https://b.example/two", title: "Two")]))
            case .fetch:
                return .html("<p>The page text for \(call.url.path).</p>")
            case .stream:
                return .stream(["Parallax is measured in arcseconds [1]. ",
                                "A second source agrees [2]."])
            default:
                return .unrouted
            }
        }

        let log = RecordingLog()
        let turn = await run("How is stellar parallax measured?", transport: transport, logSink: log)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.reading, "The question asks about a documented fact.")
        XCTAssertEqual(turn.searches.count, 1)
        XCTAssertEqual(turn.sources.map(\.number), [1, 2])
        XCTAssertEqual(turn.sources.map(\.url), ["https://a.example/one", "https://b.example/two"])
        XCTAssertEqual(turn.pagesAttempted, 2)
        XCTAssertEqual(turn.pagesRead, 2)
        XCTAssertTrue(turn.sources.allSatisfy(\.wasRead))
        XCTAssertEqual(turn.answer,
                       "Parallax is measured in arcseconds [1]. A second source agrees [2].")
        XCTAssertEqual(turn.findings.count, 1)
        XCTAssertEqual(turn.limitations, "Only one page was consulted.")
        XCTAssertEqual(turn.followups, ["What does the other side say?"])
        XCTAssertTrue(turn.notices.isEmpty, "unexpected notices: \(turn.notices)")
        XCTAssertTrue(log.messages.contains { $0.contains("] Answer started") })
        XCTAssertTrue(log.messages.contains { $0.contains("] Answer completed in ") })

        // The order the stages actually ran in. The two page reads are concurrent — one
        // task group, deliberately, because they are unrelated hosts — so they are
        // asserted as a set between the search and the answer.
        let calls = transport.calls
        guard calls.count == 6 else {
            return XCTFail("expected six requests, got \(transport.trail)")
        }
        XCTAssertEqual(Self.stage(of: calls[0]), .plan)
        XCTAssertEqual(calls[1].url.path, "/search")
        XCTAssertEqual(Set(calls[2...3].map { $0.url.absoluteString }),
                       ["https://a.example/one", "https://b.example/two"])
        XCTAssertTrue(calls[2...3].allSatisfy { $0.kind == .fetch })
        XCTAssertEqual(Self.stage(of: calls[4]), .answer)
        XCTAssertEqual(calls[4].kind, .stream)
        XCTAssertEqual(Self.stage(of: calls[5]), .assess)
    }

    /// Two citations to one website are not two independent witnesses. The cue is a
    /// property of the evidence, so it is derived from the sources the answer cited
    /// and says nothing about whether the answer itself is true.
    ///
    /// Fixture note: `/search` is stubbed with two same-domain results. When the
    /// harvester's diversity cap makes that unlikely in a live run, the badge's
    /// common trigger is a mono-domain cited subset of a diverse harvest — covered
    /// at the model level in `ResearchModelTests`.
    func testAnAnswerCitingOneDomainIsBadged() async throws {
        let transport = StubTransport { call in
            switch call.kind {
            case .json where call.url.absoluteString.hasPrefix(Self.modelURL):
                switch Self.stage(of: call) {
                case .plan: return .completion(json: Self.plan("a documented fact"))
                case .assess: return .completion(json: Self.assessment)
                default: return .unrouted
                }
            case .json where call.url.path == "/search":
                return .json(Self.searxng([(url: "https://one.example/a", title: "A"),
                                           (url: "https://one.example/b", title: "B")]))
            case .fetch:
                return .html("<p>Page text.</p>")
            case .stream:
                return .stream(["Both sources agree [1, 2]."])
            default:
                return .unrouted
            }
        }

        let turn = await run("What is the fact?", transport: transport)
        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertTrue(turn.notices.contains(.singleDomain), "notices: \(turn.notices)")
    }

    /// The same answer over two domains is not a monoculture, and the cue must not
    /// fire on a normal, varied evidence set.
    func testAnAnswerCitingTwoDomainsIsNotBadged() async throws {
        let transport = StubTransport { call in
            switch call.kind {
            case .json where call.url.absoluteString.hasPrefix(Self.modelURL):
                switch Self.stage(of: call) {
                case .plan: return .completion(json: Self.plan("a documented fact"))
                case .assess: return .completion(json: Self.assessment)
                default: return .unrouted
                }
            case .json where call.url.path == "/search":
                return .json(Self.searxng([(url: "https://a.example/one", title: "One"),
                                           (url: "https://b.example/two", title: "Two")]))
            case .fetch:
                return .html("<p>Page text.</p>")
            case .stream:
                return .stream(["Both sources agree [1, 2]."])
            default:
                return .unrouted
            }
        }

        let turn = await run("What is the fact?", transport: transport)
        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertFalse(turn.notices.contains(.singleDomain), "notices: \(turn.notices)")
    }

    /// The cue describes the answer on screen, so an accepted revision moves it.
    func testTheSingleSiteCueFollowsAnAcceptedRevision() async throws {
        for (draft, revision, badged) in [("Degrees [1, 2].", "Arcseconds [1, 3].", false),
                                          ("Degrees [1, 3].", "Arcseconds [1, 2].", true)] {
            let transport = StubTransport { call in
                switch call.kind {
                case .json where call.url.absoluteString.hasPrefix(Self.modelURL):
                    switch Self.stage(of: call) {
                    case .plan: return .completion(json: Self.plan("parallax"))
                    case .assess: return .completion(json: Self.assessment(verdict: "mixed"))
                    default: return .unrouted
                    }
                case .json where call.url.path == "/search":
                    return .json(Self.searxng([(url: "https://one.example/a", title: "A"),
                                               (url: "https://one.example/b", title: "B"),
                                               (url: "https://two.example/c", title: "C")]))
                case .fetch:
                    return .html("<p>Page.</p>")
                case .stream:
                    switch Self.stage(of: call) {
                    case .answer: return .stream([draft])
                    case .revise: return .stream([revision])
                    default: return .unrouted
                    }
                default:
                    return .unrouted
                }
            }

            let turn = await run("Parallax unit?", transport: transport)
            XCTAssertEqual(turn.answer, revision, "the revision must be adopted")
            XCTAssertEqual(turn.notices.contains(.singleDomain), badged, revision)
        }
    }

    func testLinkedAssessmentTextIsDiscardedBeforeTheTurnPublishesIt() async throws {
        let linked: [String: Any] = [
            "claim": "A linked claim at example.com",
            "verdict": "supported",
            "reasoning": "See [proof](/proof).",
            "sources": [1],
        ]
        let clean: [String: Any] = [
            "claim": "Parallax is measured in arcseconds.",
            "verdict": "supported",
            "reasoning": "The numbered evidence says so.",
            "sources": [1],
        ]
        let assessment: [String: Any] = [
            "findings": [linked, clean],
            "limitations": "More at //example.org/limits.",
            "followups": ["example.net/next?", "Which instruments are used?"],
        ]
        let transport = StubTransport { call in
            switch call.kind {
            case .json where call.url.absoluteString.hasPrefix(Self.modelURL):
                switch Self.stage(of: call) {
                case .plan: return .completion(json: Self.plan("stellar parallax"))
                case .assess: return .completion(json: assessment)
                default: return .unrouted
                }
            case .json where call.url.path == "/search":
                return .json(Self.searxng([(url: "https://a.example/one", title: "One")]))
            case .stream:
                return .stream(["Parallax is measured in arcseconds [1]."])
            default:
                return .unrouted
            }
        }

        let turn = await run("How is stellar parallax measured?",
                             pageReading: .off, transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.findings.map(\.claim), ["Parallax is measured in arcseconds."])
        XCTAssertEqual(turn.limitations, "")
        XCTAssertEqual(turn.followups, ["Which instruments are used?"])
        XCTAssertTrue(turn.notices.contains(.assessmentLinkDropped), "\(turn.notices)")
    }

    // MARK: Context budget

    /// Four text files at the per-file cap are ~96 KB of JSON, and the evidence behind
    /// them adds more: the answer call was over the context ceiling and the turn died
    /// with "context too large" after all the searches. The payload cap and the
    /// reserved answer room are what keep this turn alive.
    func testFourLargeAttachmentsCompleteAndEveryCallFitsTheContext() async throws {
        let transport = StubTransport { call in
            switch call.kind {
            case .json where call.url.absoluteString.hasPrefix(Self.modelURL):
                switch Self.stage(of: call) {
                case .plan: return .completion(json: Self.plan("the logs"))
                case .assess: return .completion(json: Self.assessment)
                default: return .unrouted
                }
            case .json where call.url.path == "/search":
                return .json(Self.searxng((1...6).map {
                    (url: "https://a.example/\($0)", title: "Log \($0)")
                }))
            case .fetch:
                return .html("<p>" + String(repeating: "page text ", count: 1_200) + "</p>")
            case .stream:
                return .stream(["The logs show a timeout [1]."])
            default:
                return .unrouted
            }
        }

        var attachments: [Attachment] = []
        var bytes: [UUID: Data] = [:]
        for index in 1...4 {
            let data = Data(String(repeating: "attachment text ", count: 1_600).utf8)
            guard case .success(let pending) = PendingAttachment.make(from: data, name: "log\(index).txt")
            else { return XCTFail("the fixture attachment was refused") }
            attachments.append(pending.attachment)
            bytes[pending.id] = pending.data
        }

        let turn = await run("What do these logs say?", mode: .research,
                             transport: transport, attachments: attachments,
                             attachmentBytes: { bytes[$0.id] })

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertTrue(turn.notices.contains(.attachmentTrimmed),
                      "the files were cut to fit, which the reader is owed: \(turn.notices)")
        let chatCalls = transport.calls.filter {
            $0.url.absoluteString.hasPrefix(Self.modelURL)
        }
        XCTAssertFalse(chatCalls.isEmpty)
        for call in chatCalls {
            let content = try XCTUnwrap(call.userContent)
            // UTF-8 bytes, the unit the ceiling is counted in: a Character count can
            // sit under a byte budget while the serialized payload is over it.
            XCTAssertLessThanOrEqual(content.utf8.count, ResearchContext.maxCharacters,
                                     "\(call.url) is over the context ceiling")
        }
    }

    /// An attachment payload already inside the budget is not touched, and its
    /// truncation never reaches a name or a sent marker.
    func testASmallAttachmentSetIsNotTrimmed() async throws {
        let transport = StubTransport { call in
            call.kind == .stream ? .stream(["The log shows a timeout."]) : .unrouted
        }
        let data = Data("a short log".utf8)
        guard case .success(let pending) = PendingAttachment.make(from: data, name: "log.txt")
        else { return XCTFail("the fixture attachment was refused") }

        let turn = await run("What failed?", mode: .direct, transport: transport,
                             attachments: [pending.attachment],
                             attachmentBytes: { _ in data })

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertFalse(turn.notices.contains(.attachmentTrimmed), "\(turn.notices)")
        let content = try XCTUnwrap(transport.calls.first?.userContent)
        XCTAssertTrue(content.contains("a short log"), content)
    }

    // MARK: Kagi

    /// The one search backend that is a program rather than a server, run end to end.
    ///
    /// Worth a whole-turn test rather than only a unit one because the interesting claims
    /// are about the *seam*: that the planner's query reaches an argument vector rather
    /// than a URL, that no search request goes out over HTTP at all, and that the rest of
    /// the pipeline — numbering, page reading, citation — cannot tell the difference.
    func testAKagiTurnSearchesByRunningTheCommand() async throws {
        let transport = StubTransport { call in
            switch call.kind {
            case .json where call.url.absoluteString.hasPrefix(Self.modelURL):
                switch Self.stage(of: call) {
                case .plan: return .completion(json: Self.plan("stellar parallax"))
                case .assess: return .completion(json: Self.assessment)
                default: return .unrouted
                }
            case .fetch:
                return .html("<p>The page text for \(call.url.path).</p>")
            case .stream:
                return .stream(["Parallax is measured in arcseconds [1]."])
            default:
                return .unrouted
            }
        }
        let commands = StubCommandRunner { call in
            guard call.arguments.first == "search" else { return .unrouted }
            return .kagiResults([(url: "https://a.example/one", title: "One")])
        }

        let turn = await run("How is stellar parallax measured?",
                             searchKind: .kagiCLI, searchEndpoint: "kagi",
                             transport: transport, commandRunner: commands)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.sources.map(\.url), ["https://a.example/one"])
        XCTAssertEqual(turn.sources.map(\.number), [1])
        XCTAssertTrue(turn.sources.allSatisfy(\.wasRead), "the page behind a Kagi hit was not read")
        XCTAssertEqual(turn.answer, "Parallax is measured in arcseconds [1].")

        // The command was found by the name the settings hold, and run once with the
        // planner's query as a positional argument after the separator.
        XCTAssertEqual(commands.resolved, ["kagi"])
        XCTAssertEqual(commands.calls.map(\.arguments),
                       [["search", "--format", "json", "--", "stellar parallax"]])
        // The key never travels in the vector, where `ps` would show it, and nothing this
        // process holds travels in the environment either.
        let environment = try XCTUnwrap(commands.calls.first?.environment)
        XCTAssertTrue(Set(environment.keys).isSubset(of: Set(KagiCLIClient.passedThrough)),
                      "unexpected subprocess environment: \(environment.keys)")
        // And nothing went looking for a search server: the only requests are the model's
        // three stages and the page fetch.
        XCTAssertEqual(transport.trail.filter { $0.contains("/search") }, [])
        XCTAssertEqual(transport.calls.count, 4, transport.trail.description)
    }

    /// A tool that is not installed is a configuration problem, and it is reported before
    /// the turn's first billable call rather than as a search that failed a minute in.
    func testAMissingKagiToolFailsTheTurnBeforeTheModelIsAsked() async throws {
        let transport = StubTransport { _ in .unrouted }
        let commands = StubCommandRunner(executable: nil) { _ in .unrouted }

        let turn = await run("How is stellar parallax measured?",
                             searchKind: .kagiCLI, searchEndpoint: "kagi",
                             transport: transport, commandRunner: commands)

        XCTAssertEqual(turn.stage, .failed)
        XCTAssertTrue(transport.calls.isEmpty,
                      "the model was asked to plan a turn that could not search: "
                      + transport.trail.description)
        XCTAssertTrue(commands.calls.isEmpty)
        // Pins *why* it failed. Without this the test passes for any pre-flight failure
        // at all, including one that has nothing to do with the tool being missing.
        XCTAssertEqual(commands.resolved, ["kagi"])
    }

    /// The other failure, and the one that costs money: the tool is installed, the
    /// planner has been paid for, and the search itself fails. The turn fails rather than
    /// answering from nothing, and the reason survives to the turn where the user reads
    /// it — a rate limit named as one beats "research failed".
    func testAKagiCommandThatFailsAfterPlanningFailsTheTurn() async throws {
        let transport = StubTransport { call in
            switch call.kind {
            case .json where call.url.absoluteString.hasPrefix(Self.modelURL):
                switch Self.stage(of: call) {
                case .plan: return .completion(json: Self.plan("stellar parallax"))
                case .assess: return .completion(json: Self.assessment)
                default: return .unrouted
                }
            case .stream:
                return .stream(["An answer that should never be written."])
            default:
                return .unrouted
            }
        }
        let commands = StubCommandRunner { _ in
            .output(status: 1, text: "kagi: rate limited")
        }

        let turn = await run("How is stellar parallax measured?",
                             searchKind: .kagiCLI, searchEndpoint: "kagi",
                             transport: transport, commandRunner: commands)

        XCTAssertEqual(turn.stage, .failed)
        let failure = try XCTUnwrap(turn.failure)
        XCTAssertTrue(failure.contains("exited with status 1"), failure)
        // And the tool's own words are not what the user is shown.
        XCTAssertFalse(failure.contains("rate limited"), failure)
    }

    // MARK: Address space

    /// A search result is a URL nobody in this conversation typed, so it does not get to
    /// point the reader at the user's own network. The source stays — it is still a
    /// result, and it keeps its snippet like any page that could not be read — but the
    /// request is never made, which is the difference between a page Vervellum declined
    /// to read and a probe of a home router whose response text goes to the model
    /// provider as evidence.
    func testASearchResultOnAPrivateAddressIsNeverFetched() async throws {
        let transport = StubTransport { call in
            switch call.kind {
            case .json where call.url.absoluteString.hasPrefix(Self.modelURL):
                switch Self.stage(of: call) {
                case .plan: return .completion(json: Self.plan("router admin page"))
                case .assess: return .completion(json: Self.assessment)
                default: return .unrouted
                }
            case .json where call.url.path == "/search":
                return .json(Self.searxng([(url: "https://a.example/one", title: "One"),
                                           (url: "http://192.168.1.1/admin", title: "Router")]))
            case .fetch:
                return .html("<p>The page text for \(call.url.path).</p>")
            case .stream:
                return .stream(["The public page says so [1]."])
            default:
                return .unrouted
            }
        }

        let turn = await run("What does my router's admin page say?", transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.sources.map(\.url),
                       ["https://a.example/one", "http://192.168.1.1/admin"],
                       "the result should still be a source, just an unread one")
        XCTAssertEqual(turn.pagesAttempted, 1)
        XCTAssertEqual(turn.pagesRead, 1)
        XCTAssertEqual(turn.sources.map(\.wasRead), [true, false])
        // "Keeps its snippet" is the promise above, so it is asserted rather than
        // assumed: an unread source that arrived with nothing would be a result the
        // answer cannot use at all, which is a different outcome from not reading it.
        XCTAssertEqual(turn.sources.last?.title, "Router")
        XCTAssertFalse(turn.sources.last?.snippet.isEmpty ?? true)
        XCTAssertEqual(transport.calls.filter { $0.kind == .fetch }.map { $0.url.absoluteString },
                       ["https://a.example/one"],
                       "only the public page may be fetched, and a private address never "
                       + "requested at all")
    }

    /// And the turn where the filter takes everything: a search that returned only
    /// addresses Vervellum will not fetch. Refusing earlier than the reader must not
    /// also mean explaining less — before the filter existed these pages were fetched,
    /// came back empty and raised the notice, so a turn that now refuses them without a
    /// word would be the one turn where reading visibly did nothing and nothing said so.
    func testATurnWhoseResultsAreAllPrivateSaysNoPageWasRead() async throws {
        let transport = StubTransport { call in
            switch call.kind {
            case .json where call.url.absoluteString.hasPrefix(Self.modelURL):
                switch Self.stage(of: call) {
                case .plan: return .completion(json: Self.plan("router admin page"))
                case .assess: return .completion(json: Self.assessment)
                default: return .unrouted
                }
            case .json where call.url.path == "/search":
                return .json(Self.searxng([(url: "http://192.168.1.1/admin", title: "Router")]))
            case .stream:
                return .stream(["The snippet is all there is [1]."])
            default:
                return .unrouted
            }
        }

        let turn = await run("What does my router's admin page say?", transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertTrue(turn.notices.contains(.noPagesRead), "notices: \(turn.notices)")
        // The other half of the same contract: a refused result is still a source, kept
        // with its snippet, exactly as it is on the turn where only some were refused.
        // Dropping them here would leave the answer's `[1]` pointing at nothing.
        XCTAssertEqual(turn.sources.map(\.url), ["http://192.168.1.1/admin"])
        XCTAssertFalse(turn.sources.first?.snippet.isEmpty ?? true)
        XCTAssertEqual(turn.pagesAttempted, 0)
        XCTAssertEqual(turn.pagesRead, 0)
        XCTAssertTrue(transport.calls.allSatisfy { $0.kind != .fetch },
                      "nothing may be fetched: \(transport.trail)")
    }

    // MARK: Attachments

    private static let image = Attachment(kind: .image, name: "shot.png",
                                          mediaType: "image/png", byteCount: 4)

    /// A `/direct` turn with an image, on a provider configured to be shown one: the
    /// picture reaches the request as an inline data URL beside the question's text.
    func testAnAttachedImageIsSentToAProviderThatTakesOne() async throws {
        let transport = StubTransport { call in
            call.kind == .stream ? .stream(["It is a screenshot of a stack trace."]) : .unrouted
        }

        let turn = await run("What is this?", mode: .direct, transport: transport,
                             sendsImages: true, attachments: [Self.image],
                             attachmentBytes: { _ in Data([0x89, 0x50, 0x4E, 0x47]) })

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertFalse(turn.notices.contains(.imagesNotSent))

        let body = try XCTUnwrap(transport.calls.first?.body)
        let messages = try XCTUnwrap(body["messages"] as? [[String: Any]])
        let parts = try XCTUnwrap(messages.last?["content"] as? [[String: Any]])
        // Exactly two: the question and the picture. Endpoint-only checks would let a
        // duplicated text part or a stray empty one through, and a provider charges for
        // every part.
        XCTAssertEqual(parts.count, 2, "unexpected parts: \(parts)")
        XCTAssertEqual(parts.first?["type"] as? String, "text")
        // The question itself, not just a text part: an image that arrived in place of
        // the words would be the most visible bug this feature could have.
        let text = try XCTUnwrap(parts.first?["text"] as? String)
        XCTAssertTrue(text.contains("What is this?"), text)
        // And the picture's *name*, which was the asymmetry worth closing: a withheld
        // image was announced by name while a delivered one arrived as anonymous
        // pixels. A question is written about files the way the user sees them, and a
        // model handed four pictures in order with no names can resolve none of them.
        XCTAssertTrue(text.contains("shot.png"), text)
        XCTAssertTrue(text.contains("\"sent\""), text)
        // Never both. `sent` and `unavailable` are opposite answers about one file, and
        // the withheld payload replaces the first with the second rather than adding to
        // it — see the merges in `ResearchRunner`.
        XCTAssertFalse(text.contains("unavailable"), text)
        // The part's `type` as well as its payload: a part carrying the right data URL
        // under a missing or misspelled type passes every other assertion here and is
        // refused by the provider, which is a failure that arrives in production rather
        // than in this suite.
        XCTAssertEqual(parts.last?["type"] as? String, "image_url")
        XCTAssertEqual((parts.last?["image_url"] as? [String: Any])?["url"] as? String,
                       "data:image/png;base64,iVBORw==")
    }

    /// The same turn on a provider nobody said has eyes. The question still gets an
    /// answer — a request carrying an image part would have been rejected outright — and
    /// the turn says the picture was left out, because an answer that ignores it with
    /// nothing explaining why reads as a model that looked and did not understand.
    func testAnImageIsWithheldFromAProviderThatCannotSeeAndTheTurnSaysSo() async throws {
        let transport = StubTransport { call in
            call.kind == .stream ? .stream(["I cannot see the attachment."]) : .unrouted
        }

        let turn = await run("What is this?", mode: .direct, transport: transport,
                             sendsImages: false, attachments: [Self.image],
                             attachmentBytes: { _ in Data([0x89, 0x50, 0x4E, 0x47]) })

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertTrue(turn.notices.contains(.imagesNotSent), "notices: \(turn.notices)")

        // And the request is the shape it was before this feature existed.
        let body = try XCTUnwrap(transport.calls.first?.body)
        let messages = try XCTUnwrap(body["messages"] as? [[String: Any]])
        XCTAssertNotNil(messages.last?["content"] as? String,
                        "an image-less request must still send a plain string")
        // The whole request, not only the last message: an image part placed anywhere
        // else — the system message, an extra message appended later — is the placement
        // failure the client-level test scans for, and the comment above claims the
        // shape of the request rather than the shape of one message in it.
        let whole = String(decoding: try JSONSerialization.data(withJSONObject: body),
                           as: UTF8.self)
        XCTAssertFalse(whole.contains("image_url"),
                       "an image reached a provider that cannot see")
        // Named, and named once. The picture is announced as unavailable so the model
        // can say what it could not see — and *only* as unavailable, because the sent
        // marker it would otherwise carry is the opposite answer about the same file.
        //
        // Asked of the user content rather than of `whole`: the system prompt explains
        // both markers by name, so a whole-body search finds the words in the
        // instructions and proves nothing about the payload.
        let content = try XCTUnwrap(messages.last?["content"] as? String)
        XCTAssertTrue(content.contains("shot.png"), content)
        XCTAssertTrue(content.contains("unavailable"), content)
        XCTAssertFalse(content.contains("\"sent\""), content)
    }

    /// A provider that rejects the picture still answers.
    ///
    /// This is what makes sending images by default safe: a text-only endpoint that
    /// answers 400 to a request carrying an `image_url` part is not a failed turn, it is
    /// a request to be retried without the picture. The turn then says the image was
    /// left out, exactly as it does when a provider is explicitly configured not to see
    /// one — because from the reader's side the two are the same fact.
    func testAProviderThatRejectsTheImageIsRetriedWithoutIt() async throws {
        let transport = StubTransport { call in
            guard call.kind == .stream else { return .unrouted }
            // The way a text-only endpoint refuses one: HTTP 400 for the whole request,
            // before any content, which is why the retry is free of duplicated prose.
            let messages = call.body?["messages"] as? [[String: Any]]
            let parts = messages?.last?["content"] as? [[String: Any]]
            let carriesImage = parts?.contains { $0["type"] as? String == "image_url" } ?? false
            return carriesImage ? .failure(ResearchError.badRequest)
                                 : .stream(["It is a screenshot of a stack trace."])
        }

        let turn = await run("What is this?", mode: .direct, transport: transport,
                             sendsImages: true, attachments: [Self.image],
                             attachmentBytes: { _ in Data([0x89, 0x50, 0x4E, 0x47]) })

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.answer, "It is a screenshot of a stack trace.")
        XCTAssertTrue(turn.notices.contains(.imagesNotSent), "notices: \(turn.notices)")

        // The request that answered is the one with no picture, and it keeps the plain
        // string shape — the fallback must not leave a dangling empty parts array.
        let answered = try XCTUnwrap(transport.calls.last)
        let messages = try XCTUnwrap(answered.body?["messages"] as? [[String: Any]])
        XCTAssertNotNil(messages.last?["content"] as? String,
                        "the retried request must not still carry parts")
        let whole = String(decoding: try JSONSerialization.data(withJSONObject: answered.body ?? [:]),
                           as: UTF8.self)
        XCTAssertFalse(whole.contains("image_url"), "the retry still carried the picture")
        // And the retry's *payload* says the picture was withheld. Sending the same
        // payload without the image part would tell the model an image accompanies a
        // message that carries none — the setup for a confidently invented answer.
        let content = try XCTUnwrap(answered.userContent)
        XCTAssertTrue(content.contains("unavailable"), content)
        XCTAssertFalse(content.contains("\"sent\""), content)
    }

    /// An attached text file is inlined into the payload, so a model with no eyes at all
    /// can still read it — and the provider's image flag has nothing to do with it.
    func testAnAttachedTextFileIsInlinedForAnyProvider() async throws {
        let transport = StubTransport { call in
            call.kind == .stream ? .stream(["The log shows a timeout."]) : .unrouted
        }
        let note = Attachment(kind: .text, name: "log.txt", mediaType: "text/plain", byteCount: 12)

        let turn = await run("What failed?", mode: .direct, transport: transport,
                             sendsImages: false, attachments: [note],
                             attachmentBytes: { _ in Data("read timeout".utf8) })

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertFalse(turn.notices.contains(.imagesNotSent), "a text file is not an image")
        let content = try XCTUnwrap(transport.calls.first?.userContent)
        XCTAssertTrue(content.contains("read timeout"), content)
        XCTAssertTrue(content.contains("log.txt"), content)
    }

    /// Bytes that are gone — a library copied without its attachments folder — are not a
    /// failed turn. The question is still a question.
    func testAnAttachmentWhoseBytesAreGoneDoesNotFailTheTurn() async throws {
        let transport = StubTransport { call in
            call.kind == .stream ? .stream(["Answering from the words alone."]) : .unrouted
        }

        let turn = await run("What is this?", mode: .direct, transport: transport,
                             sendsImages: true, attachments: [Self.image],
                             attachmentBytes: { _ in nil })

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        // And it is said out loud. An answer that ignores the picture with nothing
        // explaining why is the thing the notices exist to prevent — the bytes being
        // gone is a different reason from the provider having no eyes, so it is a
        // different notice.
        XCTAssertTrue(turn.notices.contains(.attachmentMissing), "notices: \(turn.notices)")
        XCTAssertFalse(turn.notices.contains(.imagesNotSent),
                       "no setting would have made this one arrive")
        let body = try XCTUnwrap(transport.calls.first?.body)
        let messages = try XCTUnwrap(body["messages"] as? [[String: Any]])
        XCTAssertNotNil(messages.last?["content"] as? String)
        // And the model is told which file it is not seeing, so it can say so instead of
        // answering as though nothing had been attached.
        let content = try XCTUnwrap(transport.calls.first?.userContent)
        XCTAssertTrue(content.contains("shot.png"), content)
        XCTAssertTrue(content.contains("unavailable"), content)
    }

    /// Zero bytes are no more readable than bytes that are gone, and an empty `data:`
    /// URL is a thing no provider can use. `Attachment.make` refuses an empty file, so
    /// this is storage that was truncated rather than anything a user chose.
    func testAnEmptyAttachmentIsReportedAsMissing() async throws {
        let transport = StubTransport { call in
            call.kind == .stream ? .stream(["Answering from the words alone."]) : .unrouted
        }

        let turn = await run("What is this?", mode: .direct, transport: transport,
                             sendsImages: true, attachments: [Self.image],
                             attachmentBytes: { _ in Data() })

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertTrue(turn.notices.contains(.attachmentMissing), "notices: \(turn.notices)")
        // And not `.imagesNotSent`, which `sendsImages: true` here makes the point of:
        // the picture is absent because its bytes are unreadable, not because a setting
        // withheld it — and that notice tells the reader to go and flip the setting.
        XCTAssertFalse(turn.notices.contains(.imagesNotSent),
                       "no setting would have made this one arrive")
        let body = try XCTUnwrap(transport.calls.first?.body)
        let messages = try XCTUnwrap(body["messages"] as? [[String: Any]])
        XCTAssertNotNil(messages.last?["content"] as? String,
                        "an empty image must not become an empty image part")
    }

    /// A picture and a log on the same question. The image rides only because this
    /// provider has eyes; the log would have been inlined either way, and both reach the
    /// same request.
    func testAnImageAndATextFileTravelTogether() async throws {
        let transport = StubTransport { call in
            call.kind == .stream ? .stream(["The trace shows a timeout."]) : .unrouted
        }
        let log = Attachment(kind: .text, name: "log.txt", mediaType: "text/plain", byteCount: 12)

        let turn = await run("What failed?", mode: .direct, transport: transport,
                             sendsImages: true, attachments: [Self.image, log],
                             attachmentBytes: { attachment in
                                 attachment.kind == .image
                                     ? Data([0x89, 0x50, 0x4E, 0x47])
                                     : Data("read timeout".utf8)
                             })

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertFalse(turn.notices.contains(.attachmentMissing), "notices: \(turn.notices)")
        XCTAssertFalse(turn.notices.contains(.imagesNotSent), "notices: \(turn.notices)")
        let call = try XCTUnwrap(transport.calls.first)
        let messages = try XCTUnwrap(call.body?["messages"] as? [[String: Any]])
        let parts = try XCTUnwrap(messages.last?["content"] as? [[String: Any]])
        XCTAssertEqual(parts.count, 2, "unexpected parts: \(parts)")
        // The text file rides inside the question payload, which is the text part.
        let text = try XCTUnwrap(parts.first?["text"] as? String)
        XCTAssertTrue(text.contains("What failed?"), text)
        XCTAssertTrue(text.contains("read timeout"), text)
        XCTAssertTrue(text.contains("log.txt"), text)
        // The part's `type` as well as its payload: a part carrying the right data URL
        // under a missing or misspelled type passes every other assertion here and is
        // refused by the provider, which is a failure that arrives in production rather
        // than in this suite.
        XCTAssertEqual(parts.last?["type"] as? String, "image_url")
        XCTAssertEqual((parts.last?["image_url"] as? [String: Any])?["url"] as? String,
                       "data:image/png;base64,iVBORw==")
    }

    // MARK: Links in the question

    func testAQuestionsLinksAreReadBeforeThePlannerIsAsked() async throws {
        let transport = StubTransport { call in
            switch call.kind {
            case .fetch where call.url.absoluteString == "https://linked.example/paper":
                return .html("<p>The paper reports a 12 percent improvement.</p>")
            case .fetch:
                return .html("<p>A page a search turned up.</p>")
            case .json where call.url.path == "/search":
                return .json(Self.searxng([(url: "https://other.example/review", title: "A review")]))
            case .json:
                switch Self.stage(of: call) {
                case .plan: return .completion(json: Self.plan("independent review of the paper"))
                case .assess: return .completion(json: Self.assessment)
                default: return .unrouted
                }
            case .stream:
                return .stream(["The paper claims 12 percent [1], and a review agrees [2]."])
            }
        }

        let turn = await run("Is https://linked.example/paper sound?", transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")

        // The claim this feature rests on: the page is read *before* the plan exists, so
        // the plan can be written against what it says rather than against its address.
        let calls = transport.calls
        XCTAssertEqual(calls.first?.kind, .fetch)
        XCTAssertEqual(calls.first?.url.absoluteString, "https://linked.example/paper")
        let firstPlan = try XCTUnwrap(calls.firstIndex { Self.stage(of: $0) == .plan })
        XCTAssertEqual(firstPlan, 1, "the planner must be asked after the link has been read")

        // And that the planner was actually shown it.
        let planPayload = try XCTUnwrap(calls[firstPlan].userContent)
        XCTAssertTrue(planPayload.contains("linked_pages"), planPayload)
        XCTAssertTrue(planPayload.contains("12 percent improvement"), planPayload)

        // The linked page is the turn's first numbered source, ahead of what the search
        // found, and it is marked as read rather than as a search summary.
        XCTAssertEqual(turn.sources.map(\.url),
                       ["https://linked.example/paper", "https://other.example/review"])
        XCTAssertEqual(turn.sources.map(\.number), [1, 2])
        XCTAssertEqual(turn.sources.first?.wasRead, true)
        XCTAssertTrue(turn.notices.isEmpty, "unexpected notices: \(turn.notices)")
    }

    func testASearchHitForALinkedPageIsNotNumberedTwice() async throws {
        let transport = StubTransport { call in
            switch call.kind {
            case .fetch:
                return .html("<p>Text for \(call.url.path).</p>")
            case .json where call.url.path == "/search":
                // The search returns the very page the question linked to, plus one more.
                return .json(Self.searxng([(url: "https://linked.example/paper", title: "The paper"),
                                           (url: "https://other.example/review", title: "A review")]))
            case .json:
                switch Self.stage(of: call) {
                case .plan: return .completion(json: Self.plan("the paper"))
                case .assess: return .completion(json: Self.assessment)
                default: return .unrouted
                }
            case .stream:
                return .stream(["It holds up [1]."])
            }
        }

        let turn = await run("What about https://linked.example/paper ?", transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.sources.map(\.url),
                       ["https://linked.example/paper", "https://other.example/review"],
                       "the duplicate must be dropped, not numbered twice")
        // Contiguous from one: a gap in the numbering is an invitation to cite the
        // number that is missing.
        XCTAssertEqual(turn.sources.map(\.number), [1, 2])
        // And the page is read once, not twice. Numbering it once while fetching it
        // again would pass every assertion above while spending a second request and
        // letting source 1's text disagree with the copy the second read returned.
        XCTAssertEqual(transport.calls.filter {
            $0.kind == .fetch && $0.url.absoluteString == "https://linked.example/paper"
        }.count, 1, "the linked page is reused, not re-fetched as a search hit")
    }

    /// The dedupe compares pages, not strings. A browser hands over the fragment it was
    /// scrolled to; the search engine returns the canonical address. Byte equality calls
    /// those two sources and shows the model one document twice.
    func testASearchHitUnderAVariantAddressIsNotNumberedTwice() async throws {
        let transport = StubTransport { call in
            switch call.kind {
            case .fetch:
                return .html("<p>Text for \(call.url.path).</p>")
            case .json where call.url.path == "/search":
                return .json(Self.searxng([(url: "https://www.linked.example/paper/",
                                            title: "The paper"),
                                           (url: "https://other.example/review",
                                            title: "A review")]))
            case .json:
                switch Self.stage(of: call) {
                case .plan: return .completion(json: Self.plan("the paper"))
                case .assess: return .completion(json: Self.assessment)
                default: return .unrouted
                }
            case .stream:
                return .stream(["It holds up [1]."])
            }
        }

        let turn = await run("What about https://linked.example/paper#results ?",
                             transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.sources.map(\.url),
                       ["https://linked.example/paper#results",
                        "https://other.example/review"],
                       "a fragment, a www. and a trailing slash are not a second page")
        XCTAssertEqual(turn.sources.map(\.number), [1, 2])
        // The fold has to hold at read time as well as at numbering time. Canonicalising
        // only for the numbering would still spend a second request and let source 1's
        // text disagree with the copy that came back under the other address.
        XCTAssertEqual(transport.calls.filter {
            $0.kind == .fetch && $0.url.absoluteString == "https://www.linked.example/paper/"
        }.count, 0, "the search hit reuses the linked page's read")
    }

    func testPageReadingOffLeavesALinkUnreadAndSaysSo() async throws {
        let transport = StubTransport { call in
            switch call.kind {
            case .json where call.url.path == "/search":
                return .json(Self.searxng([(url: "https://other.example/review", title: "A review")]))
            case .json:
                switch Self.stage(of: call) {
                case .plan: return .completion(json: Self.plan("the paper"))
                case .assess: return .completion(json: Self.assessment)
                default: return .unrouted
                }
            case .stream:
                return .stream(["A review says so [1]."])
            case .fetch:
                return .unrouted  // Nothing may be fetched; an attempt fails the test loudly.
            }
        }

        let turn = await run("What about https://linked.example/paper ?",
                             pageReading: .off, transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertTrue(turn.notices.contains(.linkReadingOff), "\(turn.notices)")
        XCTAssertFalse(transport.calls.contains { $0.kind == .fetch },
                       "reading off means nothing is fetched, pasted link or not")
        XCTAssertFalse(turn.sources.contains { $0.url == "https://linked.example/paper" },
                       "an unread link must not become a numbered source")
        XCTAssertEqual(turn.pagesRead, 0)
    }

    func testALinkThatCouldNotBeReadDoesNotBecomeASource() async throws {
        let transport = StubTransport { call in
            switch call.kind {
            case .fetch where call.url.absoluteString == "https://linked.example/paper":
                return .page(status: 404, headers: [:], text: "not found")
            case .fetch:
                return .html("<p>A page a search turned up.</p>")
            case .json where call.url.path == "/search":
                return .json(Self.searxng([(url: "https://other.example/review", title: "A review")]))
            case .json:
                switch Self.stage(of: call) {
                case .plan: return .completion(json: Self.plan("the paper"))
                case .assess: return .completion(json: Self.assessment)
                default: return .unrouted
                }
            case .stream:
                return .stream(["A review says so [1]."])
            }
        }

        let turn = await run("What about https://linked.example/paper ?", transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertTrue(turn.notices.contains(.linkNotRead), "\(turn.notices)")
        // A numbered entry with no text is a citation target the model cannot use, and a
        // line claiming the answer rests on a page nobody read.
        XCTAssertFalse(turn.sources.contains { $0.url == "https://linked.example/paper" })
        XCTAssertEqual(turn.sources.map(\.url), ["https://other.example/review"])
        // And the planner is not promised a key the payload does not carry. The prompt
        // says linked pages "have already been read for you"; over a turn where every
        // read failed that is a false premise, and a model asked to plan against pages
        // that are not there will explain their absence or invent them.
        let plan = try XCTUnwrap(transport.calls.first { Self.stage(of: $0) == .plan })
        let planPayload = try XCTUnwrap(plan.userContent)
        let planPrompt = try XCTUnwrap(plan.systemPrompt)
        XCTAssertFalse(planPayload.contains("linked_pages"), planPayload)
        XCTAssertFalse(planPrompt.contains("already been read"), "the prompt promised a "
                       + "key the payload does not carry")
    }

    // MARK: Deep research

    func testDeepResearchPlansAndRunsASecondRound() async throws {
        let transport = StubTransport { call in
            switch call.kind {
            case .fetch:
                return .html("<p>Text for \(call.url.path).</p>")
            case .json where call.url.path == "/search":
                let query = URLComponents(url: call.url, resolvingAgainstBaseURL: false)?
                    .queryItems?.first { $0.name == "q" }?.value ?? ""
                return .json(Self.searxng([(url: "https://\(query.prefix(5)).example/hit",
                                            title: "Hit for \(query)")]))
            case .json:
                switch Self.stage(of: call) {
                case .plan:
                    return .completion(json: Self.plan("first", purpose: "the opening question"))
                case .deepPlan:
                    // Round two asks for the gap the first round could not have known
                    // about; round three finds nothing left and stops by returning none.
                    // Anchored on the template `stage(of:)` already keys off — "TASK:
                    // this is round <n>" — rather than on the "of" that happens to follow
                    // the number. A cosmetic rewording would otherwise hand round two the
                    // stop reply and fail two assertions away from the cause.
                    guard call.systemPrompt?.contains("this is round 2") == true else {
                        let nothingLeft: [String: Any] = ["reading": "Nothing is missing.",
                                                          "searches": [Any]()]
                        return .completion(json: nothingLeft)
                    }
                    return .completion(json: Self.plan("second", purpose: "the gap round one left"))
                case .assess:
                    return .completion(json: Self.assessment)
                default:
                    return .unrouted
                }
            case .stream:
                return .stream(["Both rounds agree [1]."])
            }
        }

        let turn = await run("What is still unsettled?", mode: .deep, transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        // Every round's searches are on the turn, not just the first plan's: the progress
        // label counts against this list.
        XCTAssertEqual(turn.searches.map(\.purpose),
                       ["the opening question", "the gap round one left"])
        XCTAssertEqual(turn.searchesCompleted, 2)

        let searches = transport.calls.filter { $0.url.path == "/search" }
        XCTAssertEqual(searches.count, 2)
        let plans = transport.calls.filter { Self.stage(of: $0) == .deepPlan }
        XCTAssertEqual(plans.count, 2, "round two plans, round three asks and is told to stop")
        // A later round can only plan against the gap if it is shown what the earlier
        // ones found. Without this the whole feature could stop forwarding the digest and
        // every assertion above would still pass.
        // Titles and snippets, which is what `digest` puts under "found" — deliberately
        // not the URLs, because this call chooses queries and cites nothing.
        let roundTwo = try XCTUnwrap(plans.first?.userContent)
        XCTAssertTrue(roundTwo.contains("Hit for first"), roundTwo)
    }

    /// A link in the question takes source number 1, so the search hit is number 2 —
    /// and the digest the follow-up planner reads must say so. Renumbering the digest
    /// locally would make any later stage that acts on a named source (a page read, say)
    /// act on the wrong one.
    func testDeepResearchDigestKeepsTheTurnsSourceNumbers() async throws {
        let transport = StubTransport { call in
            switch call.kind {
            case .fetch:
                return .html("<p>Text for \(call.url.path).</p>")
            case .json where call.url.path == "/search":
                let query = URLComponents(url: call.url, resolvingAgainstBaseURL: false)?
                    .queryItems?.first { $0.name == "q" }?.value ?? ""
                return .json(Self.searxng([(url: "https://\(query.prefix(5)).example/hit",
                                            title: "Hit for \(query)")]))
            case .json:
                switch Self.stage(of: call) {
                case .plan:
                    return .completion(json: Self.plan("first", purpose: "the opening question"))
                case .deepPlan:
                    let nothingLeft: [String: Any] = ["reading": "Nothing is missing.",
                                                      "searches": [Any]()]
                    return .completion(json: nothingLeft)
                case .assess:
                    return .completion(json: Self.assessment)
                default:
                    return .unrouted
                }
            case .stream:
                return .stream(["The link and the hit agree [1, 2]."])
            }
        }

        let turn = await run("What is still unsettled? https://example.com/report",
                             mode: .deep, transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.sources.map(\.number), [1, 2])
        XCTAssertEqual(turn.sources.first?.url, "https://example.com/report")

        let roundTwo = try XCTUnwrap(transport.calls.first {
            Self.stage(of: $0) == .deepPlan
        }?.userContent)
        // The hit is the turn's source 2 — and must be numbered 2 here, after the link.
        XCTAssertTrue(roundTwo.contains("2. Hit for first"), roundTwo)
    }

    /// A search that produced nothing usable must be visible to the next round's
    /// planner, or the round re-asks the dead query in new words and spends the budget
    /// proving the same nothing twice. Both shapes are covered: an engine that throws,
    /// and an engine that answers 200 with zero hits — treating the second as an
    /// answer is what kept barren queries out of the list. The round plans a search
    /// that answers alongside, so the engine survives and round three happens at all.
    func testDeepResearchTellsTheNextRoundWhatFailed() async throws {
        let transport = StubTransport { call in
            switch call.kind {
            case .fetch:
                return .html("<p>Text for \(call.url.path).</p>")
            case .json where call.url.path == "/search":
                let query = URLComponents(url: call.url, resolvingAgainstBaseURL: false)?
                    .queryItems?.first { $0.name == "q" }?.value ?? ""
                if query == "gap-query" { return .failure(ResearchError("search is down")) }
                if query == "barren-query" { return .json(Self.searxng([])) }
                return .json(Self.searxng([(url: "https://ok.example/\(query)",
                                            title: "Hit for \(query)")]))
            case .json:
                switch Self.stage(of: call) {
                case .plan:
                    return .completion(json: Self.plan("first", purpose: "the opening question"))
                case .deepPlan:
                    // Round two asks one search that fails, one that answers empty, and
                    // one that answers; round three must be told about the first two.
                    guard call.systemPrompt?.contains("this is round 2") == true else {
                        let nothingLeft: [String: Any] = ["reading": "Nothing is missing.",
                                                          "searches": [Any]()]
                        return .completion(json: nothingLeft)
                    }
                    return .completion(json: [
                        "reading": "One gap to close.",
                        "searches": [
                            ["purpose": "the gap", "arguments": ["q": "gap-query"]],
                            ["purpose": "the barren field", "arguments": ["q": "barren-query"]],
                            ["purpose": "the other side", "arguments": ["q": "second"]],
                        ],
                    ])
                case .assess:
                    return .completion(json: Self.assessment)
                default:
                    return .unrouted
                }
            case .stream:
                return .stream(["What the two rounds found [1]."])
            }
        }

        let turn = await run("What is still unsettled?", mode: .deep, transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        let plans = transport.calls.filter { Self.stage(of: $0) == .deepPlan }
        XCTAssertEqual(plans.count, 2, "round two plans, round three asks and is told to stop")
        let roundThree = try XCTUnwrap(plans.last?.userContent)
        // Parsed, not substring-matched: the payload is one line of JSON, and a query
        // string could legitimately appear in a digest entry or a prior round's plan.
        let roundThreePayload = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: XCTUnwrap(roundThree.data(using: .utf8)))
                as? [String: Any])
        let failed = try XCTUnwrap(roundThreePayload["failed_queries"] as? [String])
        XCTAssertTrue(failed.contains("gap-query"), "\(failed)")
        XCTAssertTrue(failed.contains("barren-query"), "\(failed)")
        // The query that answered must not be reported as failed.
        XCTAssertFalse(failed.contains("second"), "\(failed)")
    }

    /// The answer payload's searches_run must cover every round: the evidence block in
    /// front of the answer model contains later rounds' results, so a list built from
    /// the first plan alone would describe a fraction of where the evidence came from.
    func testDeepResearchAnswerIsToldAboutEveryRoundsSearches() async throws {
        let transport = StubTransport { call in
            switch call.kind {
            case .fetch:
                return .html("<p>Text for \(call.url.path).</p>")
            case .json where call.url.path == "/search":
                let query = URLComponents(url: call.url, resolvingAgainstBaseURL: false)?
                    .queryItems?.first { $0.name == "q" }?.value ?? ""
                return .json(Self.searxng([(url: "https://\(query.prefix(5)).example/hit",
                                            title: "Hit for \(query)")]))
            case .json:
                switch Self.stage(of: call) {
                case .plan:
                    return .completion(json: Self.plan("first", purpose: "the opening question"))
                case .deepPlan:
                    guard call.systemPrompt?.contains("this is round 2") == true else {
                        let nothingLeft: [String: Any] = ["reading": "Nothing is missing.",
                                                          "searches": [Any]()]
                        return .completion(json: nothingLeft)
                    }
                    return .completion(json: Self.plan("second", purpose: "the gap round one left"))
                case .assess:
                    return .completion(json: Self.assessment)
                default:
                    return .unrouted
                }
            case .stream:
                return .stream(["Both rounds agree [1]."])
            }
        }

        let turn = await run("What is still unsettled?", mode: .deep, transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        let answer = try XCTUnwrap(transport.calls.first {
            Self.stage(of: $0) == .answer
        }?.userContent)
        XCTAssertTrue(answer.contains("the opening question"), answer)
        XCTAssertTrue(answer.contains("the gap round one left"), answer)
    }

    // MARK: Search fan-out

    /// How many route calls were ever open at once. The route closure is synchronous,
    /// so a sleeping call holds its slot: a serial pipeline can never show two.
    private final class ConcurrencyProbe: @unchecked Sendable {
        private let lock = NSLock()
        private var inFlight = 0
        private(set) var maximum = 0

        func enter() {
            lock.lock()
            inFlight += 1
            maximum = max(maximum, inFlight)
            lock.unlock()
        }

        func exit() {
            lock.lock()
            inFlight -= 1
            lock.unlock()
        }
    }

    private static func threeSearchPlan(_ queries: [String]) -> [String: Any] {
        ["reading": "Three angles.",
         "searches": queries.map { ["purpose": "angle \($0)", "arguments": ["q": $0]] }]
    }

    /// Stateless backends answer every planned search at once. Three calls each
    /// sleeping 100ms overlap only if they run concurrently — a serial pipeline shows
    /// a maximum of one.
    func testSearchesFanOutAcrossQueries() async throws {
        let probe = ConcurrencyProbe()
        let transport = StubTransport { call in
            switch call.kind {
            case .fetch:
                return .html("<p>Text for \(call.url.path).</p>")
            case .json where call.url.path == "/search":
                let query = URLComponents(url: call.url, resolvingAgainstBaseURL: false)?
                    .queryItems?.first { $0.name == "q" }?.value ?? ""
                probe.enter()
                Thread.sleep(forTimeInterval: 0.1)
                probe.exit()
                return .json(Self.searxng([(url: "https://\(query).example/hit",
                                            title: "Hit for \(query)")]))
            case .json:
                switch Self.stage(of: call) {
                case .plan:
                    return .completion(json: Self.threeSearchPlan(["q1", "q2", "q3"]))
                case .assess:
                    return .completion(json: Self.assessment)
                default:
                    return .unrouted
                }
            case .stream:
                return .stream(["Found [1]."])
            }
        }

        let turn = await run("What is the answer?", transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.sources.count, 3)
        // Overlap, not full width: how many tasks the cooperative pool runs at once
        // is a property of the machine, so the assertion is that they overlap at all
        // — a serial pipeline can never show two, whatever the width. A one-core
        // runner cannot overlap anything, so it is skipped rather than lied about.
        if ProcessInfo.processInfo.activeProcessorCount > 1 {
            XCTAssertGreaterThan(probe.maximum, 1, "the searches must overlap in flight")
        }
    }

    /// Completion order is not plan order: the results are buffered and appended in
    /// (step, engine) order, because source numbering follows insertion order and a
    /// race would renumber the evidence between runs of an identical turn.
    func testSearchResultsKeepPlanOrderRegardlessOfCompletion() async throws {
        let transport = StubTransport { call in
            switch call.kind {
            case .fetch:
                return .html("<p>Text for \(call.url.path).</p>")
            case .json where call.url.path == "/search":
                let query = URLComponents(url: call.url, resolvingAgainstBaseURL: false)?
                    .queryItems?.first { $0.name == "q" }?.value ?? ""
                // The first query answers last; the numbering must not notice.
                if query == "q1" { Thread.sleep(forTimeInterval: 0.25) }
                return .json(Self.searxng([(url: "https://\(query).example/hit",
                                            title: "Hit for \(query)")]))
            case .json:
                switch Self.stage(of: call) {
                case .plan:
                    return .completion(json: Self.threeSearchPlan(["q1", "q2", "q3"]))
                case .assess:
                    return .completion(json: Self.assessment)
                default:
                    return .unrouted
                }
            case .stream:
                return .stream(["Found [1]."])
            }
        }

        let turn = await run("What is the answer?", transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.sources.map(\.url),
                       ["https://q1.example/hit", "https://q2.example/hit",
                        "https://q3.example/hit"])
    }

    /// Deep mode puts each planned search to every compatible engine, and the engines answer at
    /// the same time — the multiplier is the point of a second engine, and
    /// serialising it is latency bought with nothing.
    func testDeepResearchFansOutAcrossEngines() async throws {
        let probe = ConcurrencyProbe()
        let transport = StubTransport { call in
            switch call.kind {
            case .fetch:
                return .html("<p>Text for \(call.url.path).</p>")
            case .json where call.url.path == "/search":
                let host = call.url.host ?? ""
                probe.enter()
                Thread.sleep(forTimeInterval: 0.1)
                probe.exit()
                return .json(Self.searxng([(url: "https://\(host).example/hit",
                                            title: "Hit from \(host)")]))
            case .json:
                switch Self.stage(of: call) {
                case .plan:
                    return .completion(json: Self.threeSearchPlan(["q1", "q2", "q3"]))
                case .deepPlan:
                    let nothingLeft: [String: Any] = ["reading": "Nothing is missing.",
                                                      "searches": [Any]()]
                    return .completion(json: nothingLeft)
                case .assess:
                    return .completion(json: Self.assessment)
                default:
                    return .unrouted
                }
            case .stream:
                return .stream(["Both engines agree [1]."])
            }
        }

        let turn = await run("What is still unsettled?", mode: .deep, transport: transport,
                             extraSearchEndpoints: ["https://search2.test"])

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        let searches = transport.calls.filter { $0.url.path == "/search" }
        XCTAssertEqual(searches.count, 6, "three queries, put to both engines")
        XCTAssertEqual(Set(searches.compactMap(\.url.host)),
                       ["search.test", "search2.test"])
        if ProcessInfo.processInfo.activeProcessorCount > 1 {
            XCTAssertTrue(probe.maximum > 1,
                          "both engines' searches must overlap in flight — the pool width is the machine's, the overlap is the design")
        }
        XCTAssertEqual(turn.sources.count, 2,
                       "one hit per engine, both kept — disagreement is what a second engine is for")
        // The engine axis of the ordering guarantee: within a step, the selected
        // engine's result precedes the spare's regardless of which answered first,
        // because evidence numbering follows insertion order.
        XCTAssertEqual(turn.sources.map { URLComponents(string: $0.url)?.host ?? $0.url },
                       ["search.test.example", "search2.test.example"])
    }

    /// Plans are written against the selected engine's schema. A spare with a different
    /// schema must still receive the query, but never the selected provider's optional
    /// filters: those names have no portable meaning and used to make the spare reject
    /// every call before it reached its index.
    func testDeepResearchProjectsAPlanAcrossDifferentEngineSchemas() async throws {
        let transport = StubTransport { call in
            switch call.kind {
            case .fetch:
                return .html("<p>Text for \(call.url.path).</p>")
            case .json where call.url.path == "/search":
                return .json(Self.searxng([(
                    url: "https://searx.example/hit", title: "SearXNG hit")]))
            case .json:
                switch Self.stage(of: call) {
                case .plan:
                    return .completion(json: [
                        "reading": "Compare two indexes.",
                        "searches": [[
                            "purpose": "find the measurement",
                            "arguments": [
                                "q": "stellar parallax",
                                "language": "en",
                                "categories": "science",
                            ],
                        ]],
                    ])
                case .deepPlan:
                    return .completion(json: [
                        "reading": "Nothing is missing.", "searches": [Any](),
                    ])
                case .assess:
                    return .completion(json: Self.assessment)
                default:
                    return .unrouted
                }
            case .stream:
                return .stream(["Both indexes found evidence [1, 2]."])
            }
        }
        let command = StubCommandRunner { _ in
            .kagiResults([(url: "https://kagi.example/hit", title: "Kagi hit")])
        }
        var configured = settings(searchKind: .searxng)
        configured.searchProfiles.append(
            SearchProfile(name: "Kagi", kind: .kagiCLI, endpoint: "kagi",
                          keyAccount: "test.kagi"))
        let runner = ResearchRunner(
            environment: ResearchRunner.Environment(
                settings: configured, modelKey: "model-key", searchKey: nil),
            trace: ResearchTrace(sink: SilentLog()), transport: transport,
            commandRunner: command, attachmentBytes: { _ in nil })

        let turn = await runner.run(ResearchTurn(question: "How is parallax measured?"),
                                    mode: .deep, history: [], onUpdate: { _ in })

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.sources.map(\.url),
                       ["https://searx.example/hit", "https://kagi.example/hit"])
        let searxCall = try XCTUnwrap(transport.calls.first { $0.url.path == "/search" })
        let query = try XCTUnwrap(
            URLComponents(url: searxCall.url, resolvingAgainstBaseURL: false)?.queryItems)
        XCTAssertEqual(Dictionary(uniqueKeysWithValues: query.map { ($0.name, $0.value ?? "") })
            .filter { $0.key != "format" },
            ["q": "stellar parallax", "language": "en", "categories": "science"])
        XCTAssertEqual(command.calls.map(\.arguments),
                       [["search", "--format", "json", "--", "stellar parallax"]])
    }

    func testAProjectionIncompatibleSpareIsSkippedWithoutAnAttempt() async throws {
        let properties: [String: Any] = [
            "search_query": ["type": "string"],
            "market": ["type": "string"],
        ]
        let transport = StubTransport { call in
            if call.url.host == "mcp.test" {
                return Self.mcpReply(call, properties: properties,
                                     required: ["search_query", "market"])
            }
            switch call.kind {
            case .fetch:
                return .html("<p>Source text.</p>")
            case .json where call.url.path == "/search":
                return .json(Self.searxng([(
                    url: "https://searx.example/hit", title: "SearXNG hit")]))
            case .json:
                switch Self.stage(of: call) {
                case .plan:
                    return .completion(json: Self.plan("stellar parallax"))
                case .deepPlan:
                    return .completion(json: [
                        "reading": "Nothing is missing.", "searches": [Any](),
                    ])
                case .assess:
                    return .completion(json: Self.assessment)
                default:
                    return .unrouted
                }
            case .stream:
                return .stream(["The selected engine found evidence [1]."])
            }
        }
        let spare = SearchProfile(name: "MCP", kind: .mcp,
                                  endpoint: "https://mcp.test",
                                  keyAccount: "test.mcp")
        var configured = settings(searchKind: .searxng)
        configured.searchProfiles.append(spare)
        let log = RecordingLog()
        let runner = ResearchRunner(
            environment: ResearchRunner.Environment(
                settings: configured, modelKey: "model-key", searchKey: nil,
                searchKeys: [spare.id: "mcp-key"]),
            trace: ResearchTrace(sink: log), transport: transport,
            attachmentBytes: { _ in nil })

        let turn = await runner.run(ResearchTurn(question: "How is parallax measured?"),
                                    mode: .deep, history: [], onUpdate: { _ in })

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.searchesCompleted, 1)
        XCTAssertFalse(transport.calls.contains {
            $0.body?["method"] as? String == "tools/call"
        })
        XCTAssertFalse(log.messages.contains { $0.contains("Search 1 via MCP server started") })
        XCTAssertFalse(log.messages.contains { $0.contains("Search 1 via MCP server failed") })
    }

    func testAnUnprojectablePairDoesNotRetireTheSpareOrStallProgress() async throws {
        let properties: [String: Any] = ["search_query": ["type": "string"]]
        let transport = StubTransport { call in
            if call.url.host == "mcp.test" {
                return Self.mcpReply(call, properties: properties,
                                     required: ["search_query"])
            }
            switch call.kind {
            case .fetch:
                return .html("<p>Source text.</p>")
            case .json where call.url.path == "/search":
                let query = URLComponents(url: call.url, resolvingAgainstBaseURL: false)?
                    .queryItems?.first { $0.name == "q" }?.value ?? "unknown"
                return .json(Self.searxng([(
                    url: "https://searx.example/\(query)", title: "SearXNG hit")]))
            case .json:
                switch Self.stage(of: call) {
                case .plan:
                    return .completion(json: [
                        "reading": "Try two query values.",
                        "searches": [
                            ["purpose": "bad value", "arguments": ["q": 7]],
                            ["purpose": "good value",
                             "arguments": ["q": "usable query"]],
                        ],
                    ])
                case .deepPlan:
                    return .completion(json: [
                        "reading": "Nothing is missing.", "searches": [Any](),
                    ])
                case .assess:
                    return .completion(json: Self.assessment)
                default:
                    return .unrouted
                }
            case .stream:
                return .stream(["The valid searches found evidence [1]."])
            }
        }
        let spare = SearchProfile(name: "MCP", kind: .mcp,
                                  endpoint: "https://mcp.test",
                                  keyAccount: "test.mcp")
        var configured = settings(searchKind: .searxng)
        configured.searchProfiles.append(spare)
        let log = RecordingLog()
        let runner = ResearchRunner(
            environment: ResearchRunner.Environment(
                settings: configured, modelKey: "model-key", searchKey: nil,
                searchKeys: [spare.id: "mcp-key"]),
            trace: ResearchTrace(sink: log), transport: transport,
            attachmentBytes: { _ in nil })

        let turn = await runner.run(ResearchTurn(question: "How is parallax measured?"),
                                    mode: .deep, history: [], onUpdate: { _ in })

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.searchesCompleted, 2)
        let calls = transport.calls.filter {
            $0.body?["method"] as? String == "tools/call"
        }
        XCTAssertEqual(calls.count, 1)
        let params = try XCTUnwrap(calls.first?.body?["params"] as? [String: Any])
        let arguments = try XCTUnwrap(params["arguments"] as? [String: Any])
        XCTAssertEqual(arguments as? [String: String], ["search_query": "usable query"])
        XCTAssertFalse(log.messages.contains { $0.contains("Search 1 via MCP server started") })
        XCTAssertFalse(log.messages.contains { $0.contains("Search 1 via MCP server failed") })
    }

    /// The planner-side half of `testAProjectionIncompatibleSpareIsSkippedWithoutAnAttempt`.
    /// A selected engine whose schema requires an unrecognised string (`filters`) beside
    /// an optional recognised one (`q`) used to donate `q`'s value to every spare as
    /// though it were the query, silently — the required field may hold the real query
    /// under a provider-specific name. Both sides of projection must now reject the
    /// same schemas, so the spare is retired rather than fed a guess.
    func testAPlannerRequiringAnUnrecognisedStringRetiresItsSpares() async throws {
        let transport = StubTransport { call in
            if call.url.host == "mcp.test" {
                return Self.mcpReply(call,
                                     properties: ["q": ["type": "string"],
                                                  "filters": ["type": "string"]],
                                     required: ["filters"])
            }
            switch call.kind {
            case .fetch:
                return .html("<p>Source text.</p>")
            case .json where call.url.path == "/search":
                return .json(Self.searxng([(
                    url: "https://searx.example/hit", title: "SearXNG hit")]))
            case .json:
                switch Self.stage(of: call) {
                case .plan:
                    return .completion(json: [
                        "reading": "Compare two indexes.",
                        "searches": [[
                            "purpose": "find the measurement",
                            "arguments": [
                                "q": "stellar parallax",
                                "filters": "science",
                            ],
                        ]],
                    ])
                case .deepPlan:
                    return .completion(json: [
                        "reading": "Nothing is missing.", "searches": [Any](),
                    ])
                case .assess:
                    return .completion(json: Self.assessment)
                default:
                    return .unrouted
                }
            case .stream:
                return .stream(["The selected engine found evidence [1]."])
            }
        }
        var configured = settings(searchKind: .mcp, searchEndpoint: "https://mcp.test")
        configured.searchProfiles.append(
            SearchProfile(name: "SearXNG", kind: .searxng, endpoint: "https://search.test",
                          keyAccount: "test.searx"))
        let log = RecordingLog()
        let runner = ResearchRunner(
            environment: ResearchRunner.Environment(
                settings: configured, modelKey: "model-key", searchKey: "mcp-key"),
            trace: ResearchTrace(sink: log), transport: transport,
            attachmentBytes: { _ in nil })

        let turn = await runner.run(ResearchTurn(question: "How is parallax measured?"),
                                     mode: .deep, history: [], onUpdate: { _ in })

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.searchesCompleted, 1)
        XCTAssertEqual(turn.sources.map(\.url), ["https://mcp.example/hit"])
        // The spare was never asked: no SearXNG call left the runner, and the trace
        // says why in the words every schema-level skip uses.
        XCTAssertFalse(transport.calls.contains { $0.url.path == "/search" })
        XCTAssertTrue(log.messages.contains {
            $0.contains("Search 1 skipped on SearXNG")
                && $0.contains("not compatible with the plan")
        }, "the skip must be attributed to the schema, not a per-step value")
        // The selected engine received its own plan verbatim, filters included.
        let calls = transport.calls.filter {
            $0.body?["method"] as? String == "tools/call"
        }
        let params = try XCTUnwrap(calls.first?.body?["params"] as? [String: Any])
        let arguments = try XCTUnwrap(params["arguments"] as? [String: Any])
        XCTAssertEqual(arguments as? [String: String],
                       ["q": "stellar parallax", "filters": "science"])
    }

    /// The failure mode the fan-out introduces: one engine failing one query must
    /// not sink the round, renumber the surviving evidence, or stop the other
    /// queries from reaching the failing engine's sibling. This is the regression
    /// shape concurrency tends to ship — the happy path proves none of it.
    func testAFailingEngineDoesNotSinkTheFanOut() async throws {
        let transport = StubTransport { call in
            switch call.kind {
            case .fetch:
                return .html("<p>Text for \(call.url.path).</p>")
            case .json where call.url.path == "/search":
                let host = call.url.host ?? ""
                let query = URLComponents(url: call.url, resolvingAgainstBaseURL: false)?
                    .queryItems?.first { $0.name == "q" }?.value ?? ""
                if host == "search2.test", query == "q2" {
                    return .failure(ResearchError("engine hiccup"))
                }
                return .json(Self.searxng([(url: "https://\(host).example/\(query)",
                                            title: "Hit \(query) via \(host)")]))
            case .json:
                switch Self.stage(of: call) {
                case .plan:
                    return .completion(json: Self.threeSearchPlan(["q1", "q2", "q3"]))
                case .deepPlan:
                    let nothingLeft: [String: Any] = ["reading": "Nothing is missing.",
                                                      "searches": [Any]()]
                    return .completion(json: nothingLeft)
                case .assess:
                    return .completion(json: Self.assessment)
                default:
                    return .unrouted
                }
            case .stream:
                return .stream(["The survivors agree [1]."])
            }
        }

        let turn = await run("What is still unsettled?", mode: .deep, transport: transport,
                             extraSearchEndpoints: ["https://search2.test"])

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        // Every (query, engine) pair was asked, including the one that failed.
        XCTAssertEqual(transport.calls.filter { $0.url.path == "/search" }.count, 6)
        // Five hits survived, numbered in (step, engine) order with no gap where
        // the failed pair would have sat: q1 by both engines, q2 by the selected
        // one only, q3 by both.
        // Matched on the host, which is the engine: within each pair the selected
        // engine's hit precedes the spare's, and q2's spare failed so only the
        // selected one appears — the numbering the failure path must preserve.
        XCTAssertEqual(turn.sources.map { URLComponents(string: $0.url)?.host },
                       ["search.test.example", "search2.test.example",
                        "search.test.example",
                        "search.test.example", "search2.test.example"])
        XCTAssertEqual(turn.sources.map(\.number), Array(1...5))
    }


    /// The point of stable digest numbers: a round can ask for a page by number, and
    /// the page is fetched *that round* — before the next round plans against the
    /// digest, which must then show it as read.
    func testDeepResearchReadsAPageTheRoundAskedFor() async throws {
        let transport = StubTransport { call in
            switch call.kind {
            case .fetch:
                return .html("<p>Text for \(call.url.path).</p>")
            case .json where call.url.path == "/search":
                let query = URLComponents(url: call.url, resolvingAgainstBaseURL: false)?
                    .queryItems?.first { $0.name == "q" }?.value ?? ""
                return .json(Self.searxng([(url: "https://\(query.prefix(5)).example/hit",
                                            title: "Hit for \(query)")]))
            case .json:
                switch Self.stage(of: call) {
                case .plan:
                    return .completion(json: Self.plan("first", purpose: "the opening question"))
                case .deepPlan:
                    guard call.systemPrompt?.contains("this is round 2") == true else {
                        let nothingLeft: [String: Any] = ["reading": "Nothing is missing.",
                                                          "searches": [Any]()]
                        return .completion(json: nothingLeft)
                    }
                    return .completion(json: [
                        "reading": "Source 1 is decisive and thin.",
                        "searches": [["purpose": "the gap", "arguments": ["q": "second"]]],
                        "read": [1],
                    ])
                case .assess:
                    return .completion(json: Self.assessment)
                default:
                    return .unrouted
                }
            case .stream:
                return .stream(["The read page settles it [1]."])
            }
        }

        let turn = await run("What is still unsettled?", mode: .deep, transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertTrue(turn.sources.first?.wasRead == true,
                      "the page the round asked for must be read")

        // The fetch happened during round two, before the round-three plan was made:
        // comparing call order, because the final fill would have fetched the same
        // page and proved nothing about *who* asked.
        let calls = transport.calls
        // Matched on the host, not the path: both rounds' hits end in /hit, and the
        // round-read page is the one named first.example.
        let fetchIndex = try XCTUnwrap(calls.firstIndex {
            $0.kind == .fetch && $0.url.host == "first.example"
        })
        let roundThreeIndex = try XCTUnwrap(calls.lastIndex {
            Self.stage(of: $0) == .deepPlan
        })
        XCTAssertLessThan(fetchIndex, roundThreeIndex)

        // And the next planner is told the page is already read, so it does not spend
        // a second fetch asking for it again.
        let roundThree = try XCTUnwrap(calls[roundThreeIndex].userContent)
        XCTAssertTrue(roundThree.contains("[read]"), roundThree)
    }

    /// Deep reads more pages than quick: eight against three, which is the least the
    /// word can honestly mean. Sized so the fill alone decides it — no round asks for
    /// anything, so every read here is the backstop spending the raised allowance.
    func testDeepResearchReadsUpToTheDeepPageBudget() async throws {
        func fourSearches(_ queries: [String]) -> [String: Any] {
            ["reading": "Four angles.",
             "searches": queries.map { ["purpose": "angle \($0)",
                                        "arguments": ["q": $0]] }]
        }
        let transport = StubTransport { call in
            switch call.kind {
            case .fetch:
                return .html("<p>Text for \(call.url.path).</p>")
            case .json where call.url.path == "/search":
                let query = URLComponents(url: call.url, resolvingAgainstBaseURL: false)?
                    .queryItems?.first { $0.name == "q" }?.value ?? ""
                return .json(Self.searxng([(url: "https://\(query).example/hit",
                                            title: "Hit for \(query)")]))
            case .json:
                switch Self.stage(of: call) {
                case .plan:
                    return .completion(json: fourSearches(["q1", "q2", "q3", "q4"]))
                case .deepPlan:
                    guard call.systemPrompt?.contains("this is round 2") == true else {
                        let nothingLeft: [String: Any] = ["reading": "Nothing is missing.",
                                                          "searches": [Any]()]
                        return .completion(json: nothingLeft)
                    }
                    return .completion(json: fourSearches(["q5", "q6", "q7", "q8"]))
                case .assess:
                    return .completion(json: Self.assessment)
                default:
                    return .unrouted
                }
            case .stream:
                return .stream(["Eight pages agree [1]."])
            }
        }

        let turn = await run("What is still unsettled?", mode: .deep, transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.sources.count, 8)
        XCTAssertEqual(turn.pagesRead, PageReaderFactory.maxDeepPages,
                       "the fill must spend the deep allowance, not the quick one")
        XCTAssertTrue(turn.sources.allSatisfy(\.wasRead))

        // The control: the same shape in quick mode reads the quick allowance.
        let quickTurn = await run("What is still unsettled?", mode: .research,
                                  transport: transport)
        XCTAssertEqual(quickTurn.stage, .complete, quickTurn.failure ?? "no failure recorded")
        XCTAssertEqual(quickTurn.pagesRead, PageReaderFactory.maxPages)
    }

    /// The first plan's decomposition must reach the two places that act on it: the
    /// follow-up rounds, which plan against the unsettled sub-questions, and the
    /// answer, which is structured by them in deep mode.
    func testDeepResearchCarriesTheSubquestionsToRoundsAndAnswer() async throws {
        let transport = StubTransport { call in
            switch call.kind {
            case .fetch:
                return .html("<p>Text for \(call.url.path).</p>")
            case .json where call.url.path == "/search":
                return .json(Self.searxng([(url: "https://a.example/hit", title: "Hit")]))
            case .json:
                switch Self.stage(of: call) {
                case .plan:
                    return .completion(json: [
                        "reading": "Two things must be settled.",
                        "subquestions": ["Who owns it?", "Where is it?"],
                        "searches": [["purpose": "the opening question",
                                      "arguments": ["q": "first"]]],
                    ])
                case .deepPlan:
                    // A decoy: the round's payload carries a subquestions key, and a
                    // model may echo one back. The first plan's decomposition is the
                    // one the answer is structured by — a follow-up's echo must be
                    // ignored, or later rounds could restructure prose mid-turn.
                    return .completion(json: [
                        "reading": "Nothing is missing.",
                        "searches": [Any](),
                        "subquestions": ["A decoy question the round invented?"],
                    ])
                case .assess:
                    return .completion(json: Self.assessment)
                default:
                    return .unrouted
                }
            case .stream:
                return .stream(["The answer, structured [1]."])
            }
        }

        let turn = await run("What is still unsettled?", mode: .deep, transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        let roundTwo = try XCTUnwrap(transport.calls.first {
            Self.stage(of: $0) == .deepPlan
        }?.userContent)
        XCTAssertTrue(roundTwo.contains("Who owns it?"), roundTwo)

        let answerCall = try XCTUnwrap(transport.calls.first {
            Self.stage(of: $0) == .answer
        })
        XCTAssertTrue(answerCall.userContent?.contains("subquestions") == true,
                      answerCall.userContent ?? "no answer payload")
        // The first plan's list, not the round's decoy echo.
        XCTAssertTrue(answerCall.userContent?.contains("Who owns it?") == true)
        XCTAssertFalse(answerCall.userContent?.contains("decoy") == true)
        XCTAssertTrue(answerCall.systemPrompt?.contains("STRUCTURE — deep research") == true,
                      "deep mode with subquestions must use the structured answer prompt")
    }

    /// The same decomposition in quick mode stays flat: a quick question rarely has
    /// five load-bearing parts, and headings around one part are scaffolding around a
    /// paragraph.
    func testQuickResearchDoesNotUseTheDeepStructure() async throws {
        let transport = StubTransport { call in
            switch call.kind {
            case .fetch:
                return .html("<p>Text for \(call.url.path).</p>")
            case .json where call.url.path == "/search":
                return .json(Self.searxng([(url: "https://a.example/hit", title: "Hit")]))
            case .json:
                switch Self.stage(of: call) {
                case .plan:
                    return .completion(json: [
                        "reading": "Two things must be settled.",
                        "subquestions": ["Who owns it?", "Where is it?"],
                        "searches": [["purpose": "the opening question",
                                      "arguments": ["q": "first"]]],
                    ])
                case .assess:
                    return .completion(json: Self.assessment)
                default:
                    return .unrouted
                }
            case .stream:
                return .stream(["The answer, flat [1]."])
            }
        }

        let turn = await run("What is the answer?", transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        let answerCall = try XCTUnwrap(transport.calls.first {
            Self.stage(of: $0) == .answer
        })
        XCTAssertFalse(answerCall.systemPrompt?.contains("STRUCTURE — deep research") == true,
                       "quick mode must not grow the deep answer's structure")
        XCTAssertFalse(answerCall.userContent?.contains("subquestions") == true)
    }

    // MARK: Regather

    func testRegatherOnlySpendsAnotherAnswerOnVisibleEvidence() throws {
        let first = Source(number: 1, url: "https://one.example", title: "One", snippet: "")
        var read = first
        read.fullText = String(repeating: "page text", count: 200)
        var second = read
        second.number = 2
        second.url = "https://two.example"
        let bare = ResearchContext.measure(ResearchContext.evidence(from: [first]).entries)
        let hidden = ResearchRunner.regatherEvidence(from: [read, second], limit: bare, comparedTo: [first])
        XCTAssertFalse(hidden.hasAdditions)
        XCTAssertEqual(hidden.sources, [first])
        XCTAssertEqual(hidden.dropped, 1)
        XCTAssertEqual(hidden.withheld, [1])

        let visible = ResearchRunner.regatherEvidence(from: [read], limit: 5000, comparedTo: [first])
        XCTAssertTrue(visible.hasAdditions)
        XCTAssertEqual(visible.sources, [read])
        XCTAssertFalse(ResearchRunner.regatherEvidence(from: [read], limit: 5000,
                                                      comparedTo: [read]).hasAdditions)
        XCTAssertTrue(ResearchRunner.regatherEvidence(from: [first, second], limit: 5000,
                                                     comparedTo: [first]).hasAdditions)
    }

    /// The first assessment's two replies, told apart by which answer they grade.
    private static func regatherTransport(secondAssessment: StubTransport.Reply,
                                          crowded: Bool = false,
                                          onOneSite: Bool = false) -> StubTransport {
        // Only the path's tail on one site: the payload escapes the slash before it.
        let secondHit = onOneSite ? "/settle-it" : "settle-it.example"
        return StubTransport { call in
            switch call.kind {
            case .fetch:
                if crowded { return .html("<p>" + String(repeating: "Page text. ", count: 260) + "</p>") }
                return .html("<p>Text for \(call.url.path).</p>")
            case .json where call.url.path == "/search":
                let query = URLComponents(url: call.url, resolvingAgainstBaseURL: false)?
                    .queryItems?.first { $0.name == "q" }?.value ?? ""
                if crowded && query == "settle-it" {
                    return .json(Self.searxng((1...24).map {
                        (url: "https://site-\($0).example/settle-it.example/hit",
                         title: String(repeating: "More evidence ", count: 12))
                    }))
                }
                let url = onOneSite ? "https://one.example/\(query)" : "https://\(query).example/hit"
                return .json(Self.searxng([(url: url, title: "Hit for \(query)")]))
            case .json:
                switch Self.stage(of: call) {
                case .plan:
                    return .completion(json: Self.plan("first", purpose: "the opening question"))
                case .deepPlan:
                    let nothingLeft: [String: Any] = ["reading": "Nothing is missing.",
                                                      "searches": [Any]()]
                    return .completion(json: nothingLeft)
                case .regatherPlan:
                    return .completion(json: [
                        "reading": "The claim can be settled.",
                        "searches": [["purpose": "settle it", "arguments": ["q": "settle-it"]]],
                    ])
                case .assess:
                    if call.userContent?.contains("First answer") == true {
                        return .completion(json: Self.assessment(
                            verdict: "insufficient",
                            claim: "The evidence does not settle whether it holds.",
                            sources: [],
                            alongside: []))
                    }
                    return secondAssessment
                default:
                    return .unrouted
                }
            case .stream:
                if call.systemPrompt?.contains("STRUCTURE") == true { return .unrouted }
                // Two answer calls: the first answers the plan's payload, the second the
                // regather round's enlarged one. Told apart by size — the second carries
                // both sources.
                let carriesTwo = call.userContent?.contains(secondHit) == true
                return .stream(carriesTwo ? ["Second answer [1, 2]."] : ["First answer [1]."])
            }
        }
    }

    /// The point of the round: claims the check could not settle send a deep turn back
    /// for the evidence that settles them, and the answer is written again over it.
    func testDeepResearchRegathersWhenTheCheckCannotSettleAClaim() async throws {
        let secondAssessment = StubTransport.Reply.completion(json: Self.assessment(
            verdict: "supported", claim: "Now the evidence carries it.", sources: [1, 2]))
        let transport = Self.regatherTransport(secondAssessment: secondAssessment)

        let turn = await run("Does it hold?", mode: .deep, transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.answer, "Second answer [1, 2].")
        XCTAssertEqual(turn.draftAnswer, "First answer [1].",
                       "the first answer is kept as the draft for comparison")
        XCTAssertEqual(turn.sources.count, 2, "the regather round's hit joined the list")
        XCTAssertTrue(turn.sources[0].wasRead, "keep the first pass's rank-order page read")
        XCTAssertTrue(turn.notices.contains(.answerRegathered))
        XCTAssertEqual(turn.findings.first?.verdict, .supported,
                       "the findings are the second check's — they grade what is on screen")
        // The round's searches are on the turn like every other round's: they ran.
        XCTAssertEqual(turn.searches.count, 2)
        // And the second check saw the enlarged evidence.
        let assesses = transport.calls.filter { Self.stage(of: $0) == .assess }
        XCTAssertEqual(assesses.count, 2)
        XCTAssertTrue(assesses.last?.userContent?.contains("settle-it.example") == true)
    }

    /// A second answer is judged on its own citations, not the first one's.
    func testTheSingleSiteCueFollowsARegatheredAnswer() async throws {
        let transport = Self.regatherTransport(secondAssessment: .completion(json: Self.assessment(
            verdict: "supported", claim: "Now the evidence carries it.", sources: [1, 2])),
            onOneSite: true)

        let turn = await run("Does it hold?", mode: .deep, transport: transport)

        XCTAssertEqual(turn.answer, "Second answer [1, 2].")
        XCTAssertTrue(turn.notices.contains(.singleDomain), "notices: \(turn.notices)")
    }

    func testAdoptedRegatherReportsNewlyDroppedSourcesAndWithheldPages() async {
        let transport = Self.regatherTransport(secondAssessment: .completion(json: Self.assessment),
                                               crowded: true)
        // Leave room for a single full page on the first pass. On regather the
        // new summaries fill that room, displacing the page and the tail hits.
        let fixedBytes = ResearchContext.maxCharacters - ResearchContext.answerContextReserve - 4_000
        let question = String(repeating: "q", count: fixedBytes)
        let turn = await run(question, mode: .deep, transport: transport)
        XCTAssertTrue(turn.notices.contains(.answerRegathered))
        XCTAssertEqual(turn.notices.filter { $0 == .evidenceTrimmed }.count, 1)
        XCTAssertEqual(turn.notices.filter { $0 == .pageTextTrimmed }.count, 1)
        XCTAssertGreaterThan(turn.sources.count, 1)
        XCTAssertLessThan(turn.sources.count, 24)
        XCTAssertEqual(turn.sources.first?.wasRead, false)
        let checks = transport.calls.filter { Self.stage(of: $0) == .assess }
        XCTAssertEqual(checks.count, 2)
        XCTAssertEqual(checks.first?.userContent?.contains("Page text."), true)
        XCTAssertEqual(checks.last?.userContent?.contains("Page text."), false)
    }

    /// A regather that cannot finish adopts nothing: the first answer, the first
    /// check's findings and the first source list stand. Anything else would be a
    /// correction made against a check that never ran.
    func testDeepResearchRegatherRestoresWhenTheSecondCheckFails() async throws {
        let transport = Self.regatherTransport(
            secondAssessment: .failure(ResearchError("provider is down")))

        let turn = await run("Does it hold?", mode: .deep, transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.answer, "First answer [1].")
        XCTAssertNil(turn.draftAnswer)
        XCTAssertEqual(turn.sources.count, 1)
        XCTAssertFalse(turn.notices.contains(.answerRegathered))
        XCTAssertEqual(turn.findings.first?.verdict, .insufficient,
                       "the first check's findings grade the answer they were written about")
        // The round's searches are not rolled back: they did run.
        XCTAssertEqual(turn.searches.count, 2)
    }

    /// Stop while the second answer is being written goes back to the first one.
    ///
    /// Asked of the session rather than of the runner, because the session stops
    /// listening the moment Stop is pressed: whatever the runner restores afterwards
    /// never reaches the screen.
    func testStopDuringASecondAnswerKeepsTheFirst() async throws {
        let turn = try await stopDuringRegather { $0.stage == .answering && $0.answer.isEmpty }

        XCTAssertEqual(turn.stage, .cancelled)
        XCTAssertEqual(turn.answer, "First answer [1].")
        XCTAssertEqual(turn.sources.count, 1, "the first answer keeps its own source list")
        XCTAssertEqual(turn.findings.first?.verdict, .insufficient)
        XCTAssertEqual(turn.searches.count, 2, "the round's searches did run")
    }

    /// The second answer is there, its check is not. The findings on the turn still grade
    /// the first answer, so that is the one that stays.
    func testStopDuringTheSecondCheckKeepsTheFirstAnswer() async throws {
        let turn = try await stopDuringRegather { $0.stage == .assessing }

        XCTAssertEqual(turn.stage, .cancelled)
        XCTAssertEqual(turn.answer, "First answer [1].")
        XCTAssertEqual(turn.sources.count, 1)
        XCTAssertEqual(turn.findings.first?.verdict, .insufficient)
    }

    /// Runs a deep question through a session, presses Stop at the first snapshot of the
    /// second answer that satisfies `moment`, and returns the turn as it is left.
    private func stopDuringRegather(
        when moment: @escaping (ResearchTurn) -> Bool) async throws -> ResearchTurn {
        let transport = Self.regatherTransport(
            secondAssessment: .completion(json: Self.assessment))
        let providers = environment()
        let queue = DispatchQueue(label: "ResearchRunnerTests.session")
        let ended = expectation(description: "the run reported back")
        let session = ResearchSession(
            thread: ResearchThread(),
            preferences: CorePreferences(store: MemorySettingsStore()),
            secrets: EphemeralSecretStore(),
            logSink: SilentLog(),
            attachmentStore: AttachmentStore(
                directory: FileManager.default.temporaryDirectory
                    .appendingPathComponent(UUID().uuidString)),
            makeRunner: { _, trace, bytes in
                ReportingRunner(ResearchRunner(environment: providers, trace: trace,
                                               transport: transport, attachmentBytes: bytes)) {
                    ended.fulfill()
                }
            },
            deliver: { queue.async(execute: $0) },
            after: { _, work in work() })
        session.onChange = { session in
            guard session.isRunning, let turn = session.thread.turns.last,
                  turn.sources.count == 2, moment(turn) else { return }
            XCTAssertEqual(session.persistableThread.turns.last?.answer, "First answer [1].",
                           "quitting now must not lose the first answer either")
            session.cancel()
        }

        queue.sync { _ = session.ask("Does it hold?", mode: .deep) }
        await fulfillment(of: [ended], timeout: 20)
        return try queue.sync { try XCTUnwrap(session.thread.turns.last) }
    }

    /// Says when the run it wraps has returned, so a test can look at what is left after
    /// everything the runner had to report has been delivered.
    private struct ReportingRunner: ResearchRunning {
        let inner: ResearchRunner
        let ended: () -> Void

        init(_ inner: ResearchRunner, ended: @escaping () -> Void) {
            self.inner = inner
            self.ended = ended
        }

        func run(_ turn: ResearchTurn, mode: ResearchRunner.Mode, history: [ResearchTurn],
                 onUpdate: @escaping (ResearchTurn) -> Void) async -> ResearchTurn {
            let finished = await inner.run(turn, mode: mode, history: history, onUpdate: onUpdate)
            ended()
            return finished
        }
    }

    func testReadsOnlyRegatherSpendsAnotherAnswerOnlyWhenPageTextFits() async {
        for tightBudget in [false, true] {
            // The rank-order read fails. The planner asks to retry that same page
            // after assessment, and this time the page is available.
            let firstRead = DispatchSemaphore(value: 1)
            defer { firstRead.signal() }
            let transport = StubTransport { call in
                switch call.kind {
                case .fetch:
                    if firstRead.wait(timeout: .now()) == .success {
                        return .page(status: 404, headers: [:], text: "")
                    }
                    return .html("<p>" + String(repeating: "Page evidence. ", count: 400) + "</p>")
                case .json where call.url.path == "/search":
                    return .json(Self.searxng([(url: "https://journal.example/report", title: "Study")]))
                case .json:
                    switch Self.stage(of: call) {
                    case .plan: return .completion(json: Self.plan("study"))
                    case .deepPlan: return .completion(json: ["reading": "Ready", "searches": []])
                    case .regatherPlan:
                        return .completion(json: ["reading": "Retry the study", "read": [1], "searches": []])
                    case .assess:
                        return .completion(json: Self.assessment(verdict: "insufficient", sources: []))
                    default: return .unrouted
                    }
                case .stream: return .stream(["Answer [1]."])
                }
            }
            // Leave room for the summary and stage metadata but not the retrieved page.
            let question = tightBudget ? String(repeating: "q", count: ResearchContext.maxCharacters
                                                   - ResearchContext.answerContextReserve - 3_000) : "What changed?"
            let turn = await run(question, mode: .deep, transport: transport)
            XCTAssertEqual(turn.stage, .complete, turn.failure ?? "")
            XCTAssertEqual(transport.calls.filter { $0.kind == .fetch }.count, 2)
            XCTAssertEqual(transport.calls.filter { Self.stage(of: $0) == .answer }.count, tightBudget ? 1 : 2)
            XCTAssertEqual(transport.calls.filter { Self.stage(of: $0) == .assess }.count, tightBudget ? 1 : 2)
            XCTAssertEqual(turn.sources.first?.wasRead, !tightBudget)
            XCTAssertEqual(turn.notices.contains(.answerRegathered), !tightBudget)
        }
    }

    /// The round is a deep-mode discipline: a quick turn's insufficient verdict is
    /// the answer, not a reason to spend another round.
    func testQuickResearchDoesNotRegather() async throws {
        let transport = Self.regatherTransport(
            secondAssessment: .completion(json: Self.assessment))

        let turn = await run("Does it hold?", transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.answer, "First answer [1].")
        XCTAssertFalse(transport.calls.contains { Self.stage(of: $0) == .regatherPlan },
                       "quick mode must not plan a regather round")
    }

    // MARK: Agent research

    /// The loop's whole shape in one turn: a search, then a read of what the search
    /// found, then the model's own decision that the question is settled — and the
    /// shared tail answering over all of it.
    func testAgentResearchGathersSearchesReadsThenAnswers() async throws {
        let transport = StubTransport { call in
            switch call.kind {
            case .fetch:
                return .html("<p>The page text for \(call.url.path).</p>")
            case .json where call.url.path == "/search":
                return .json(Self.searxng([(url: "https://a.example/hit",
                                            title: "The decisive hit")]))
            case .json:
                switch Self.stage(of: call) {
                case .agentStep:
                    // Told apart by the step counter in the payload: search, then read,
                    // then answer.
                    if call.userContent?.contains("\"step\":1") == true {
                        return .completion(json: [
                            "thought": "Find the baseline.",
                            "action": "search",
                            "arguments": ["q": "baseline"],
                        ])
                    }
                    if call.userContent?.contains("\"step\":2") == true {
                        return .completion(json: [
                            "thought": "The hit is decisive; read it.",
                            "action": "read",
                            "sources": [1],
                        ])
                    }
                    return .completion(json: ["thought": "Settled.", "action": "answer"])
                case .assess:
                    return .completion(json: Self.assessment)
                default:
                    return .unrouted
                }
            case .stream:
                return .stream(["The gathered evidence settles it [1]."])
            }
        }

        let turn = await run("Does it hold?", mode: .agent, transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.reading, "Settled.",
                       "the loop's final thought is the turn's reading")
        XCTAssertEqual(turn.searches.count, 1)
        XCTAssertEqual(turn.sources.count, 1)
        XCTAssertTrue(turn.sources.first?.wasRead == true,
                      "the page the loop asked to read was read")
        XCTAssertEqual(turn.answer, "The gathered evidence settles it [1].")
        XCTAssertEqual(turn.findings.count, 1)
        XCTAssertFalse(transport.calls.contains { Self.stage(of: $0) == .plan },
                       "the agent loop plans per step; the staged plan never runs")
    }

    /// The budget is real: a loop that never stops is stopped at the search cap, and
    /// the turn still answers over what was gathered.
    func testAgentResearchStopsAtTheSearchBudget() async throws {
        let transport = StubTransport { call in
            switch call.kind {
            case .fetch:
                return .html("<p>Text.</p>")
            case .json where call.url.path == "/search":
                // Every search the same query: the hits dedupe to one source, which is
                // fine — the assertion is about how many searches ran.
                return .json(Self.searxng([(url: "https://a.example/hit",
                                            title: "The only hit")]))
            case .json:
                switch Self.stage(of: call) {
                case .agentStep:
                    return .completion(json: [
                        "thought": "One more angle.",
                        "action": "search",
                        "arguments": ["q": "the same thing again"],
                    ])
                case .assess:
                    return .completion(json: Self.assessment)
                default:
                    return .unrouted
                }
            case .stream:
                return .stream(["Answered from the one source [1]."])
            }
        }

        let turn = await run("What is out there?", mode: .agent, transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.searches.count, ResearchRunner.maxAgentSearches,
                       "the loop must stop at the search cap, not run forever")
    }

    /// A loop the search cap stops is stopped, not satisfied: everything it did was
    /// searches, and the reads it had left to do are exactly what the staged path's
    /// answer-stage fill covers. The fill runs before the tail answers, so the answer
    /// is written over page text rather than over the snippets a search-heavy loop
    /// left behind — and without another model call, which the cap already refused.
    func testAgentResearchFillsUnreadPagesWhenTheSearchCapStopsIt() async throws {
        let transport = StubTransport { call in
            switch call.kind {
            case .fetch:
                return .html("<p>The page text for \(call.url.path).</p>")
            case .json where call.url.path == "/search":
                // A distinct URL per query, so the turn ends with one unread source
                // per search rather than one deduped hit.
                let query = call.url.query ?? ""
                return .json(Self.searxng([(url: "https://a.example/hit?\(query)",
                                            title: "A hit for \(query)")]))
            case .json:
                switch Self.stage(of: call) {
                case .agentStep:
                    // The step counter in the payload names the query, so each of the
                    // twelve searches finds its own source.
                    if let content = call.userContent,
                       let data = content.data(using: .utf8),
                       let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                       let step = payload["step"] as? Int {
                        return .completion(json: [
                            "thought": "Another angle.",
                            "action": "search",
                            "arguments": ["q": "angle \(step)"],
                        ])
                    }
                    return .unrouted
                case .assess:
                    return .completion(json: Self.assessment)
                default:
                    return .unrouted
                }
            case .stream:
                return .stream(["Answered from the filled pages [1]."])
            }
        }

        let turn = await run("What is out there?", mode: .agent, transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.searches.count, ResearchRunner.maxAgentSearches)
        XCTAssertEqual(transport.calls.filter { Self.stage(of: $0) == .agentStep }.count,
                       ResearchRunner.maxAgentSearches,
                       "the cap ends the loop without another model call")
        XCTAssertTrue(turn.sources.contains { $0.wasRead },
                      "a loop the cap stopped keeps the staged fill: the top unread pages are read")
        XCTAssertGreaterThanOrEqual(turn.pagesRead, 1)
    }

    /// The loop's stop is honoured exactly like the staged planner's: a question it
    /// decides needs no evidence is answered from the model alone and badged so.
    func testAgentResearchAnswersUnsourcedWhenNothingIsNeeded() async throws {
        let transport = StubTransport { call in
            switch call.kind {
            case .fetch:
                return .html("<p>Text.</p>")
            case .json where call.url.path == "/search":
                return .unrouted
            case .json:
                switch Self.stage(of: call) {
                case .agentStep:
                    return .completion(json: ["thought": "A definition question.",
                                              "action": "answer"])
                default:
                    return .unrouted
                }
            case .stream:
                // Routed by prompt: the direct path answers from the model's own
                // knowledge, and the wrong stream here would mean the turn kept the
                // evidence path it should have left.
                if call.systemPrompt?.contains("from your own knowledge") == true {
                    return .stream(["A parsec is about 3.26 light-years."])
                }
                return .stream(["The gathered evidence settles it [1]."])
            }
        }

        let turn = await run("What is a parsec?", mode: .agent, transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.answer, "A parsec is about 3.26 light-years.")
        XCTAssertTrue(turn.notices.contains(.noEvidence))
        XCTAssertEqual(turn.reading, "A definition question.")
        XCTAssertFalse(transport.calls.contains { $0.url.path == "/search" })
    }

    /// Each step is a request of its own, so each one carries the picture. A step that
    /// only names it as sent is planning searches about a screenshot it never saw.
    func testAgentResearchShowsTheImageToEveryStep() async throws {
        let (turn, steps) = await runAgentWithImage(sendsImages: true)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertFalse(turn.notices.contains(.imagesNotSent))
        XCTAssertEqual(steps.count, 2)
        for step in steps {
            XCTAssertTrue(step.hasImage, "a step went without the picture: \(step.text)")
            XCTAssertTrue(step.text.contains("shot.png"), step.text)
            XCTAssertFalse(step.text.contains("unavailable"), step.text)
        }
    }

    /// Without the picture, no step may say that it came along.
    func testAgentResearchNamesAWithheldImageAsUnavailable() async throws {
        let (turn, steps) = await runAgentWithImage(sendsImages: false)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertTrue(turn.notices.contains(.imagesNotSent), "notices: \(turn.notices)")
        XCTAssertEqual(steps.count, 2)
        for step in steps {
            XCTAssertFalse(step.hasImage)
            XCTAssertTrue(step.text.contains("shot.png"), step.text)
            XCTAssertTrue(step.text.contains("unavailable"), step.text)
            XCTAssertFalse(step.text.contains("\"sent\""), step.text)
        }
    }

    /// A provider that refuses the picture is asked again without it. The steps after
    /// that do not offer it another time.
    func testAgentResearchContinuesWhenAProviderRejectsTheImage() async throws {
        let (turn, steps) = await runAgentWithImage(sendsImages: true, rejectsImages: true)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.searches.count, 1)
        XCTAssertTrue(turn.notices.contains(.imagesNotSent), "notices: \(turn.notices)")
        XCTAssertTrue(steps.first?.hasImage == true)
        let withoutImage = steps.drop { $0.hasImage }
        XCTAssertEqual(withoutImage.count, 2, "the first step again, then the second")
        for step in withoutImage {
            XCTAssertFalse(step.hasImage)
            XCTAssertTrue(step.text.contains("unavailable"), step.text)
            XCTAssertFalse(step.text.contains("\"sent\""), step.text)
        }
    }

    /// One agent turn with a screenshot attached: a search, then the answer. Returns what
    /// each step's request carried.
    private func runAgentWithImage(sendsImages: Bool, rejectsImages: Bool = false)
        async -> (turn: ResearchTurn, steps: [(hasImage: Bool, text: String)]) {
        let transport = StubTransport { call in
            if rejectsImages, Self.userMessage(of: call).hasImage {
                return .failure(ResearchError.badRequest)
            }
            switch call.kind {
            case .fetch:
                return .html("<p>Text.</p>")
            case .json where call.url.path == "/search":
                return .json(Self.searxng([(url: "https://a.example/hit", title: "The hit")]))
            case .json:
                switch Self.stage(of: call) {
                case .agentStep:
                    if Self.userMessage(of: call).text.contains("\"step\":1") {
                        return .completion(json: [
                            "thought": "Look up the message in the screenshot.",
                            "action": "search",
                            "arguments": ["q": "the message"],
                        ])
                    }
                    return .completion(json: ["thought": "Settled.", "action": "answer"])
                case .assess:
                    return .completion(json: Self.assessment)
                default:
                    return .unrouted
                }
            case .stream:
                return .stream(["The gathered evidence settles it [1]."])
            }
        }
        let turn = await run("What does this error mean?", mode: .agent, transport: transport,
                             sendsImages: sendsImages, attachments: [Self.image],
                             attachmentBytes: { _ in Data([0x89, 0x50, 0x4E, 0x47]) })
        let steps = transport.calls.filter { Self.stage(of: $0) == .agentStep }
            .map { Self.userMessage(of: $0) }
        return (turn, steps)
    }

    /// The user message of a request, whether it went as plain text or as parts beside
    /// a picture.
    private static func userMessage(of call: StubTransport.Call)
        -> (hasImage: Bool, text: String) {
        let messages = call.body?["messages"] as? [[String: Any]]
        let content = messages?.last?["content"]
        if let text = content as? String { return (false, text) }
        let parts = content as? [[String: Any]] ?? []
        return (parts.contains { $0["type"] as? String == "image_url" },
                parts.compactMap { $0["text"] as? String }.joined())
    }


    // MARK: Revision

    /// Everything the revision stage needs, with the answer and the revision scripted
    /// separately so a test can say what each one returns.
    ///
    /// The verdict is passed as a string rather than a built assessment, so the route
    /// closure captures nothing that is not `Sendable` — the same reason every other
    /// fixture here is reached through `Self.` instead of captured.
    private func revisionTransport(verdict: String,
                                   claim: String = "Parallax is measured in arcseconds.",
                                   alongside: [(verdict: String, claim: String)] = [],
                                   answer: [String],
                                   revision: StubTransport.Reply?) -> StubTransport {
        StubTransport { call in
            switch call.kind {
            case .json where call.url.absoluteString.hasPrefix(Self.modelURL):
                switch Self.stage(of: call) {
                case .plan: return .completion(json: Self.plan("stellar parallax"))
                case .assess:
                    return .completion(json: Self.assessment(verdict: verdict, claim: claim,
                                                            alongside: alongside))
                default: return .unrouted
                }
            case .json where call.url.path == "/search":
                return .json(Self.searxng([(url: "https://a.example/one", title: "One")]))
            case .fetch:
                return .html("<p>The page text.</p>")
            case .stream:
                switch Self.stage(of: call) {
                case .answer: return .stream(answer)
                case .revise: return revision ?? .unrouted
                default: return .unrouted
                }
            default:
                return .unrouted
            }
        }
    }

    /// The whole point of the stage: a claim the evidence contradicts does not stay on
    /// screen. The draft is kept because the findings below it grade the draft — a table
    /// saying "contradicted" over prose that no longer makes the claim reads as broken.
    func testAContradictedClaimIsRewrittenAndTheDraftIsKept() async throws {
        let transport = revisionTransport(
            verdict: "contradicted",
            answer: ["Parallax is measured in degrees [1]."],
            revision: .stream(["Parallax is measured in arcseconds [1]."]))

        let turn = await run("How is stellar parallax measured?", transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.answer, "Parallax is measured in arcseconds [1].")
        XCTAssertEqual(turn.draftAnswer, "Parallax is measured in degrees [1].")
        XCTAssertTrue(turn.notices.contains(.answerRevised), "\(turn.notices)")
        XCTAssertFalse(turn.isRevising, "the label outlived the request")
        // The findings outlive the rewrite they caused, which is the whole reason the
        // draft is kept: they grade the draft, and a table with nothing in it under a
        // notice saying the answer was corrected explains nothing.
        XCTAssertEqual(turn.findings.count, 1,
                       "the grading table should outlive the rewrite it caused")

        // What the reviser was actually sent, because a stage that ran on the wrong
        // material would pass every assertion above.
        let revise = try XCTUnwrap(transport.calls.first { Self.stage(of: $0) == .revise })
        let sent = try XCTUnwrap(revise.userContent)
        XCTAssertTrue(sent.contains("Parallax is measured in degrees"), sent)
        // The finding's own claim, not the verdict word — the revise prompt explains
        // what "contradicted" means, so matching that alone would pass on the template
        // even if the findings payload had been dropped entirely.
        XCTAssertTrue(sent.contains("Parallax is measured in arcseconds."), sent)
        XCTAssertTrue(sent.contains("contradicted"), sent)
    }

    /// `mixed` is the other verdict that sends an answer back, and nothing else here
    /// pins that a valid rewrite under it is *accepted*: the citation test proves only
    /// that it triggers an attempt. A change that gated the stage on `contradicted`
    /// alone would pass every other test in this section.
    func testAMixedVerdictIsRevisedAndKeepsItsDraft() async throws {
        let transport = revisionTransport(
            verdict: "mixed",
            claim: "The answer gives the unit as degrees.",
            answer: ["Parallax is measured in degrees [1]."],
            revision: .stream(["Parallax is measured in arcseconds [1]."]))

        let turn = await run("How is stellar parallax measured?", transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.answer, "Parallax is measured in arcseconds [1].")
        XCTAssertEqual(turn.draftAnswer, "Parallax is measured in degrees [1].")
        XCTAssertTrue(turn.notices.contains(.answerRevised), "\(turn.notices)")
    }

    /// The mirror, and the reason the claim above is true in both directions. Without it
    /// a *new* verdict that warrants a revision would land in neither loop: this one
    /// filters it out, and the named tests above only ever say "contradicted" and
    /// "mixed". A gate that drifted from `warrantsRevision` for that verdict would fail
    /// nothing.
    func testEveryVerdictThatWarrantsRevisionSendsTheAnswerBack() async throws {
        let sentBack = Verdict.allCases
            .filter { ResearchRunner.warrantsRevision($0) }
            .map(\.rawValue)
        XCTAssertFalse(sentBack.isEmpty, "nothing warrants a revision any more")

        for verdict in sentBack {
            let transport = revisionTransport(
                verdict: verdict,
                answer: ["Parallax is measured in degrees [1]."],
                revision: .stream(["Parallax is measured in arcseconds [1]."]))

            let turn = await run("How is stellar parallax measured?", transport: transport)

            XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
            XCTAssertTrue(transport.calls.contains { Self.stage(of: $0) == .revise },
                          "\(verdict) never sent the answer back")
            XCTAssertEqual(turn.draftAnswer, "Parallax is measured in degrees [1].", verdict)
            // And that the rewrite was *taken*, not merely asked for. This loop is the
            // only cover a sixth verdict would have, and a runner that woke the stage,
            // kept the draft and then discarded every result would have passed it while
            // leaving the contradicted prose on screen.
            XCTAssertEqual(turn.answer, "Parallax is measured in arcseconds [1].", verdict)
            XCTAssertTrue(turn.notices.contains(.answerRevised),
                          "\(verdict) rewrote the answer without saying so")
        }
    }

    /// What the reviser is shown, as opposed to what wakes it.
    ///
    /// `isShownToReviser` had its return value pinned and its effect not. Every fixture
    /// in this section carried exactly one finding, so a runner that woke on
    /// `contradicted` and then poured the whole findings array into the prompt would
    /// have passed all of them — the predicate would have been dead code with a green
    /// suite beside it. An `insufficient` claim rides along; a `supported` one has
    /// nothing to correct and must not be offered as though it did.
    func testOnlyTheFindingsWorthShowingReachTheReviser() async throws {
        let transport = revisionTransport(
            verdict: "contradicted",
            alongside: [("insufficient", "The distance is under ten parsecs."),
                        ("supported", "Parallax is an angle.")],
            answer: ["Parallax is measured in degrees [1]."],
            revision: .stream(["Parallax is measured in arcseconds [1]."]))

        let turn = await run("How is stellar parallax measured?", transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        let revise = try XCTUnwrap(transport.calls.first { Self.stage(of: $0) == .revise })
        let sent = try XCTUnwrap(revise.userContent)
        XCTAssertTrue(sent.contains("The distance is under ten parsecs."),
                      "an unsettled claim rides along: \(sent)")
        XCTAssertFalse(sent.contains("Parallax is an angle."),
                       "a supported claim has nothing to correct: \(sent)")
    }

    /// The two switches, read directly. One decides whether a finding *wakes* the stage,
    /// the other whether it is *shown* to a rewrite already under way — and the whole
    /// reason they are switches rather than set membership is that a sixth verdict has to
    /// be decided about twice. This is what notices if one of them quietly grows a
    /// `default`.
    func testWhichVerdictsWakeTheReviserAndWhichAreMerelyShownToIt() {
        // As sets: which verdicts are in each answer is the contract, and the order
        // `allCases` happens to list them in is not. Compared as arrays, renaming or
        // reordering a case in `Verdict` — a change with no behaviour in it — turned this
        // red as though a switch had grown a `default`. A sixth verdict still breaks it,
        // which is the property worth keeping.
        XCTAssertEqual(Set(Verdict.allCases.filter(ResearchRunner.warrantsRevision)),
                       [.contradicted, .mixed])
        XCTAssertEqual(Set(Verdict.allCases.filter(ResearchRunner.isShownToReviser)),
                       [.contradicted, .mixed, .insufficient])
    }

    /// A reviser that fences the whole answer would otherwise replace good prose with a
    /// wall of monospace — and the citation check would pass it, because a bracketed
    /// number inside a fence is code rather than a citation.
    func testAWholeAnswerWrappedInAFenceIsUnwrapped() {
        let fenced = "```markdown\nParallax is measured in arcseconds [1].\n```"
        XCTAssertEqual(ResearchRunner.unwrappingWholeAnswerFence(fenced),
                       "Parallax is measured in arcseconds [1].")
        XCTAssertEqual(ResearchRunner.unwrappingWholeAnswerFence("```\nOne\nTwo\n```"),
                       "One\nTwo")
        XCTAssertEqual(ResearchRunner.unwrappingWholeAnswerFence("```md\nText [1].\n```"),
                       "Text [1].", "`md` is the other spelling of a prose wrapper")

        // A fence naming a *code* language — unlike the `markdown` wrapper the first
        // assertion unwraps — is a real code block, and an answer that is nothing but one
        // has to survive: the reviser is told to return what it was given where the
        // findings name nothing.
        let code = "```swift\nlet x = 1\n```"
        XCTAssertEqual(ResearchRunner.unwrappingWholeAnswerFence(code), code)
        // And a fence that closes in the middle is not a wrapper at all.
        let partial = "Text.\n```\nlet x = 1\n```\nMore text."
        XCTAssertEqual(ResearchRunner.unwrappingWholeAnswerFence(partial), partial)

        // A fence with nothing between its halves unwraps to nothing, which is what
        // hands it to the emptiness guard. Left alone it was non-empty, different from
        // the draft, and cited nothing for the validator to object to — so it cleared
        // every check and replaced a read answer with two rows of backticks.
        XCTAssertEqual(ResearchRunner.unwrappingWholeAnswerFence("```\n```"), "")

        // Four backticks, which is what a model reaches for when the prose it is
        // wrapping has its own three-tick block in it — the likeliest shape of all for a
        // correction, and the one a three-tick-only reading let straight through.
        XCTAssertEqual(
            ResearchRunner.unwrappingWholeAnswerFence(
                "````markdown\nText [1].\n\n```swift\nlet x = 1\n```\n````"),
            "Text [1].\n\n```swift\nlet x = 1\n```",
            "the inner block is content, not fence")
        // A closer shorter than its opener does not close anything — it sits inside the
        // fence, which is the whole reason for opening a longer one.
        XCTAssertEqual(ResearchRunner.unwrappingWholeAnswerFence("````\nText.\n```"),
                       "````\nText.\n```")

        // CRLF, which switched the whole function off — and not for the reason it
        // looked like. A Swift `Character` is a grapheme cluster and CR-LF is one of
        // them, so splitting on the character "\n" never matched a CRLF break at all:
        // the answer arrived as a single line and the two-line guard turned the function
        // into a no-op. Splitting by `isNewline` is what fixes it; no amount of trimming
        // would have.
        XCTAssertEqual(
            ResearchRunner.unwrappingWholeAnswerFence("```markdown\r\nText [1].\r\n```"),
            "Text [1].")
        // A lone trailing CR after the closing fence is still just a line terminator.
        XCTAssertEqual(
            ResearchRunner.unwrappingWholeAnswerFence("```\r\nText [1].\r\n```\r\n"),
            "Text [1].")
        let crlfCode = "```swift\r\nlet x = 1\r\n```"
        XCTAssertEqual(ResearchRunner.unwrappingWholeAnswerFence(crlfCode), crlfCode,
                       "a code fence survives, CRLF or not")
    }

    /// The unwrapper is pinned above; this pins that the revision path still calls it.
    /// A disconnected call site would either drop a wall of monospace on the reader or
    /// discard a good rewrite, and every other test in this section would stay green —
    /// the fenced replies they use are degenerate ones that fail the emptiness guard
    /// whether they were unwrapped or not.
    func testAFencedValidRevisionIsUnwrappedAndAccepted() async {
        let transport = revisionTransport(
            verdict: "contradicted",
            answer: ["Parallax is measured in degrees [1]."],
            revision: .stream(["```markdown\nParallax is measured in arcseconds [1].\n```"]))

        let turn = await run("How is stellar parallax measured?", transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.answer, "Parallax is measured in arcseconds [1].")
        XCTAssertEqual(turn.draftAnswer, "Parallax is measured in degrees [1].")
        XCTAssertTrue(turn.notices.contains(.answerRevised), "\(turn.notices)")
    }

    /// The one-line spelling of the same degenerate reply, which unwrapping cannot see —
    /// there is no closing line to pair the opening one with — so the guard that catches
    /// it is the one asking whether anything but backticks came back.
    func testAReplyOfNothingButFenceIsNotARevision() async throws {
        let transport = revisionTransport(
            verdict: "contradicted",
            answer: ["Parallax is measured in degrees [1]."],
            revision: .stream(["```"]))

        let turn = await run("How is stellar parallax measured?", transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.answer, "Parallax is measured in degrees [1].")
        XCTAssertNil(turn.draftAnswer)
        XCTAssertTrue(turn.notices.contains(.revisionUnavailable), "\(turn.notices)")
    }

    /// Dropping every citation is the quiet half of breaking the citation rule: the prose
    /// still reads as confident and now rests on nothing, and no check above this one has
    /// a bad number to catch.
    func testARevisionThatStripsEveryCitationIsDiscarded() async throws {
        let transport = revisionTransport(
            verdict: "mixed",
            answer: ["Parallax is measured in degrees [1]."],
            revision: .stream(["Parallax is measured in arcseconds, though sources vary."]))

        let turn = await run("How is stellar parallax measured?", transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.answer, "Parallax is measured in degrees [1].")
        XCTAssertNil(turn.draftAnswer)
        XCTAssertTrue(turn.notices.contains(.revisionUnavailable), "\(turn.notices)")
    }

    /// A revision is only requested after a cited contradiction or mixed verdict. That
    /// evidence requirement belongs to the correction even when the faulty draft did
    /// not cite anything itself; otherwise an uncited draft and uncited rewrite evade
    /// the relative "did the draft lose citations?" check together.
    func testAnUncitedDraftCannotBeReplacedByAnUncitedRevision() async throws {
        for verdict in ["contradicted", "mixed"] {
            let transport = revisionTransport(
                verdict: verdict,
                answer: ["Parallax is measured in degrees."],
                revision: .stream(["Parallax is measured in arcseconds."]))

            let turn = await run("How is stellar parallax measured?", transport: transport)

            XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
            XCTAssertEqual(turn.answer, "Parallax is measured in degrees.", verdict)
            XCTAssertNil(turn.draftAnswer)
            XCTAssertTrue(turn.notices.contains(.revisionUnavailable), "\(turn.notices)")
            XCTAssertFalse(turn.notices.contains(.answerRevised))
        }
    }

    /// The common case, and the one that decides whether this stage costs a call on
    /// every turn. A `supported` finding is the check agreeing with the answer, and an
    /// `insufficient` one is usually the check agreeing with a hedge the answer prompt
    /// asked for — neither is the answer being wrong about its evidence.
    func testAnAnswerTheCheckDidNotFaultIsNeverSentBackForRevision() async throws {
        // Derived from the runner's own rule rather than listed here, so a sixth verdict
        // is covered the day it is added: whichever side of `warrantsRevision` it lands
        // on, this loop or its mirror above takes it, and it cannot fall between them.
        let accepted = Verdict.allCases
            .filter { !ResearchRunner.warrantsRevision($0) }
            .map(\.rawValue)
        // A derived loop can pass by running nothing. If every verdict came to warrant a
        // revision, the filter would empty and this test would go green while checking
        // the opposite of what it is named for.
        XCTAssertFalse(accepted.isEmpty, "no verdict is left that does not warrant a revision")
        for verdict in accepted {
            let transport = revisionTransport(
                verdict: verdict,
                answer: ["Parallax is measured in arcseconds [1]."],
                revision: nil)

            let turn = await run("How is stellar parallax measured?", transport: transport)

            XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
            XCTAssertNil(turn.draftAnswer, "\(verdict) sent the answer back for rewriting")
            XCTAssertTrue(transport.calls.allSatisfy { Self.stage(of: $0) != .revise },
                          "\(verdict) spent a model call")
            XCTAssertFalse(turn.notices.contains(.answerRevised),
                           "\(verdict) announced a revision")
        }
    }

    /// A correction that breaks the citation rule is worse than the answer it replaces,
    /// and it arrives *after* the validation the reader's trust in these numbers rests
    /// on. So it is checked before it is accepted, and dropped whole.
    func testARevisionThatBreaksTheCitationRuleIsDiscarded() async throws {
        for bad in ["Parallax is measured in arcseconds [7].",
                    "Parallax is measured in arcseconds, see https://a.example/one.",
                    "Parallax is measured in arcseconds, see //a.example.com/one.",
                    "Parallax is measured in arcseconds, see a.example.com/one.",
                    "Parallax is measured in arcseconds, see [source](/one)."] {
            let transport = revisionTransport(
                verdict: "mixed",
                answer: ["Parallax is measured in degrees [1]."],
                revision: .stream([bad]))

            let turn = await run("How is stellar parallax measured?", transport: transport)

            XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
            XCTAssertEqual(turn.answer, "Parallax is measured in degrees [1].",
                           "\(bad): a revision that broke the rule reached the screen")
            XCTAssertNil(turn.draftAnswer, "\(bad): the discarded revision replaced the draft")
            XCTAssertTrue(turn.notices.contains(.revisionUnavailable), "\(turn.notices)")
            XCTAssertFalse(turn.notices.contains(.answerRevised))
            // And the answer keeps the notices its own validation earned, rather than
            // the discarded revision's.
            XCTAssertFalse(turn.notices.contains(.invalidCitation), "\(turn.notices)")
            XCTAssertFalse(turn.notices.contains(.literalURL), "\(turn.notices)")
        }
    }

    /// The reviser reading the findings and judging that none of them warrants a change
    /// is a real answer, not a failure — and not a revision either. Nothing is said,
    /// because nothing happened.
    func testARevisionWithAnUnreadableCitationIsDroppedWhole() async {
        let draft = "Parallax is measured in degrees [1]."
        for marker in ["[9-2]", "[1-3-5]", "[1-300]", "[4321]"] {
            let revision = "Parallax is measured in arcseconds [1] \(marker)."
            let transport = revisionTransport(verdict: "mixed", answer: [draft],
                                              revision: .stream([revision]))
            let turn = await run("How is stellar parallax measured?", transport: transport)
            XCTAssertEqual(turn.answer, draft, "a valid citation must not excuse \(marker)")
            XCTAssertNil(turn.draftAnswer, marker)
            XCTAssertTrue(turn.notices.contains(.revisionUnavailable), marker)
        }
    }

    func testARevisionMentioningAYearIsAdopted() async {
        let revision = "Parallax is measured in arcseconds [1], as restated in [2023]."
        let transport = revisionTransport(verdict: "mixed",
                                          answer: ["Parallax is measured in degrees [1]."],
                                          revision: .stream([revision]))
        let turn = await run("How is stellar parallax measured?", transport: transport)
        XCTAssertEqual(turn.answer, revision)
        XCTAssertFalse(turn.notices.contains(.invalidCitation))
    }

    func testARevisionThatChangesNothingIsNotAnnouncedAsOne() async throws {
        let transport = revisionTransport(
            verdict: "mixed",
            answer: ["Parallax is measured in arcseconds [1]."],
            revision: .stream(["Parallax is measured in arcseconds [1].\n"]))

        let turn = await run("How is stellar parallax measured?", transport: transport)

        XCTAssertEqual(turn.stage, .complete, turn.failure ?? "no failure recorded")
        XCTAssertEqual(turn.answer, "Parallax is measured in arcseconds [1].")
        XCTAssertNil(turn.draftAnswer)
        XCTAssertFalse(turn.notices.contains(.answerRevised), "\(turn.notices)")
        XCTAssertFalse(turn.notices.contains(.revisionUnavailable), "\(turn.notices)")
    }

    /// The answer has been streamed, validated and read by the time this stage runs.
    /// Losing it to a rewrite that never arrived is the worst outcome available here, so
    /// a failed revision leaves the turn exactly as the assessment left it — and says so.
    func testAFailedRevisionKeepsTheAnswerAndSaysTheCorrectionDidNotLand() async throws {
        let transport = revisionTransport(
            verdict: "contradicted",
            answer: ["Parallax is measured in degrees [1]."],
            revision: .failure(ResearchError("the provider gave up")))

        let turn = await run("How is stellar parallax measured?", transport: transport)

        XCTAssertEqual(turn.stage, .complete,
                       "a failed revision must not fail the turn: "
                        + (turn.failure ?? "no failure recorded"))
        XCTAssertEqual(turn.answer, "Parallax is measured in degrees [1].")
        XCTAssertNil(turn.draftAnswer)
        XCTAssertTrue(turn.notices.contains(.revisionUnavailable), "\(turn.notices)")
        XCTAssertFalse(turn.isRevising)
        // The findings are still there: the check ran, and what it found is the reason
        // the reader is being told the correction is missing.
        XCTAssertEqual(turn.findings.count, 1)
    }
}
