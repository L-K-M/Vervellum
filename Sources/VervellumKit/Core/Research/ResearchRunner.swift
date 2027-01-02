import Foundation

/// Runs one research turn to completion. Every platform's engine drives this.
///
/// The pipeline is four calls, in this order, and the order is the design:
///
/// 1. **Plan** — a small JSON call that decides what to look up. Separating this from
///    the answer is what makes the searches deliberate rather than a keyword echo of
///    the question, and it is where the disconfirming-search instruction can bite.
/// 2. **Search** — each planned query, run against the web-search MCP server. The
///    results become a numbered source list that Vervellum, not the model, controls.
/// 3. **Answer** — a streamed call that may cite only those numbers. The user starts
///    reading within a second or two, which is the latency that actually matters.
/// 4. **Assess** — a second JSON call that grades the answer's own claims against the
///    same evidence, harder than the answer stage was asked to be.
///
/// Stage 4 runs *after* stage 3 rather than beside it, even though it does not depend
/// on the prose. Assessing the answer that was actually written is what keeps the
/// verdict table honest; assessing the evidence in parallel would produce a table that
/// quietly disagrees with the paragraph above it.
///
/// **This type is free of any UI or actor isolation, on purpose.** It reports progress
/// by handing a snapshot of the turn to `onUpdate`, which it calls from whatever thread
/// it happens to be running on. Marshalling that onto the UI thread belongs to the
/// caller, because the two platforms answer it differently: macOS hops to the main
/// dispatch queue, while a GTK application must use a GLib idle callback — its main
/// loop is not the dispatch main queue, so a `MainActor` hop there would never run.
final class ResearchRunner: ResearchRunning {

    /// Everything a run needs from the outside world, captured once so the settings
    /// cannot change halfway through a turn.
    ///
    /// It prints redacted. The note on `modelKeys` used to say "never log an
    /// `Environment`", which is a rule held by whoever remembers reading it — and this
    /// value now carries *every* configured provider's key, so the one `print` someone
    /// reaches for while a turn is failing would spill all of them at once rather than
    /// one. All three routes out are overridden, not only the debug one: `print`, string
    /// interpolation and `String(describing:)` take `description` — the interpolation in
    /// a hurried log line is what this is for — `String(reflecting:)` takes
    /// `debugDescription`, and `dump()`, a debugger and a crash reporter go round both
    /// through `Mirror`. Closing two of the three would only have moved the hole.
    ///
    /// Every *printing* path, not memory: an attached debugger reading the stored
    /// properties directly — lldb's `frame variable`, as against `po` — still sees the
    /// keys, and nothing in a value type can prevent that. The guarantee is that no
    /// rendering of this value writes a key somewhere it can be read later.
    struct Environment: CustomStringConvertible, CustomDebugStringConvertible,
                        CustomReflectable {
        var settings: ProviderSettings
        var modelKey: String?
        /// Every configured model provider's key, by profile id.
        ///
        /// A chain needs more than the selected provider's key: the point of falling
        /// back is to reach a *different* endpoint, and each has a secret slot of its
        /// own. Captured with the rest of the environment, once, so a key edited
        /// mid-turn cannot change which credential a later stage sends.
        /// - Note: every configured provider's live key, not just the selected one.
        ///   Turn diagnostics name profiles, never keys.
        var modelKeys: [UUID: String]
        var searchKey: String?
        /// Every configured search provider's key, by profile id.
        ///
        /// `deep` research asks more than one engine, and each has its own slot.
        /// Captured with the rest of the environment for the same reason `modelKeys` is:
        /// a key edited while the turn runs must not change which credential a later
        /// round sends.
        var searchKeys: [UUID: String]
        var readerKey: String?

        /// Which secrets are present, never what they are. Profile ids are safe to name
        /// — they are what the trace already uses to talk about providers — and they are
        /// what makes this description useful enough that nobody wants the real one.
        ///
        /// Fields named one by one rather than interpolating `settings`, which is the
        /// whole point and was the hole in the first version of this. `ProviderSettings`
        /// has no description of its own, so reflection would have printed every stored
        /// property — the endpoints included, and an endpoint is a URL somebody pasted.
        /// Nothing stops one carrying `?api-key=…`: the validator refuses credentials in
        /// a URL's *userinfo*, which is a different part of the address. Listing what may
        /// be shown, rather than removing what may not, also means a field added to
        /// `ProviderSettings` later cannot leak through here by default.
        var description: String {
            let ids = modelKeys.keys.map(\.uuidString).sorted().joined(separator: ", ")
            let searchIDs = searchKeys.keys.map(\.uuidString).sorted().joined(separator: ", ")
            func held(_ secret: String?) -> String { secret == nil ? "absent" : "present" }
            return "Environment(model: \(settings.modelName), "
                // The switch as well as the count. `modelChain` is the *effective* chain,
                // so five configured providers with fallback off print as `providers: 1`
                // — indistinguishable from having configured one, and "why was my spare
                // never tried" is the likeliest question this rendering has to answer.
                + "fallback: \(settings.modelFallback), "
                + "providers: \(settings.modelChain.count), modelKeys: [\(ids)], "
                + "searchKeys: [\(searchIDs)], "
                + "modelKey: \(held(modelKey)), searchKey: \(held(searchKey)), "
                + "readerKey: \(held(readerKey)))"
        }

        var debugDescription: String { description }

        /// The third way this value gets printed, and the one neither description above
        /// covers. `dump()` — and anything else built on `Mirror`, which is most of what
        /// a debugger and a crash reporter use — ignores both and walks the stored
        /// properties instead, which here means every key in the clear. Redacting the
        /// descriptions and leaving reflection alone would have moved the hole rather
        /// than closed it, so the mirror shows the same redacted line.
        var customMirror: Mirror {
            Mirror(self, children: ["description": description], displayStyle: .struct)
        }

        init(settings: ProviderSettings,
             modelKey: String?,
             searchKey: String?,
             readerKey: String? = nil,
             modelKeys: [UUID: String]? = nil,
             searchKeys: [UUID: String]? = nil) {
            self.settings = settings
            self.modelKey = modelKey
            self.searchKey = searchKey
            self.readerKey = readerKey
            // Same shape as `modelKeys` below, and for the same callers: a test or the
            // single-provider construction that knows only the selected engine still
            // gets a map with that engine's key in it rather than an empty one.
            if let searchKeys {
                self.searchKeys = searchKeys
            } else if let searchKey, let selected = settings.selectedSearch {
                self.searchKeys = [selected.id: searchKey]
            } else {
                self.searchKeys = [:]
            }
            // Callers that know only about the selected provider — the tests, and the
            // single-provider construction the Linux front end uses — still get a
            // working one-element chain rather than a chain with no key in it.
            if let modelKeys {
                self.modelKeys = modelKeys
            } else if let modelKey, let selected = settings.selectedModel {
                self.modelKeys = [selected.id: modelKey]
            } else {
                self.modelKeys = [:]
            }
        }

        /// Reads the secrets belonging to an already-captured settings value. Called at
        /// the start of a turn, on the turn's task rather than the caller's thread: on
        /// Linux each account can mean a synchronous `secret-tool` process, and a locked
        /// or slow keyring must not freeze the interface that just accepted the question.
        ///
        /// The model key comes from the *selected* provider's own account, not from a
        /// fixed one: each configured provider has a slot of its own, and reading the
        /// wrong one would send a working key to a second provider that has never seen
        /// it. It is taken back out of the chain dictionary rather than read a second
        /// time — the chain always begins with the selection, and a second lookup is a
        /// second keyring round trip that cannot return a different correct answer.
        init(settings: ProviderSettings, secrets: SecretStore) {
            let modelKeys = secrets.modelKeys(for: settings)
            let searchKeys = secrets.searchKeys(for: settings)
            self.init(settings: settings,
                      modelKey: settings.selectedModel.flatMap { modelKeys[$0.id] },
                      searchKey: settings.selectedSearch.flatMap { searchKeys[$0.id] },
                      readerKey: secrets.value(for: .readerAPIKey),
                      modelKeys: modelKeys,
                      searchKeys: searchKeys)
        }
    }

    /// The levels a turn can be asked at, and everything the reader is told about them.
    ///
    /// A type alias rather than the enum that used to be declared here: the runner takes
    /// the level as a parameter called `mode` in a dozen signatures and switches on it in
    /// a dozen more, and the name the *reader* sees is now owned by `ResearchLevel`,
    /// which also carries the labels, the command words and the generated cost lines the
    /// two front ends and the CLI all print. One type, one file, and the runner's own
    /// spelling left alone so this change stayed about the levels rather than about
    /// renaming a parameter.
    typealias Mode = ResearchLevel

    /// The most rounds of planning `deep` may run, the first included.
    ///
    /// Three, because the second round is where the gaps the first could not have known
    /// about get asked, and the third is where a gap the second opened gets closed. A
    /// fourth mostly re-asks the third in other words, and each round is
    /// `maxSearches` billed requests.
    static let maxDeepRounds = 3

    /// What the rounds have found, for the follow-up planner to read the gaps in.
    ///
    /// Titles and snippets, capped, and never page text. This goes to a call that chooses
    /// the next queries and cites nothing, so it can be as lossy as it likes — which is
    /// exactly why the *evidence* is not summarised the same way: only the answer cites,
    /// and it must have the sources themselves.
    ///
    /// Each entry keeps the turn's own source number rather than being renumbered for the
    /// digest. The planner's output feeds stages that act on sources — which page to read
    /// in full is the planned one — and a local 1…40 numbering would make those answers
    /// point at the wrong page whenever the digest starts past source 40 or a linked page
    /// took number 1.
    private static func digest(of sources: [Source]) -> String {
        // `suffix`, not `prefix`. This list is cumulative, so once several engines over
        // several rounds push it past the cap, taking from the front would show a later
        // planner the round-one material it has already planned against and hide what the
        // round before it just found — the opposite of reading the gaps.
        //
        // A fetched page is marked rather than re-summarised: the planner asks for
        // pages by number, and without the mark it cannot tell what it already has —
        // it would spend fetches re-requesting pages the turn read a round ago.
        sources.suffix(40).map { source in
            let snippet = source.snippet.prefix(200)
            let fetched = source.wasRead ? " [read]" : ""
            return "\(source.number). \(source.title)\(fetched) — \(snippet)"
        }.joined(separator: "\n")
    }

    /// The most searches one *plan* may ask for. Past three or four the marginal source
    /// rarely changes the answer.
    ///
    /// Not the same as the number of billed requests, which it used to be. A `deep` turn
    /// puts each planned search to every schema-compatible engine still answering, over
    /// as many as `maxDeepRounds` rounds. The worst-case request ceiling remains this
    /// times all configured engines times the rounds. That is the cost of a wider net and
    /// it is the reader's to choose by configuring a second engine — but it should be
    /// said plainly here rather than left for someone to discover on a metered account.
    static let maxSearches = 4

    private let environment: Environment
    private let trace: ResearchTrace
    private let transport: any HTTPTransporting
    /// How a search backend that is a *program* rather than a server is run. Held
    /// alongside the transport and for the same reason: it is the seam a test replaces to
    /// drive a whole turn without the thing on the other side existing.
    private let commandRunner: any CommandRunning
    /// The bytes behind an attachment on the turn being run.
    ///
    /// A closure rather than a store, so this file does no file IO and a test can attach
    /// an image without a directory existing. It answers nil for an attachment whose
    /// bytes are gone — a library copied without its attachments folder — and the turn
    /// carries on without the picture, saying `attachmentMissing` so the reader knows.
    ///
    /// It has no default, deliberately. A default of "no bytes, ever" would compile
    /// everywhere and leave any caller that forgot it with a build where every
    /// attachment is silently unreadable — a feature dead on arrival with one trace line
    /// to show for it. A front end with no attachments says so in one line instead.
    private let attachmentBytes: (Attachment) -> Data?

    /// The turn being run, and where to report it. Instance state rather than threaded
    /// through every stage: a runner executes exactly one turn, and passing an
    /// `inout`-taking closure down into an escaping streaming callback is not
    /// expressible without making it escape anyway.
    private var current: ResearchTurn?
    private var report: ((ResearchTurn) -> Void)?

    init(environment: Environment, trace: ResearchTrace,
         transport: any HTTPTransporting = HTTPTransport.shared,
         commandRunner: any CommandRunning = CommandRunner.shared,
         attachmentBytes: @escaping (Attachment) -> Data?) {
        self.environment = environment
        self.trace = trace
        self.transport = transport
        self.commandRunner = commandRunner
        self.attachmentBytes = attachmentBytes
    }

    // MARK: Running

    /// Runs `turn` to a terminal stage and returns it.
    ///
    /// Never throws: a failure, a cancellation and a success are all states *of the
    /// turn*, because a half-finished answer with its sources is still worth showing.
    /// `onUpdate` receives a snapshot after every mutation, including one per streamed
    /// chunk.
    func run(_ turn: ResearchTurn,
             mode: Mode,
             history: [ResearchTurn],
             onUpdate: @escaping (ResearchTurn) -> Void) async -> ResearchTurn {
        current = turn
        report = onUpdate

        do {
            try await execute(question: turn.question, mode: mode, history: history)
            update { turn in
                turn.stage = .complete
                turn.duration = Date().timeIntervalSince(turn.askedAt)
            }
        } catch {
            // Cancellation reaches here two ways: as `CancellationError` from a
            // `Task.checkCancellation()` between stages, and as `ResearchError.cancelled`
            // from the transport, because URLSession surfaces a cancelled task as
            // `URLError.cancelled` rather than as a Swift concurrency error. Both are a
            // cancellation, not a failure — reporting the second as "Research failed"
            // would blame the user's configuration for their own Stop press.
            let cancelled = error is CancellationError
                || (error as? ResearchError) == ResearchError.cancelled
                || Task.isCancelled
            if cancelled {
                update { $0.stop() }
            } else {
                trace.warn("Run failed: \(ResearchError.safeLabel(for: error))")
                update { turn in
                    turn.failure = (error as? ResearchError)?.message
                        ?? "Research failed. Check the provider settings and try again."
                    turn.stage = .failed
                    turn.duration = Date().timeIntervalSince(turn.askedAt)
                }
            }
            // A partial answer is kept on purpose — a half-written answer with its
            // sources is still worth showing — and it deserves the same scrutiny as a
            // whole one. The validation after a successful stream is never reached on
            // this path, and a direct link the model wrote in paragraph two must carry
            // its warning even if the user stopped in paragraph three.
            update { turn in
                if !turn.answer.isEmpty {
                    turn.applyCitationValidation(sourceCount: turn.sources.count)
                }
            }
        }
        let finished = current ?? turn
        current = nil
        report = nil
        return finished
    }

    /// Applies `body` to the turn and reports the result.
    private func update(_ body: (inout ResearchTurn) -> Void) {
        guard var turn = current else { return }
        body(&turn)
        current = turn
        report?(turn)
    }

    // MARK: Pipeline

    /// The current turn's attachments, split into what each stage can use: text to inline
    /// in the payload, images to hang off the user message.
    ///
    /// Done once per turn rather than per stage, because reading and base64-encoding a
    /// four-megabyte screenshot twice is two seconds of the user's turn spent producing
    /// bytes that are identical.
    ///
    /// Only counts reach the trace. A file name is the user's own text, and this log has
    /// the same rule for it as for a page's: it records shape, never content.
    ///
    /// An attachment that cannot be sent — its bytes gone, or text that no longer
    /// decodes — raises `attachmentMissing` on the turn rather than disappearing. The
    /// turn still lists it, because it is a record of what was asked; saying nothing
    /// would leave a reader with an answer that ignores a file for no visible reason.
    private func preparedAttachments() -> (payload: [[String: String]],
                                           images: [ChatCompletionsClient.ImagePart],
                                           imageNames: [String]) {
        let attachments = current?.attachments ?? []
        guard !attachments.isEmpty else { return ([], [], []) }

        var payload: [[String: String]] = []
        var images: [ChatCompletionsClient.ImagePart] = []
        var imageNames: [String] = []
        var lost: [String] = []
        for attachment in attachments {
            // Empty bytes are no more readable than bytes that are gone, and an image
            // part carrying an empty `data:` URL is a thing no provider can do anything
            // with. `Attachment.make` refuses an empty file, so this is storage that was
            // truncated rather than anything a user chose.
            guard let data = attachmentBytes(attachment), !data.isEmpty else {
                lost.append(attachment.name)
                continue
            }
            switch attachment.kind {
            case .image:
                images.append(ChatCompletionsClient.ImagePart(
                    mediaType: attachment.mediaType, base64: data.base64EncodedString()))
                // Kept beside the bytes because a provider without eyes needs the *name*
                // and nothing else: an image that cannot be sent has to be named to the
                // model as unavailable, exactly as a lost one is.
                imageNames.append(attachment.name)
                // And named when it *is* sent, which was the asymmetry: a withheld
                // image was announced by name while a delivered one arrived as
                // anonymous pixels. A question is written about files the way the user
                // sees them — "compare a.png and b.png", "the top left of the second
                // screenshot" — and with four allowed per question, a model given
                // pictures in order and no names cannot resolve either one.
                //
                // `sent` rather than a bare entry, so the withheld merges below can tell
                // the two apart and never list one image as both sent and unavailable.
                payload.append(["name": attachment.name, "sent": "yes"])
            case .text:
                // Re-decoded rather than trusted: the record says what the bytes were
                // when they were stored, and the bytes are what is being sent now. A
                // file that no longer decodes counts as lost, for the same reason bytes
                // that are gone do — it is not being sent, and the reader has to know.
                if let text = Attachment.text(from: data) {
                    payload.append(["name": attachment.name, "text": text])
                } else {
                    lost.append(attachment.name)
                }
            case .other:
                // A kind a later build wrote. Nothing here knows how to send it, which
                // is a thing the reader has to be told rather than a thing to guess at.
                lost.append(attachment.name)
            }
        }
        // The model is told which names did not make it, not only the reader. Without
        // this it sees one of two attachments and has no idea the other existed, and the
        // answer prompt's rule about an attachment that is not present has nothing to
        // fire on. `unavailable` rather than an absent entry, because "there was a file
        // called this and you cannot see it" is the fact worth carrying.
        for name in lost { payload.append(["name": name, "unavailable": "yes"]) }
        // The per-file cap counts characters, not bytes and not the question's total:
        // four files at that cap can exceed the whole context ceiling by themselves,
        // and the planning call would fail before a search ever runs. Trim the longest
        // entries until the payload fits, with the same visible `\n[…]` marker one long
        // file already gets, and say so on the turn.
        let capped = ResearchContext.cappingAttachmentText(
            payload, to: ResearchContext.maxAttachmentPayloadBytes)
        if capped.changed { update { $0.addNotice(.attachmentTrimmed) } }
        payload = capped.payload
        // Counted, not derived. `payload.count - lost.count` was right only because the
        // loop above appends the lost names into `payload`, and nothing said so — a
        // third kind of entry would have made the log quietly wrong, in the one place
        // somebody looks to find out why their file was ignored.
        let sentText = payload.filter { $0["text"] != nil }.count
        trace.log("Attachments: \(images.count) image(s), \(sentText) text file(s)"
                  + (lost.isEmpty ? "" : ", \(lost.count) that could not be sent"))
        if !lost.isEmpty { update { $0.addNotice(.attachmentMissing) } }
        return (payload, images, imageNames)
    }

    /// The `extra` for an attempt that will carry no images: every picture named as
    /// unavailable rather than as sent.
    ///
    /// One function rather than three copies, because it encodes a policy and not a
    /// shape. The sent markers come off first — this payload belongs to a request with
    /// no image parts in it, so each one is about to be listed the other way, and a file
    /// named twice with opposite answers is worse than one named neither way. Spelled
    /// out three times, an edit to either marker that reached two sites would leave the
    /// third quietly telling the model something else.
    private static func namingImagesUnavailable(
        _ base: [String: Any],
        _ attachments: (payload: [[String: String]],
                        images: [ChatCompletionsClient.ImagePart],
                        imageNames: [String])) -> [String: Any] {
        base.merging([
            "attachments": attachments.payload.filter { $0["sent"] == nil }
                + attachments.imageNames.map { ["name": $0, "unavailable": "yes"] },
        ]) { _, new in new }
    }

    private func execute(question: String, mode: Mode, history: [ResearchTurn]) async throws {
        let settings = environment.settings
        let problems = settings.problems(hasModelKey: environment.modelKey != nil,
                                         hasSearchKey: environment.searchKey != nil,
                                         requiresSearch: mode.searches)
        guard problems.isEmpty else {
            throw ResearchError("Vervellum is not configured yet. " + problems.joined(separator: " "))
        }
        guard ProviderSettings.chatCompletionsURL(from: settings.modelEndpoint) != nil else {
            throw ResearchError("The model endpoint is not a usable URL. Check the provider settings.")
        }

        // Every model call this turn makes goes through the chain, which is the selected
        // provider alone when fallback is off — the gate is in `ProviderSettings`, where
        // `modelChain` collapses to `[selected]`, and it is named here because a reader
        // otherwise has to open another file to be sure the off switch is wired to
        // anything. A switch renames the turn's model and posts a notice, so the
        // attribution shown to the reader is always the provider that actually produced
        // the words.
        let chain = ModelChain(profiles: settings.modelChain, keys: environment.modelKeys,
                               trace: trace, transport: transport)
        // Nothing is hooked here. Both halves of what the reader is told — the name on
        // the turn and the note explaining it — are settled after the stage that produced
        // the words, because both are statements about the answer. A turn whose answer
        // streamed from the selection can still fall through for the assessment, and a
        // notice fired there would say "the next provider answered instead" over an
        // answer the badge correctly credits to the selection. So the chain is asked who
        // answered, at the one moment the question has a right answer, rather than
        // announcing every provider it starts.
        let today = ResearchContext.todayString()

        trace.log("Turn started mode=\(mode.traceName) history=\(history.count)")
        let attachments = preparedAttachments()

        if mode == .direct {
            try await answerDirectly(chain: chain, question: question, history: history,
                                     today: today, attachments: attachments)
            return
        }

        // 1 — connect to search first. A missing or rejected search key should fail
        // before the (billable, slower) planning call, not after it.
        //
        // Which backend that is comes from the selected search provider: an MCP server
        // that advertises its own tool, a SearXNG instance answering its JSON API
        // directly, or the Kagi command-line tool on this machine. Everything below this
        // line is written against `SearchBackend` and does not know which — the planner
        // writes arguments against whatever schema was advertised, and
        // `EvidenceExtractor` walks any result shape.
        guard let searchProfile = settings.selectedSearch else {
            throw ResearchError("No web-search provider is configured. Check the provider settings.")
        }
        update { $0.stage = .planning }
        let search = try SearchBackendFactory.make(profile: searchProfile,
                                                  apiKey: environment.searchKey,
                                                  trace: trace, transport: transport,
                                                  commandRunner: commandRunner)
        try await search.connect()
        try Task.checkCancellation()

        // The selected engine, and for `deep` every other configured one behind it.
        //
        // The selected engine still throws when it cannot be built or connected, in every
        // mode: a turn whose chosen engine is misconfigured should say so rather than
        // quietly research with somebody else. The extras are best effort — the posture
        // `ModelChain` takes toward a half-configured provider — because adding a second
        // engine must not be able to break a turn the first can serve alone.
        //
        // Worth having because two engines disagree. Different indexes and different
        // ranking mean different top results, and for a question worth several rounds the
        // disagreement is most of what the second engine is for. Overlap costs nothing:
        // `EvidenceExtractor.sources` deduplicates by URL across everything it is handed,
        // and it is handed every round's results at once.
        var engines: [SearchBackend] = [search]
        if mode == .deep {
            for profile in settings.searchProfiles where profile.id != searchProfile.id {
                do {
                    let spare = try SearchBackendFactory.make(
                        profile: profile, apiKey: environment.searchKeys[profile.id],
                        trace: trace, transport: transport, commandRunner: commandRunner)
                    try await spare.connect()
                    engines.append(spare)
                } catch is CancellationError {
                    throw ResearchError.cancelled
                } catch let error as ResearchError where error == .cancelled {
                    throw error
                } catch {
                    // Everything else, not only `ResearchError`. The comment above promises
                    // a spare cannot break a turn the selected engine can serve alone, and
                    // a catch narrowed to one error type does not keep that promise: the
                    // transport is entitled to throw `URLError` and the chain's own
                    // fallback code already says in as many words that a non-`ResearchError`
                    // can reach it. Only a Stop propagates.
                    let reason = ResearchError.disclosedSearchFailure(error)
                    // The type name beside the safe sentence: the trace is Vervellum's
                    // own channel, and "URLError" versus something else is the one
                    // diagnostic the fixed sentence cannot carry. It is `safeLabel`
                    // — a type name, never a foreign description — so the rule that
                    // provider text stays out of the log still holds.
                    let detail = error is ResearchError
                        ? "" : " (\(ResearchError.safeLabel(for: error)))"
                    trace.warn("Search engine \(profile.displayName) is not usable: "
                               + "\(reason)\(detail)")
                }
                try Task.checkCancellation()
            }
            trace.log("Deep research over \(engines.count) search engine(s)")
        }

        // 1b — read what the question linked to, before anything is planned.
        //
        // Before the planner, not alongside the search results, because a link the user
        // pasted is not a candidate source — it is part of the question. What the page
        // says changes which searches are worth running: "is this benchmark sound?"
        // cannot be planned until the benchmark has been read. Reading it afterwards
        // would spend the whole search budget on the guesses a planner makes when it
        // has only the URL to go on.
        let (linked, linkedAttempts) = await readLinkedPages(in: question, settings: settings)
        // Reading three pages can take most of a minute at the per-page timeout, and
        // `PageReading.read` does not throw — so a Stop pressed during it is noticed
        // here rather than after a planning call the user has already cancelled.
        try Task.checkCancellation()

        // 2 — gather evidence. Two paths share everything from here on: the staged
        // pipeline (`research`, `deep`) plans once and, in deep mode, follows up in
        // rounds; the agent loop interleaves planning with searching and reading under
        // its own budget. Both leave their findings in this same state, and the tail
        // below answers over it — the citation rule, the check and the revision are
        // gathering-agnostic on purpose.
        //
        // `pageBudget` is the turn's whole page allowance, spent as either path asks
        // for pages: the question's links already came off it, and the staged path's
        // final fill backstops what its rounds did not name. `plannedReads` holds
        // pages asked for by number, keyed by source number rather than attached,
        // because `combined` rebuilds the source list and anything attached earlier
        // would be discarded by the next rebuild.
        var allSearches: [PlannedSearch] = []
        var plannedReads: [Int: String] = [:]
        // The context ceiling is shared by every stage, and the evidence ceilings above
        // were sized against it as though evidence were the only variable. Two other
        // things ride in those payloads: the attachment text (capped, but still there)
        // and, for the assessment, the streamed answer. Charge both before any
        // gathering, so the limit the rounds, the agent loop and the regather compare
        // against is one the answer and the check can actually fit inside.
        let fixedContent = ResearchContext.measure([
            "question": question, "today": today, "reading": "",
            "searches_run": [[String: Any]](), "highest_source_number": 0,
            "attachments": attachments.payload,
        ] as [String: Any])
        let evidenceLimit = ResearchContext.evidenceLimit(
            baseLimit: mode == .research ? ResearchContext.maxEvidenceCharacters
                                         : ResearchContext.maxDeepEvidenceCharacters,
            fixedContentBytes: fixedContent)
        // Clamped at zero: `prefix` traps on a negative count, and a turn whose links
        // spent the whole allowance has simply none left, which is different from
        // owing one.
        var pageBudget = max(0, (mode == .research ? PageReaderFactory.maxPages
                                                  : PageReaderFactory.maxDeepPages) - linkedAttempts)
        var searchState = SearchRoundState()
        var reading = ""
        var subquestions: [String] = []

        if mode == .agent {
            switch try await agentLoop(
                question: question, history: history, today: today, chain: chain,
                search: search, settings: settings, engines: &engines, linked: linked,
                evidenceLimit: evidenceLimit, pageBudget: &pageBudget,
                plannedReads: &plannedReads, allSearches: &allSearches,
                searchState: &searchState, attachments: attachments) {
            case .gathered(let loopReading):
                reading = loopReading
            case .nothingToGather:
                // The loop's own decision that the question needs no evidence — the
                // same honour as the staged planner's, and the same badge.
                trace.log("The agent loop chose to answer without evidence")
                update {
                    $0.addNotice(.noEvidence)
                    if $0.reading.isEmpty {
                        $0.reading = "The loop decided this question needs no web evidence."
                    }
                }
                try await answerDirectly(chain: chain, question: question, history: history,
                                         today: today, attachments: attachments)
                return
            }
        } else if let staged = try await stagedGathering(
            mode: mode, question: question, history: history, today: today, chain: chain,
            search: search, settings: settings, engines: &engines, linked: linked,
            attachments: attachments, evidenceLimit: evidenceLimit,
            pageBudget: &pageBudget, plannedReads: &plannedReads,
            allSearches: &allSearches, searchState: &searchState) {
            reading = staged.reading
            subquestions = staged.subquestions
        } else {
            // The staged planner answered without evidence inside `stagedGathering`.
            return
        }
        try Task.checkCancellation()

        var harvested = Self.combined(linked: linked, results: searchState.rawResults)
        // The pages the rounds asked for, attached after the last rebuild of the list.
        // Keyed by the stable number the digest showed the planner — which is why the
        // numbering may not shift between rounds: a renumbered list would attach a
        // decisive page to the wrong source.
        harvested = Self.applyingReads(plannedReads, to: harvested)
        let plannedReadCount = plannedReads.values.filter { !$0.isEmpty }.count

        // 3b — read the pages behind the top sources, if the user asked for that.
        //
        // This is the backstop, not the primary mechanism: in a deep turn the rounds
        // have already spent the same allowance on pages they judged decisive, and what
        // is left fills in rank order. The agent loop skips it by design — reading on
        // demand was its whole job, and a rank-order fill afterwards would spend what
        // the loop chose to save. Before the budget, not after: what the model is
        // shown has to be decided with the page text in hand, or a page would be
        // fetched and then silently dropped. Still inside the searching stage — see
        // `ResearchTurn.runningProgressLabel` for why this does not get a
        // `ResearchStage` case of its own.
        // What the links already spent comes off the turn's page budget rather than
        // being added to it: the allowance is a statement about one turn's requests
        // and context, and it does not stop being true because the pages were chosen
        // by the user instead of by relevance.
        //
        // Spent by the *attempts*, not by the reads. A link that would not load still
        // sent a request and still reached a host, so charging only the successes would
        // let three dead links buy three more fetches — the ceiling saying one thing and
        // the turn doing another. `alreadyRead` stays the successes, because it answers a
        // different question: whether this turn has any page text at all, which is what
        // the `noPagesRead` notice is about.
        if mode != .agent {
            // The fill's spend comes off the budget the regather round will see: it
            // is the same turn-wide allowance, and a round handed an already-spent
            // remainder would re-spend it.
            let attemptedBeforeFill = current?.pagesAttempted ?? 0
            harvested = await readPages(harvested,
                                        settings: settings,
                                        budget: pageBudget,
                                        alreadyRead: linked.count + plannedReadCount)
            if let turn = current {
                pageBudget = max(0, pageBudget - (turn.pagesAttempted - attemptedBeforeFill))
            }
        }
        try Task.checkCancellation()

        // Trimmed to what fits the evidence budget *before* it becomes the turn's source
        // list. The model is only shown the kept prefix, so a turn that recorded the
        // full list would validate the answer's citations against sources the model
        // never saw, and would offer the reader a source list the answer could not have
        // used.
        let (assembled, droppedSources, withheldPageText) = ResearchContext.evidence(
            from: harvested, limit: evidenceLimit)
        var evidence = assembled
        var sources = Array(harvested.prefix(evidence.count))
        // A page that did not fit is cleared from the source too, so the list the reader
        // sees and the evidence the model saw agree about which pages were read.
        for index in sources.indices where withheldPageText.contains(sources[index].number) {
            sources[index].fullText = nil
        }
        let kept = sources
        update { turn in
            turn.sources = kept
            turn.pagesRead = kept.filter { $0.wasRead }.count
        }
        if droppedSources > 0 {
            trace.log("Evidence budget dropped \(droppedSources) sources")
            update { $0.addNotice(.evidenceTrimmed) }
        }
        if !withheldPageText.isEmpty {
            trace.log("Evidence budget withheld \(withheldPageText.count) page texts")
            update { $0.addNotice(.pageTextTrimmed) }
        }
        trace.log("Evidence: \(sources.count) sources from \(searchState.rawResults.count) results")

        guard !sources.isEmpty else {
            // Two different situations used to share one message that blamed the
            // question for both. Say which it was: the searches themselves failed, or the
            // server answered and nothing usable came back.
            if searchState.rawResults.isEmpty, let reason = searchState.searchFailures.first {
                throw ResearchError("Every web search failed. " + reason)
            }
            throw ResearchError(
                "The web search returned no usable sources for this question. Try rephrasing "
                + "it, or use /\(ResearchLevel.direct.command) to answer without evidence.")
        }
        try Task.checkCancellation()

        // 4 — answer, streamed.
        update { $0.stage = .answering }
        let searchesRun: [[String: String]] = allSearches.map {
            ["purpose": $0.purpose, "query": $0.displayQuery]
        }
        var answerExtra: [String: Any] = [
            "reading": reading,
            "searches_run": searchesRun,
            "evidence": evidence,
            "highest_source_number": evidence.compactMap { $0["number"] as? Int }.max() ?? 0,
        ]
        // One gate for both the prompt and the payload key: the structured answer
        // prompt promises a "subquestions" list, and a payload without one under
        // that prompt is a promise broken at the reader's expense.
        let structuredAnswer = mode == .deep && !subquestions.isEmpty
        let answerPrompt = structuredAnswer ? ResearchPrompts.answerDeep
                                            : ResearchPrompts.answer
        if structuredAnswer {
            answerExtra["subquestions"] = subquestions
        }
        if !attachments.payload.isEmpty { answerExtra["attachments"] = attachments.payload }
        var answer = try await streamAnswer(chain: chain, prompt: answerPrompt,
                                            answerExtra: answerExtra, question: question,
                                            history: history, today: today,
                                            attachments: attachments)
        recordAnsweringModel(from: chain)
        // The same validation answers two questions: whether the citations are
        // honest, and whether the evidence is a monoculture. Two citations to one
        // website are not two independent witnesses, and nothing else on the turn
        // says so. It is a property of the evidence, not a verdict on the answer.
        //
        // Here rather than inside `applyCitationValidation`, which also runs at
        // load (`finishInterruptedTurns`) and on a cancelled partial answer: those
        // paths would stamp the cue onto a stored turn on every launch, or onto a
        // answer the reader stopped mid-sentence.
        update { turn in
            let validation = turn.applyCitationValidation(sourceCount: sources.count)
            turn.refreshSingleDomainNotice(using: validation)
        }
        try Task.checkCancellation()

        // 5 — assess.
        update { $0.stage = .assessing }
        // A failure here must not fail the turn — see `assess` for why. What it costs
        // is the findings, and the turn says so rather than pretending nothing was
        // checked.
        guard let firstAssessment = try await assess(answer: answer, evidence: evidence,
                                                     reading: reading, question: question,
                                                     history: history, today: today,
                                                     sourceCount: sources.count, chain: chain)
        else {
            update { $0.addNotice(.assessmentUnavailable) }
            return
        }
        var assessment = firstAssessment
        update { turn in
            turn.findings = assessment.findings
            turn.limitations = assessment.limitations
            turn.followups = assessment.followups
            for notice in assessment.notices { turn.addNotice(notice) }
        }
        try Task.checkCancellation()

        // 5b — regather, deep mode only: when the check could not settle something, go
        // back for the evidence that would settle it, exactly once. Atomic: it adopts
        // its second answer, second check and enlarged source list only when all three
        // exist, and any failure leaves the turn exactly as the first check left it.
        if mode == .deep,
           assessment.findings.contains(where: { $0.verdict == .insufficient }),
           !engines.isEmpty,
           let regathered = try await regather(
               insufficient: assessment.findings.filter { $0.verdict == .insufficient },
               followups: assessment.followups,
               question: question, history: history, today: today, chain: chain,
               settings: settings, engines: engines, linked: linked,
               plannedReads: &plannedReads, pageBudget: pageBudget,
               answerPrompt: answerPrompt, answerExtra: answerExtra,
               attachments: attachments, evidenceLimit: evidenceLimit,
               currentAnswer: answer, currentSources: sources,
               reading: reading,
               searchState: &searchState) {
            answer = regathered.answer
            sources = regathered.sources
            evidence = regathered.evidence
            assessment = regathered.assessment
        }

        // 6 — revise, only when the check found something worth correcting. After a
        // regather these are the second check's findings and the second answer; the
        // ordering rule is unchanged — the correction is made against a check that
        // has actually run.
        try await revise(answer: answer, findings: assessment.findings, evidence: evidence,
                         sources: sources, question: question, history: history,
                         today: today, reading: reading, chain: chain)
    }

    // MARK: Staged gathering

    /// The staged gathering path: one plan, its searches, and `deep` mode's follow-up
    /// rounds. The agent loop is the other gathering path; both leave their findings in
    /// the shared state and the tail in `execute` answers over it.
    ///
    /// Returns the reading and the sub-questions the answer is structured by, or nil
    /// when the planner decided the question needs no evidence at all and the turn has
    /// already answered without it — the caller treats nil as "finished, stop here".
    private func stagedGathering(mode: Mode,
                                 question: String,
                                 history: [ResearchTurn],
                                 today: String,
                                 chain: ModelChain,
                                 search: SearchBackend,
                                 settings: ProviderSettings,
                                 engines: inout [SearchBackend],
                                 linked: [Source],
                                 attachments: (payload: [[String: String]],
                                               images: [ChatCompletionsClient.ImagePart],
                                               imageNames: [String]),
                                 evidenceLimit: Int,
                                 pageBudget: inout Int,
                                 plannedReads: inout [Int: String],
                                 allSearches: inout [PlannedSearch],
                                 searchState: inout SearchRoundState)
        async throws -> (reading: String, subquestions: [String])? {
        // 2 — plan.
        var planExtra: [String: Any] = ["search_tool": search.toolDescriptor]
        // The whole text, not an excerpt as `linked_pages` gets. A linked page is
        // arbitrarily long and was fetched on the model's behalf; an attachment was
        // already truncated to `maxTextCharacters` when it was stored, and it is usually
        // the thing the question is *about* — a planner given half a log plans searches
        // for the half it saw.
        if !attachments.payload.isEmpty { planExtra["attachments"] = attachments.payload }
        if !linked.isEmpty {
            // Excerpts, not the pages. This call chooses queries and cites nothing, so
            // it needs to know what each page is about rather than what it says in full
            // — the same division the `deep` follow-up planner already makes. The whole
            // text goes to the answer, which is the call that may cite it.
            planExtra["linked_pages"] = linked.map { source in
                [
                    "number": source.number,
                    "url": source.url,
                    "title": source.title,
                    "excerpt": ResearchContext.shorten(source.fullText ?? "",
                                                       to: Self.linkedExcerptCharacters),
                ]
            }
        }
        let planContext = ResearchContext.assemble(
            question: question, history: history, today: today, extra: planExtra)
        if planContext.trimmed { update { $0.addNotice(.contextTrimmed) } }

        // Parsed *inside* the chain, not after it. A provider that answers with valid
        // JSON in the wrong shape has failed at the same job as one that answers with
        // no JSON at all, and only the second was worth another provider while the
        // first killed the turn. `PlanParser`'s own messages give the game away — "Try
        // again or choose another model" is the advice the chain exists to take.
        let planImages = attachments.images
        // The second payload for a planner with no eyes, built exactly as the answer
        // stage builds its own. This used to argue the other way — that naming a picture
        // the provider was not sent would be "a sentence about something that is not
        // there" — and the answer stage settles that argument against it. A question
        // *about* a screenshot, planned by a model with no screenshot and nothing saying
        // one was meant to be there, is planned from the words alone; being told the
        // picture exists and is unavailable is what lets it plan around the fact.
        let withheldPlanContext = planImages.isEmpty ? nil : ResearchContext.assemble(
            question: question, history: history, today: today,
            extra: Self.namingImagesUnavailable(planExtra, attachments))
        // Recorded, not logged, inside the closure: the closure runs once per provider
        // attempt, so a chain falling back through two providers without eyes wrote the
        // line twice and made one decision look like two. Same shape as the answer
        // stage's `sentImages`, which is where the pattern came from.
        var sentPlanImages = false
        let plan = try await chain.perform("Plan") { chat in
            // The planner is shown the picture when the provider can take one: an image
            // is very often what the question is *about*, and planning searches from the
            // words alone is the commonest way to search for the wrong thing.
            let images = chat.imagesWillBeSent ? planImages : []
            let object = try await chat.completeJSON(
                system: ResearchPrompts.plan(maxSearches: Self.maxSearches, today: today,
                                             hasLinkedPages: !linked.isEmpty,
                                             // `planImages`, not `images`: the turn
                                             // either carries attachments or it does
                                             // not, and which provider this attempt
                                             // reached does not change that. The payload
                                             // below says which of them actually came.
                                             hasAttachments: !planImages.isEmpty
                                                 || !attachments.payload.isEmpty),
                payload: images.isEmpty ? (withheldPlanContext ?? planContext).payload
                                        : planContext.payload,
                withoutImages: images.isEmpty ? nil : withheldPlanContext?.payload,
                label: "Plan", images: images)
            // Read after the call, not before: the provider may have refused the picture
            // and been sent the question without it, which is what `withheldImages`
            // records. Set before the call, this said "sent" for an image the endpoint
            // had just rejected.
            sentPlanImages = !images.isEmpty && !chat.withheldImages
            return try PlanParser.parse(object, maxSearches: Self.maxSearches)
        }
        // Said in the trace, because the turn's own notice is raised by the answer stage:
        // a plan made without the screenshot, on a chain that fell back to a provider
        // with no eyes, otherwise looks in the log exactly like a plan made with it.
        // The withheld payload is a superset of the ordinary one — the same evidence
        // plus an entry naming each picture — so it can trip the trimming budget where
        // the ordinary one did not, and the notice belongs to whichever payload actually
        // went. `addNotice` refuses a duplicate, so a retry that trims twice says it once.
        if !sentPlanImages, withheldPlanContext?.trimmed == true {
            update { $0.addNotice(.contextTrimmed) }
        }
        if !planImages.isEmpty, !sentPlanImages {
            trace.log("Plan: \(planImages.count) image(s) withheld — "
                      + "this provider is not being sent images")
        }
        update { turn in
            turn.reading = plan.reading
            turn.searches = plan.searches
        }
        trace.log("Plan: \(plan.searches.count) searches")
        try Task.checkCancellation()

        // The first plan's decomposition, snapshotted: everything downstream — the
        // rounds' planning target and the answer's section spine — reads this
        // constant, so no later refactor that rebinds `plan` mid-loop can quietly
        // restructure the answer under the reader. Follow-ups may echo a
        // `subquestions` key; their echo is parsed and ignored.
        let firstSubquestions = plan.subquestions

        // The planner is allowed to decide that a question needs no evidence — a
        // definition, a calculation, a transformation of text the user supplied — and
        // `PlanParser` preserves that as an empty list rather than an error. Honour it:
        // answer from the model alone, badged exactly as a no-search turn is, instead of failing
        // the turn with "no sources were found" for a question that never asked for any.
        // The reading stays on the turn, because it is where the planner says why.
        if plan.searches.isEmpty, linked.isEmpty {
            trace.log("Plan asked for no searches; answering without evidence")
            update { turn in
                turn.addNotice(.noEvidence)
                // The reading is what tells a reader why nothing was searched on a turn
                // that carries the same no-evidence badge a no-search turn does. It used
                // to be load-bearing beyond that — the only thing separating the two
                // cases, and so what kept Retry from re-asking this turn without a
                // planner the user never opted out of — but the turn now records the
                // level it was asked at, and `wasAskedDirectly` reads that instead. It is
                // still written here, and still matters for a thread saved before levels
                // existed: `ResearchTurn`'s decoder falls back to exactly this
                // discrimination when a document carries no level.
                if turn.reading.isEmpty {
                    turn.reading = "The planner decided this question needs no web evidence."
                }
            }
            try await answerDirectly(chain: chain, question: question, history: history,
                                     today: today, attachments: attachments)
            return nil
        }
        if plan.searches.isEmpty {
            // The other half of that branch: a plan with no searches and a question that
            // carried links is not an unsourced turn — it is "read this and tell me",
            // which the linked pages answer on their own. It keeps the evidence path so
            // the answer is written over numbered sources it can cite, rather than being
            // badged `noEvidence` over pages Vervellum actually read.
            trace.log("Plan asked for no searches; answering from the linked page(s)")
        }

        // 3 — search. Stateless engines answer every compatible (query, engine) pair
        // concurrently — deep mode multiplies searches by compatible engines by rounds, and
        // serialising that is latency bought with nothing. Stateful backends (an MCP
        // session is one JSON-RPC id sequence over one connection) stay serial: the
        // protocol documents no other shape.
        update { $0.stage = .searching }
        engines = try await runSearches(plan.searches, across: engines,
                                        plannedAgainst: search,
                                        mode: mode, state: &searchState)
        allSearches = plan.searches

        // 3a — later rounds, `deep` only. Each reads what is on the table and asks for
        // what the first round could not have known was missing, because the gap does not
        // exist until something has been looked up.
        //
        // Evidence is carried whole between rounds rather than summarised. The answer may
        // cite only the numbered sources this turn collected, so a digest would buy room
        // by dissolving the very things the citations point at. Rounds stop as the budget
        // fills instead — and the budget is asked with the same trimmer that will decide
        // what the answer sees, rather than a second rule that could disagree with it.
        // The follow-up *planner* is given a digest, which is a different matter: it
        // chooses queries and never cites.
        // `maxDeepRounds > 1` before the range: `2...1` is a runtime trap rather than an
        // empty loop, so setting the ceiling to one round would crash every deep turn
        // instead of quietly doing one. The constant is meant to be tuneable.
        if mode == .deep, !engines.isEmpty, Self.maxDeepRounds > 1 {
            for round in 2...Self.maxDeepRounds {
                try Task.checkCancellation()
                // The reads attached: the budget check must count what they cost, and
                // the digest must mark them, or the planner asks for the same page again.
                let soFar = Self.applyingReads(plannedReads,
                                               to: Self.combined(linked: linked,
                                                                 results: searchState.rawResults))
                guard ResearchContext.evidence(from: soFar, limit: evidenceLimit).dropped == 0 else {
                    trace.log("Round \(round) not run: the evidence budget is already full")
                    break
                }

                update { $0.stage = .planning }
                var followExtra: [String: Any] = ["search_tool": search.toolDescriptor,
                                                  "found": Self.digest(of: soFar)]
                if !searchState.failedQueries.isEmpty {
                    followExtra["failed_queries"] = searchState.failedQueries
                }
                // Stated even at zero: a planner that can see the reads are spent
                // stops asking for them, where an absent key leaves it guessing —
                // and guessing costs a round.
                followExtra["read_budget"] = pageBudget
                // The first plan's decomposition, so the round plans against the
                // sub-questions the evidence leaves open rather than re-deriving a
                // map of the question from snippets.
                if !firstSubquestions.isEmpty {
                    followExtra["subquestions"] = firstSubquestions
                }
                let followContext = ResearchContext.assemble(
                    question: question, history: history, today: today, extra: followExtra)
                // `try?`, because a later round failing to plan is not a reason to lose
                // the turn. Everything gathered so far is still good evidence and still
                // answers the question; the rounds are an improvement on one pass, not a
                // precondition for any answer at all. The loop already treats an *empty*
                // plan as a clean stop, and an unparseable one had no such courtesy — so
                // a malformed reply on round three discarded two rounds of billed
                // searches, which is the most expensive way this feature could fail.
                let follow = try? await chain.perform("Plan \(round)") { chat in
                    let object = try await chat.completeJSON(
                        system: ResearchPrompts.deepFollowUp(maxSearches: Self.maxSearches,
                                                             today: today,
                                                             round: round,
                                                             of: Self.maxDeepRounds),
                        payload: followContext.payload, label: "Plan \(round)")
                    return try PlanParser.parse(object, maxSearches: Self.maxSearches)
                }
                // Before the guard, because `try?` swallows the cancellation too: a Stop
                // during planning must end the turn rather than quietly settle for the
                // evidence already in hand.
                try Task.checkCancellation()
                guard let follow else {
                    trace.warn("Round \(round) could not be planned; "
                               + "answering from the evidence already gathered")
                    break
                }

                // Read requests come before the empty-plan stop: "nothing left to
                // search, but page 7 is decisive and I have only its snippet" is a
                // legitimate end state, and the round's fetch is the only chance to
                // honour it.
                if !follow.readRequests.isEmpty {
                    if pageBudget > 0 {
                        // Reads applied, so `readableTargets` sees pages earlier
                        // rounds fetched as read: a repeated request for a page the
                        // turn already holds must not be re-fetched — and re-charged —
                        // in a slot a new page could have used. The digest's [read]
                        // mark asks the planner not to repeat itself; this is what
                        // enforces it when it does anyway.
                        let candidates = Self.applyingReads(
                            plannedReads,
                            to: Self.combined(linked: linked,
                                              results: searchState.rawResults))
                        let (texts, spent) = await readPlannedPages(
                            follow.readRequests, in: candidates,
                            settings: settings, budget: pageBudget)
                        pageBudget -= spent
                        // Empties are skipped rather than merged away: Dictionary.merge's
                        // combining closure only fires for keys that already exist, so
                        // an empty value for a NEW page would sail straight in — and a
                        // page recorded as read on a failed fetch is budget spent for
                        // nothing, with the digest marking it so no round retries it.
                        for (number, text) in texts where !text.isEmpty {
                            plannedReads[number] = text
                        }
                    } else {
                        // Said rather than silently skipped: the round still runs its
                        // searches — only its fetches are gone — and the trace is
                        // where the difference lands.
                        trace.log("Round asked for \(follow.readRequests.count) page(s); "
                                  + "the page budget is spent")
                    }
                }

                // An empty plan is the documented way to stop, not a failure: a round with
                // nothing left worth asking should say so rather than fill its quota.
                guard !follow.searches.isEmpty else {
                    trace.log("Round \(round) found nothing left to ask; stopping")
                    break
                }

                allSearches += follow.searches
                // The reader sees every round's searches, not just the first plan's:
                // `searchesCompleted` counts against this list, and a list that stopped
                // growing would leave the progress label counting past its own total.
                update { $0.searches = allSearches }
                update { $0.stage = .searching }
                engines = try await runSearches(follow.searches, across: engines,
                                                 plannedAgainst: search,
                                                 mode: mode, state: &searchState)
                if engines.isEmpty {
                    trace.warn("No search engine is still answering; stopping the rounds")
                    break
                }
            }
        }

        return (reading: plan.reading, subquestions: firstSubquestions)
    }

    // MARK: Agent loop

    /// The outcome of an agent loop: evidence to answer over, or the loop's own
    /// decision that the question needs none.
    private enum LoopOutcome {
        case gathered(reading: String)
        case nothingToGather
    }

    /// The most steps the agent loop may take, search or read alike. Sixteen bounds a
    /// read-heavy loop (reads are cheap in billed requests but not in wall clock);
    /// a search-heavy loop hits the search cap first, with steps to spare for the
    /// reads and the stop.
    static let maxAgentSteps = 16
    /// The most searches the agent loop may run across the whole turn. The same
    /// ceiling as the staged pipeline's worst case (4 × 3 rounds) — reacting to
    /// results may find more to react to, but an unbounded loop is the one thing
    /// this architecture exists not to be.
    static let maxAgentSearches = 12

    /// The agentic gathering path: the model chooses one action at a time — search,
    /// read, or stop — and sees what each action produced before choosing the next.
    ///
    /// This is the loop the field converged on: reacting to actual results beats
    /// planning against a digest, because the gap does not exist until something has
    /// been looked up. Vervellum's version keeps everything the staged pipeline
    /// guarantees — the numbered source list is still Vervellum's, the pages are
    /// still fetched by it, nothing the model writes becomes a command, and the
    /// answer/assess/revise tail is shared untouched. Only *who decides the next
    /// search* differs, and the caps make that decision auditable: every step is a
    /// model call, every action lands on the turn, and the budget is stated in each
    /// payload so the model plans against it.
    ///
    /// The loop ends on "answer", on a budget, on a full evidence budget, or on an
    /// unparseable step — all of which fall through to the shared tail with whatever
    /// exists, exactly as the staged path's failures do.
    private func agentLoop(question: String,
                           history: [ResearchTurn],
                           today: String,
                           chain: ModelChain,
                           search: SearchBackend,
                           settings: ProviderSettings,
                           engines: inout [SearchBackend],
                           linked: [Source],
                           evidenceLimit: Int,
                           pageBudget: inout Int,
                           plannedReads: inout [Int: String],
                           allSearches: inout [PlannedSearch],
                           searchState: inout SearchRoundState,
                           attachments: (payload: [[String: String]],
                                         images: [ChatCompletionsClient.ImagePart],
                                         imageNames: [String])) async throws -> LoopOutcome {
        var steps = 0
        var searchesUsed = 0
        var lastThought = ""

        while true {
            try Task.checkCancellation()
            let soFar = Self.applyingReads(
                plannedReads,
                to: Self.combined(linked: linked, results: searchState.rawResults))

            // A full evidence budget ends the loop like a round-full staged turn: more
            // sources would be fetched and then silently dropped by the trimmer.
            if ResearchContext.evidence(from: soFar, limit: evidenceLimit).dropped != 0 {
                trace.log("Agent loop stopped: the evidence budget is full")
                break
            }
            // The step budget ends it without another model call — the model was told
            // the budget in every payload, and spending a call to be told again buys
            // nothing. The search budget likewise, when nothing has been read lately.
            if steps >= Self.maxAgentSteps {
                trace.log("Agent loop stopped: out of steps")
                break
            }
            if searchesUsed >= Self.maxAgentSearches {
                trace.log("Agent loop stopped: out of searches")
                // A loop stopped here is stopped, not satisfied: every step it took
                // was a search, so the reads it had left to do never got a step. The
                // staged path's answer-stage fill exists for exactly this shape of
                // turn — a source list with nothing but snippets — and the model's
                // own stop (`.answer`) remains the one exit that skips it, because
                // *that* stop is the loop choosing to save the budget.
                await fillUnreadPages(soFar, settings: settings,
                                      pageBudget: &pageBudget, plannedReads: &plannedReads)
                break
            }

            update { $0.stage = .planning }
            var extra: [String: Any] = [
                "search_tool": search.toolDescriptor,
                "found": Self.digest(of: soFar),
                "step": steps + 1,
                // The read allowance left, so a loop that can see it spent stops
                // asking for pages rather than burning a model call to be told.
                "read_budget": pageBudget,
                "max_steps": Self.maxAgentSteps,
                "searches_used": searchesUsed,
                "max_searches": Self.maxAgentSearches,
            ]
            if !searchState.failedQueries.isEmpty {
                extra["failed_queries"] = searchState.failedQueries
            }
            if !attachments.payload.isEmpty { extra["attachments"] = attachments.payload }
            let context = ResearchContext.assemble(
                question: question, history: history, today: today, extra: extra)
            // The pictures go with every step, as they go with the staged plan. A step is
            // a request of its own: what an earlier one was shown, this one has not seen.
            let withheldContext = attachments.images.isEmpty ? nil : ResearchContext.assemble(
                question: question, history: history, today: today,
                extra: Self.namingImagesUnavailable(extra, attachments))
            // `try?`: a step the parser cannot read ends the loop rather than the
            // turn — what has been gathered is real, and the tail can answer over it.
            let step = try? await chain.perform("Agent step \(steps + 1)") { chat in
                let images = chat.imagesWillBeSent ? attachments.images : []
                let object = try await chat.completeJSON(
                    system: ResearchPrompts.agentLoop(today: today),
                    payload: images.isEmpty ? (withheldContext ?? context).payload
                                            : context.payload,
                    withoutImages: images.isEmpty ? nil : withheldContext?.payload,
                    label: "Agent step \(steps + 1)", images: images)
                return try AgentStepParser.parse(object)
            }
            try Task.checkCancellation()
            guard let step else {
                trace.warn("Agent step could not be read; answering from what is gathered")
                break
            }
            steps += 1
            lastThought = step.thought
            // The reading evolves with the loop: the panel shows what the gatherer
            // currently understands, the way the staged path shows the plan's reading.
            update { $0.reading = step.thought }

            switch step.action {
            case .answer:
                trace.log("Agent loop chose to answer after \(steps) step(s)")
                return soFar.isEmpty ? .nothingToGather : .gathered(reading: step.thought)

            case .search(let arguments):
                guard let planned = PlannedSearch(
                    purpose: step.thought.isEmpty
                        ? "Agent search" : String(step.thought.prefix(80)),
                    arguments: arguments)
                else {
                    trace.warn("Agent search arguments could not be encoded; step skipped")
                    continue
                }
                update { $0.stage = .searching }
                engines = try await runSearches([planned], across: engines,
                                                plannedAgainst: search,
                                                mode: .deep, state: &searchState)
                searchesUsed += 1
                allSearches.append(planned)
                update { $0.searches = allSearches }
                // Every engine gone: the loop has nothing left to search with, and
                // a step that can only search is a step spent proving it. Fall
                // through to the tail with what is gathered.
                if engines.isEmpty {
                    trace.log("Agent loop stopped: no search engine is still answering")
                    break
                }

            case .read(let numbers):
                guard !numbers.isEmpty, pageBudget > 0 else { continue }
                update { $0.stage = .searching }
                let (texts, spent) = await readPlannedPages(numbers, in: soFar,
                                                            settings: settings,
                                                            budget: pageBudget)
                pageBudget -= spent
                plannedReads.merge(texts) { _, new in new }
            }
        }

        // The budget ended the loop rather than the model. That is not "no evidence
        // needed" — the loop was stopped, not satisfied — so even an empty gather
        // goes to the tail, whose guard says "no usable sources" honestly.
        trace.log("Agent loop ran \(steps) step(s), \(searchesUsed) search(es)")
        update { $0.reading = lastThought }
        return .gathered(reading: lastThought)
    }

    /// The rank-order fill the staged path's answer stage always gets: the top
    /// unread, publicly routable sources, within whatever page budget the turn has
    /// left. The agent loop calls it on the one exit where the loop's own choice
    /// cannot be honoured — stopped by the search cap mid-strategy — and not on the
    /// exits where the loop itself decided (`.answer`, an unreadable step) or where
    /// more fetching would be dropped anyway (the evidence budget is full).
    private func fillUnreadPages(_ sources: [Source],
                                 settings: ProviderSettings,
                                 pageBudget: inout Int,
                                 plannedReads: inout [Int: String]) async {
        guard settings.pageReading != .off, pageBudget > 0 else { return }
        let targets = readableTargets(in: sources).prefix(max(0, pageBudget)).map(\.number)
        guard !targets.isEmpty else { return }
        update { $0.stage = .searching }
        let (texts, spent) = await readPlannedPages(Array(targets), in: sources,
                                                    settings: settings, budget: pageBudget)
        pageBudget -= spent
        plannedReads.merge(texts) { _, new in new }
    }

    /// The mutable state of a turn's searching, gathered so it can pass between
    /// `execute`, the hoisted `runSearches`, and the regather round by `inout`
    /// rather than living in one nested closure. Values only.
    private struct SearchRoundState {
        /// Every result every engine returned, in the order they were run — the
        /// extractor's input, and what `combined` rebuilds the source list from.
        var rawResults: [Any] = []
        /// One reason per failed search call, for the turn's failure message when
        /// nothing at all came back.
        var searchFailures: [String] = []
        /// The display query of every planned search that produced nothing usable on
        /// any engine — whether the engines errored or the index held nothing. Fed to
        /// the follow-up planner as `failed_queries`: a round that cannot tell "asked
        /// and got nothing" from "never asked" re-asks the dead query in new words and
        /// spends the budget proving the same nothing twice.
        var failedQueries: [String] = []
        /// How many planned searches have completed, for the "2 of 3" progress label.
        var attempted = 0
    }

    /// One round's searches, asked of every compatible engine still in the running.
    /// The planner's backend receives its original arguments; each spare receives only
    /// the query, translated to the name its own schema advertises. Provider-specific
    /// options never cross that boundary, and a schema that needs more than a query is
    /// skipped rather than guessed at.
    ///
    /// Returns engines that answered with something, plus an engine skipped only because
    /// one step had no portable query — a later step may be valid. A structurally
    /// incompatible backend leaves the round, as does one that was called but failed
    /// every time; keeping either would spend later planning calls on searches that can
    /// never run.
    ///
    /// Stateful calls remain sequential on purpose: an MCP session has one JSON-RPC id
    /// sequence over one connection, which is the only shape the server documents.
    private func runSearches(_ planned: [PlannedSearch],
                             across asked: [SearchBackend],
                             plannedAgainst planningEngine: SearchBackend,
                             mode: Mode,
                             state: inout SearchRoundState) async throws -> [SearchBackend] {
        // Local copies, written back once at the end: the fan-out below launches
        // child tasks whose helpers must not touch an inout parameter, and exclusive
        // access to `state` is easier to see in one place than to prove across a
        // task group.
        var rawResults = state.rawResults
        var searchFailures = state.searchFailures
        var failedQueries = state.failedQueries
        var attempted = state.attempted

        // What one (step, engine) pair settled, whatever way it went. `Any` is the
        // raw JSON the extractor walks; it is produced in the task and only read in
        // the parent, which is what `@unchecked Sendable` certifies by hand.
        struct Outcome: @unchecked Sendable {
            let step: Int
            let engine: Int
            let result: Any?
            let fruitful: Bool
            let failure: String?
        }

        /// One compatible (plan step, engine) call. The argument dictionary is built
        /// before any task starts and only read by its child task.
        struct Scheduled: @unchecked Sendable {
            let step: Int
            let engine: Int
            let arguments: [String: Any]
        }

        let indexed = Array(asked.enumerated())
        var scheduled: [Scheduled] = []
        var scheduledByStep: [Int: Int] = [:]
        var attemptedBackends: Set<ObjectIdentifier> = []
        var incompatibleBackends: Set<ObjectIdentifier> = []
        for (stepIndex, step) in planned.enumerated() {
            for (engineIndex, engine) in indexed {
                switch engine.projection(from: step.arguments,
                                         plannedAgainst: planningEngine) {
                case .arguments(let arguments):
                    scheduled.append(Scheduled(step: stepIndex, engine: engineIndex,
                                               arguments: arguments))
                    scheduledByStep[stepIndex, default: 0] += 1
                    attemptedBackends.insert(ObjectIdentifier(engine))
                case .invalidArguments:
                    trace.log("Search \(stepIndex + 1) skipped on \(engine.backendName): "
                              + "the plan has no portable query for that backend")
                case .incompatibleSchema:
                    trace.log("Search \(stepIndex + 1) skipped on \(engine.backendName): "
                              + "its argument schema is not compatible with the plan")
                    incompatibleBackends.insert(ObjectIdentifier(engine))
                }
            }
        }
        let stateless = scheduled.filter {
            indexed[$0.engine].element.supportsConcurrentCalls
        }
        let stateful = scheduled.filter {
            !indexed[$0.engine].element.supportsConcurrentCalls
        }

        var productive: Set<ObjectIdentifier> = []
        var fruitfulByStep: [Int: Int] = [:]
        var buffered: [Outcome] = []
        // Progress counts *planned searches*, not (search, engine) pairs — "2 of 3"
        // is about the plan the reader can see. A step completes when its last pair
        // does, whichever engine's that was.
        var pairsLeft = Dictionary(uniqueKeysWithValues: planned.indices.map {
            ($0, scheduledByStep[$0, default: 0])
        })

        // A plan step with no compatible engine is still complete from the progress
        // indicator's point of view. It was not attempted, though, so it must not become
        // a `failed_query`; a per-step argument skip also must not retire its engine.
        for stepIndex in planned.indices where pairsLeft[stepIndex] == 0 {
            attempted += 1
            update { $0.searchesCompleted = attempted }
        }

        func apply(_ outcome: Outcome, engine: SearchBackend) {
            if let result = outcome.result {
                // Structure only — keys, counts and sizes, never a title or a
                // link — so a result the extractor cannot read is diagnosable
                // from a log that must not contain results.
                // The same label the stage used, so two engines answering one
                // planned search do not emit two identical lines about different
                // shapes — which is the case this log exists for.
                trace.log(label(outcome.step, engine)
                          + " result shape: \(EvidenceExtractor.shape(of: result))")
                buffered.append(outcome)
                productive.insert(ObjectIdentifier(engine))
                // "Usable" is the extractor's call, made inside the task: a 200
                // with zero hits resolves fine, and treating it as an answer
                // would leave the next round re-asking a barren query in new
                // words — the exact waste `failedQueries` exists to stop.
                if outcome.fruitful { fruitfulByStep[outcome.step, default: 0] += 1 }
            } else if let failure = outcome.failure {
                // Buffered rather than appended: failures replay in (step,
                // engine) order with the results, so the failure list is the
                // same after every run of an identical turn instead of whichever
                // engine happened to lose first.
                trace.warn("\(label(outcome.step, engine)) failed on "
                           + "\(engine.backendName): \(failure)")
                buffered.append(outcome)
            }
            // A step completes when its last pair does, whichever engine's that
            // was. An unknown step number cannot happen — outcomes only carry
            // indices this round planned — and is skipped rather than trapping.
            if let left = pairsLeft[outcome.step] {
                pairsLeft[outcome.step] = left - 1
                if left == 1 {
                    attempted += 1
                    update { $0.searchesCompleted = attempted }
                }
            }
        }

        /// What the trace calls one (step, engine) pair — built once, in one
        /// place, so the stage label and the failure label cannot drift apart.
        func label(_ step: Int, _ engine: SearchBackend) -> String {
            asked.count > 1
                ? "Search \(step + 1) via \(engine.backendName)"
                : "Search \(step + 1)"
        }

        /// The shared body of both paths: run one pair, classify the outcome.
        /// A cancellation is not a failed search and still propagates. Fruitfulness
        /// is the extractor's call against the one result, and only deep turns pay
        /// for the walk — only their rounds read the list.
        func attempt(_ step: Int, _ engineIndex: Int,
                     _ stepArguments: [String: Any]) async throws -> Outcome {
            let engine = indexed[engineIndex].element
            do {
                try Task.checkCancellation()
                let result = try await trace.stage(label(step, engine)) {
                    try await engine.search(arguments: stepArguments)
                }
                return Outcome(step: step, engine: engineIndex, result: result,
                               fruitful: mode == .deep
                                   && !EvidenceExtractor.sources(from: [result]).isEmpty,
                               failure: nil)
            } catch is CancellationError {
                throw ResearchError.cancelled
            } catch let error as ResearchError where error == .cancelled {
                throw error
            } catch {
                // One failed search must not lose the others, and in `deep` that
                // now means the other engines and every earlier round too — a turn
                // may have spent a dozen billed requests before reaching here.
                // Narrowed to `ResearchError` this caught none of the failures the
                // transport can raise on its own.
                // Not `String(describing:)`: this string is shown when every
                // search fails, and a URLError's description includes the URL.
                let reason = ResearchError.disclosedSearchFailure(error)
                return Outcome(step: step, engine: engineIndex, result: nil,
                               fruitful: false, failure: reason)
            }
        }

        // Stateless engines: the whole round in flight at once. The fan-out is
        // bounded structurally: a round plans at most `maxSearches` steps, so at
        // most maxSearches × engines requests leave at once — a dozen HTTP calls
        // or short-lived CLI processes in any real configuration, which is what
        // the engines themselves tolerate under a single user key.
        if !stateless.isEmpty {
            try await withThrowingTaskGroup(of: Outcome.self) { group in
                for pair in stateless {
                    group.addTask {
                        try await attempt(pair.step, pair.engine, pair.arguments)
                    }
                }
                for try await outcome in group {
                    apply(outcome, engine: indexed[outcome.engine].element)
                }
            }
        }
        // Stateful engines: one session, one id sequence, as before.
        for pair in stateful {
            try Task.checkCancellation()
            let outcome = try await attempt(pair.step, pair.engine, pair.arguments)
            apply(outcome, engine: indexed[outcome.engine].element)
        }

        // Asked of every scheduled engine and nothing usable came back — outage or
        // barren index, the planner only needs the outcome. The query is the
        // model's own text, safe to hand back to it — the trace rule about not
        // logging results is about content, and this never reaches the log.
        // Deduped: a planner that re-asks a dead query anyway must not fill
        // the next round's context with the same line twice. Capped at the
        // digest's snippet budget: the list is re-injected into every later
        // round, and an unbounded model-written string would grow each one.
        for (stepIndex, step) in planned.enumerated()
        where mode == .deep
            && scheduledByStep[stepIndex, default: 0] > 0
            && fruitfulByStep[stepIndex, default: 0] == 0 {
            let query = String(step.displayQuery.prefix(200))
            if !failedQueries.contains(query) { failedQueries.append(query) }
        }
        let ordered = buffered.sorted { one, other in
            if one.step != other.step { return one.step < other.step }
            return one.engine < other.engine
        }
        rawResults.append(contentsOf: ordered.compactMap(\.result))
        searchFailures.append(contentsOf: ordered.compactMap(\.failure))

        state.rawResults = rawResults
        state.searchFailures = searchFailures
        state.failedQueries = failedQueries
        state.attempted = attempted

        return asked.filter {
            let id = ObjectIdentifier($0)
            return !incompatibleBackends.contains(id)
                && (!attemptedBackends.contains(id) || productive.contains(id))
        }
    }
    /// What a successful regather round produced. Everything in it replaces the first
    /// pass's version at once — which is why this is a value handed back rather than
    /// a set of updates applied as the round goes: any failure leaves the turn
    /// exactly as the first check left it, and there is no partial adoption to undo.
    private struct Regathered {
        var answer: String
        var sources: [Source]
        var evidence: [[String: Any]]
        var assessment: AssessmentParser.Assessment
    }

    /// One more round of evidence, run when the assessment could not settle a claim.
    ///
    /// The assessment's `insufficient` findings and `followups` used to be computed,
    /// displayed, and discarded — in deep mode they are now the brief for exactly one
    /// more round: plan against the unsettled claims, search, read what the round
    /// names, answer again over everything, and check again. Once, never in a loop:
    /// a second `insufficient` is the answer, not a reason to spend another round.
    ///
    /// Atomic by construction. The new source list is published only once it exists,
    /// the second answer streams only after that, and a failure anywhere — planning,
    /// searching, answering, the second check — returns nil and leaves the turn as
    /// the first check left it. The one visible exception is `searches`: the round's
    /// searches did run, and hiding them would make the progress count a lie.
    private func regather(insufficient: [Finding],
                          followups: [String],
                          question: String,
                          history: [ResearchTurn],
                          today: String,
                          chain: ModelChain,
                          settings: ProviderSettings,
                          engines: [SearchBackend],
                          linked: [Source],
                          plannedReads: inout [Int: String],
                          pageBudget: Int,
                          answerPrompt: String,
                          answerExtra: [String: Any],
                          attachments: (payload: [[String: String]],
                                        images: [ChatCompletionsClient.ImagePart],
                                        imageNames: [String]),
                          evidenceLimit: Int,
                          currentAnswer: String,
                          currentSources: [Source],
                          reading: String,
                          searchState: inout SearchRoundState) async throws -> Regathered? {
        // A round over a full evidence budget cannot show the answer anything new.
        // Rank-order page reads live on the first answer's sources. Carry them
        // into cumulative harvests as well as pages explicitly named by the planner.
        for source in currentSources where source.wasRead {
            plannedReads[source.number] = source.fullText
        }
        let withReads = Self.applyingReads(plannedReads, to: currentSources)
        guard ResearchContext.evidence(from: withReads, limit: evidenceLimit).dropped == 0
        else {
            trace.log("No regather round: the evidence budget is already full")
            return nil
        }
        guard let planningEngine = engines.first else {
            trace.log("No regather round: no search engine is still available")
            return nil
        }

        update { $0.stage = .planning }
        var extra: [String: Any] = [
            "search_tool": planningEngine.toolDescriptor,
            "found": Self.digest(of: withReads),
            "unsettled": insufficient.map { ["claim": $0.claim, "reasoning": $0.reasoning] },
        ]
        if !followups.isEmpty { extra["followups"] = followups }
        // The same dead-query discipline the rounds enforce: a claim that a failed
        // query already failed to settle is not settled by re-asking that query.
        if !searchState.failedQueries.isEmpty {
            extra["failed_queries"] = searchState.failedQueries
        }
        let context = ResearchContext.assemble(
            question: question, history: history, today: today, extra: extra)
        // `try?`, for the same reason a later deep round is `try?`: the round is an
        // improvement on the answer that exists, not a precondition for it.
        let roundPlan = try? await chain.perform("Regather plan") { chat in
            let object = try await chat.completeJSON(
                system: ResearchPrompts.gapRound(maxSearches: Self.maxSearches, today: today),
                payload: context.payload, label: "Regather plan")
            return try PlanParser.parse(object, maxSearches: Self.maxSearches)
        }
        try Task.checkCancellation()
        guard let roundPlan else {
            trace.log("No regather round: it could not be planned")
            return nil
        }
        // Reads are honoured before the no-searches stop, exactly as in the deep
        // rounds: "nothing left to search, but page 7 would settle it and I have only
        // its snippet" is a legitimate final move for this round too.
        var budget = pageBudget
        if !roundPlan.readRequests.isEmpty, budget > 0 {
            update { $0.stage = .searching }
            let candidates = Self.applyingReads(
                plannedReads, to: Self.combined(linked: linked,
                                                results: searchState.rawResults))
            let (texts, spent) = await readPlannedPages(roundPlan.readRequests,
                                                        in: candidates,
                                                        settings: settings, budget: budget)
            budget -= spent
            for (number, text) in texts where !text.isEmpty {
                plannedReads[number] = text
            }
        }
        // A reads-only plan is not a stop: pages the round read are new evidence
        // even with no searches run, and the newness check below decides whether
        // they justify a second answer the same way it decides for searches.
        if roundPlan.searches.isEmpty {
            trace.log("No regather searches: the planner says searching cannot settle this")
        }

        if !roundPlan.searches.isEmpty {
            update { $0.stage = .searching }
            // The reader sees the round's searches like every other round's: they ran.
            update { $0.searches += roundPlan.searches }
            _ = try await runSearches(roundPlan.searches, across: engines,
                                      plannedAgainst: planningEngine,
                                      mode: .deep, state: &searchState)
        }
        var harvested = Self.applyingReads(
            plannedReads, to: Self.combined(linked: linked, results: searchState.rawResults))
        // The same budget the pre-stop reads already spent from; a round that both
        // searches and reads gets one allowance, not two. Only the requests the
        // pre-search pass did not deliver run again — `readableTargets` filters
        // pages the earlier pass made read, but the *budget* would still be charged
        // for a request the round had already satisfied.
        let pendingReads = roundPlan.readRequests.filter { plannedReads[$0] == nil }
        if !pendingReads.isEmpty, budget > 0 {
            let (texts, spent) = await readPlannedPages(pendingReads,
                                                        in: harvested,
                                                        settings: settings, budget: budget)
            budget -= spent
            harvested = Self.applyingReads(texts, to: harvested)
        }

        // The round must have added something — new sources, or a page the first pass
        // had only as a snippet — or the second answer would be written over the same
        // evidence as the first, at the cost of two long calls.
        //
        // Newness is measured *after* the evidence trim, against `currentSources`
        // (itself post-trim): the harvested list can grow past what the budget will
        // show the model, and counting that shadow growth would send the turn back
        // for a second answer over evidence identical to the first.
        let selection = Self.regatherEvidence(from: harvested, limit: evidenceLimit,
                                              comparedTo: currentSources)
        guard selection.hasAdditions else {
            trace.log("Regather round found nothing new; the first answer stands")
            return nil
        }
        // Keep the search ledger on rollback: those requests already ran.
        let snapshot = current ?? ResearchTurn(question: question)
        let sources = selection.sources
        let evidence = selection.entries
        update { turn in
            turn.standing = [snapshot]
            turn.sources = sources
            turn.pagesRead = sources.filter { $0.wasRead }.count
        }

        var secondExtra = answerExtra
        secondExtra["evidence"] = evidence
        secondExtra["highest_source_number"] = evidence.compactMap { $0["number"] as? Int }.max() ?? 0
        // The first payload's searches_run stopped at the rounds before the answer;
        // this round's search produced part of what the second answer sees.
        secondExtra["searches_run"] = (current?.searches ?? []).map {
            ["purpose": $0.purpose, "query": $0.displayQuery]
        }
        update { $0.stage = .answering }
        update { $0.answer = "" }
        let second: String
        do {
            second = try await streamAnswer(chain: chain, prompt: answerPrompt,
                                            answerExtra: secondExtra, question: question,
                                            history: history, today: today,
                                            attachments: attachments)
        } catch {
            let stopped = Task.isCancelled
                || error is CancellationError
                || (error as? ResearchError) == ResearchError.cancelled
            // Rolled back on a Stop too: the round is atomic, and a turn cancelled
            // mid-second-answer must not keep the enlarged source list over the
            // first answer's own list — the half-adopted state the snapshot exists
            // to prevent. `ResearchTurn.stop` does it, here and in the session, so the
            // Stop only has to propagate.
            if stopped { throw error }
            trace.warn("Regather answer failed: \(ResearchError.safeLabel(for: error)); "
                       + "the first answer stands")
            update { $0 = snapshot }
            return nil
        }
        recordAnsweringModel(from: chain)
        update { turn in
            let validation = turn.applyCitationValidation(sourceCount: sources.count)
            turn.refreshSingleDomainNotice(using: validation)
        }
        try Task.checkCancellation()

        update { $0.stage = .assessing }
        guard let secondAssessment = try await assess(
            answer: second, evidence: evidence, reading: reading,
            question: question, history: history, today: today,
            sourceCount: sources.count, chain: chain)
        else {
            trace.warn("The second check failed; the first answer and its check stand")
            update { $0 = snapshot }
            return nil
        }

        // Adopted: the second answer stands, the first becomes the draft, and the
        // findings are the second check's — they grade what is on screen.
        update { turn in
            turn.standing = []
            turn.draftAnswer = currentAnswer
            turn.findings = secondAssessment.findings
            turn.limitations = secondAssessment.limitations
            turn.followups = secondAssessment.followups
            for notice in secondAssessment.notices { turn.addNotice(notice) }
            if selection.dropped > 0 { turn.addNotice(.evidenceTrimmed) }
            if !selection.withheld.isEmpty { turn.addNotice(.pageTextTrimmed) }
            turn.addNotice(.answerRegathered)
        }
        trace.log("Regather round adopted additional evidence")
        return Regathered(answer: second, sources: sources,
                          evidence: evidence, assessment: secondAssessment)
    }

    /// Count a page as a reason to answer again only if its text will be in
    /// the answer payload. The source list and the decision share one budget pass.
    static func regatherEvidence(from harvested: [Source], limit: Int, comparedTo previous: [Source])
        -> (entries: [[String: Any]], sources: [Source], hasAdditions: Bool, dropped: Int, withheld: Set<Int>) {
        let (entries, dropped, withheld) = ResearchContext.evidence(from: harvested, limit: limit)
        var sources = Array(harvested.prefix(entries.count))
        for index in sources.indices where withheld.contains(sources[index].number) {
            sources[index].fullText = nil
        }
        let previousReads = Set(previous.filter { $0.wasRead }.map(\.number))
        let hasAdditions = sources.count > previous.count
            || sources.contains { $0.wasRead && !previousReads.contains($0.number) }
        return (entries, sources, hasAdditions, dropped, withheld)
    }

    /// Streams every answer, including direct turns and a regather round's second pass.
    ///
    /// Streams into `turn.answer` as it goes — the stage exists so the user starts
    /// reading within a second or two — which is why a caller that might discard the
    /// answer snapshots it first rather than asking this to buffer.
    private func streamAnswer(chain: ModelChain,
                              label: String = "Answer",
                              prompt: String,
                              answerExtra: [String: Any],
                              question: String,
                              history: [ResearchTurn],
                              today: String,
                              attachments: (payload: [[String: String]],
                                            images: [ChatCompletionsClient.ImagePart],
                                            imageNames: [String])) async throws -> String {
        let answerContext = ResearchContext.assemble(
            question: question, history: history, today: today, extra: answerExtra)
        if answerContext.trimmed { update { $0.addNotice(.contextTrimmed) } }

        // A provider that dies mid-sentence has already streamed text into the turn, and
        // the next provider starts its answer from the beginning. Without the reset the
        // two would be concatenated into a paragraph neither model wrote — so the
        // fragment is discarded before the retry. The reader sees the answer restart,
        // which is honest, rather than a seam they cannot see.
        // Whether the provider that actually answered was shown the pictures. Recorded
        // inside the closure because the chain decides who answers: a fallback without
        // eyes is sent the turn without them rather than a request it would reject, and
        // the reader has to be told the difference.
        var sentImages = false
        let answerImages = attachments.images
        // A second payload for the case where the provider that answers has no eyes.
        //
        // Built here rather than inside the closure because the closure runs once per
        // attempt and this does not depend on which attempt it is. It matters more than
        // the reader's notice does: without it the model is asked "what is in the
        // top-left of the screenshot?" with no screenshot and *nothing saying one was
        // meant to be there*, which is the setup for a confidently invented answer. The
        // same `unavailable` entry a lost attachment gets, for the same reason — the
        // answer prompt's rule about an attachment that is not present needs something to
        // fire on.
        let withheldContext = answerImages.isEmpty ? nil : ResearchContext.assemble(
            question: question, history: history, today: today,
            extra: Self.namingImagesUnavailable(answerExtra, attachments))
        let text = try await chain.perform(label, beforeRetry: { [weak self] in
            self?.update { $0.answer = "" }
        }) { chat in
            let images = chat.imagesWillBeSent ? answerImages : []
            let payload = images.isEmpty ? (withheldContext ?? answerContext).payload
                                         : answerContext.payload
            let text = try await chat.streamText(
                system: prompt, payload: payload,
                withoutImages: images.isEmpty ? nil : withheldContext?.payload,
                label: label, images: images
            ) { [weak self] chunk in
                self?.update { $0.answer += chunk }
            }
            // After the call, because a provider that rejected the image was retried
            // without it and the reader has to be told the answer saw no picture.
            sentImages = !images.isEmpty && !chat.withheldImages
            return text
        }
        // As in the plan stage: the payload that went is the one whose trimming the
        // reader has to be told about, and the withheld one carries more.
        if !sentImages, withheldContext?.trimmed == true {
            update { $0.addNotice(.contextTrimmed) }
        }
        if !answerImages.isEmpty, !sentImages { update { $0.addNotice(.imagesNotSent) } }
        return text
    }

    /// The assessment stage, shared by the first pass and by a regather round's
    /// second check.
    ///
    /// Fails soft by returning nil rather than throwing: a reply the parser cannot
    /// read, an output limit smaller than eight findings, a transient 5xx — none of
    /// those may fail the turn. The answer has streamed, been validated and been
    /// read; marking it failed would label it wrong, drop it from every later turn's
    /// context (which keeps `.complete` turns only), and blame the question for an
    /// assessment that was cut off. The caller decides what the turn says about it,
    /// because the honest sentence differs between "the only check failed" and "the
    /// second check failed after the first one caught something". Cancellation still
    /// propagates: a Stop is a Stop.
    private func assess(answer: String,
                        evidence: [[String: Any]],
                        reading: String,
                        question: String,
                        history: [ResearchTurn],
                        today: String,
                        sourceCount: Int,
                        chain: ModelChain) async throws -> AssessmentParser.Assessment? {
        // Assessment is a fresh call: carry the reading and budgeted history too.
        let assessContext = ResearchContext.assemble(
            question: question, history: history, today: today,
            extra: ["answer": answer, "evidence": evidence, "reading": reading])
        if assessContext.trimmed { update { $0.addNotice(.contextTrimmed) } }
        // Sampled before the call, not read from `trace.elapsed` at the end: that one
        // starts at the beginning of the turn, so the figure below would include
        // planning, searching, page reading and the answer stream. A maintainer asking
        // whether the assessor is slow is the reader this line exists for.
        let began = trace.elapsed
        let assessment: AssessmentParser.Assessment
        do {
            let assessObject = try await chain.perform("Assess") { chat in
                try await chat.completeJSON(
                    system: ResearchPrompts.assess, payload: assessContext.payload, label: "Assess")
            }
            assessment = try AssessmentParser.parse(assessObject, sourceCount: sourceCount)
        } catch {
            // Every error that is not a Stop, matching the revision stage's rule. The
            // narrow `ResearchError` clause this replaced did not keep the promise in
            // the type's own documentation: `ModelChain` deliberately rethrows anything
            // that is not a `ResearchError`, and such an error would have propagated out
            // of this fails-soft stage to fail a turn whose answer had already streamed,
            // been read and been validated. `safeLabel`, not the error's own description:
            // an unknown error can carry a URL with a query string or a path in it.
            let stopped = Task.isCancelled
                || error is CancellationError
                || (error as? ResearchError) == ResearchError.cancelled
            guard !stopped else { throw error }
            // The failure path is where the slowest assessments live — a timeout is
            // exactly the case a maintainer asking "is the assessor slow?" is chasing.
            trace.warn(String(format: "Assessment unavailable after %.1fs: %@",
                              trace.elapsed - began, ResearchError.safeLabel(for: error)))
            return nil
        }
        trace.log("Assessment: \(assessment.findings.count) findings in "
                  + String(format: "%.1fs", trace.elapsed - began))
        return assessment
    }

    /// Whether a verdict sends the answer back for correction.
    ///
    /// `contradicted` is a factual error in prose the reader has already read, and
    /// `mixed` is a claim stated more firmly than the sources will carry — both are the
    /// answer being wrong about the evidence in front of it.
    ///
    /// `insufficient` is not one, and that is the whole difference between a stage that
    /// runs occasionally and one that runs on nearly every turn. "The evidence does not
    /// settle this" is a normal, correct thing for an answer to contain — the answer
    /// prompt asks for exactly that hedge — so a finding of it is usually the check
    /// agreeing with the answer rather than catching it out. The reviser is still *shown*
    /// those findings, because a sentence it is already rewriting may need weakening on
    /// the same grounds; it just will not be woken for one.
    ///
    /// A switch rather than a set, so a sixth verdict cannot be added without someone
    /// deciding which side of this line it falls on.
    static func warrantsRevision(_ verdict: Verdict) -> Bool {
        switch verdict {
        case .contradicted, .mixed: return true
        case .supported, .insufficient, .opinion: return false
        }
    }

    /// Whether a finding is *shown* to the reviser, which is a wider set than the one
    /// that wakes it.
    ///
    /// A switch for the reason the one above is: `!= .supported && != .opinion` says the
    /// same thing today and would silently absorb a sixth verdict into "shown", which is
    /// a decision somebody should have to make rather than inherit. The two questions are
    /// separate — a claim can be worth mentioning to a rewrite already under way without
    /// being worth starting one for — so they are two switches rather than one.
    static func isShownToReviser(_ verdict: Verdict) -> Bool {
        switch verdict {
        case .contradicted, .mixed, .insufficient: return true
        case .supported, .opinion: return false
        }
    }

    /// The answer with a fence that wraps the *whole* of it removed.
    ///
    /// The revise prompt forbids fencing the answer and models do it anyway — it is the
    /// commonest way a "return the document and nothing else" instruction is misread. It
    /// matters more here than at the answer stage, which streams into view where a
    /// leading ``` is visible immediately: a revision is swapped in whole, and a fenced
    /// one would replace good prose with a wall of monospace. Worse, the citation check
    /// would pass it — a bracketed number inside a fence is code, not a citation, so a
    /// fenced revision validates as an answer that cites nothing at all.
    ///
    /// Only an *undecorated* opening fence is unwrapped: ``` or one labelled `markdown`
    /// or `md`. A fence naming a code language is a real code block, and an answer that
    /// is genuinely nothing but one — rare, but the reviser is told to preserve what it
    /// was given — must survive this untouched. An *unlabeled* fence is always read as
    /// decoration, even when what it wraps is code: the bare ``` wrap is the commonest
    /// thing this has to undo, and requiring a label to unwrap would give that up to
    /// protect a shape — an unlabeled whole-answer code block — that the un-citing guard
    /// downstream would refuse anyway.
    ///
    /// Two lines are enough, not three. A reply of nothing but an opening and closing
    /// fence unwraps to the empty string and is caught by the emptiness guard in
    /// `revise`; refusing to unwrap it left it non-empty, different from the draft, and
    /// carrying no citation for the validator to object to — so it cleared every guard
    /// and replaced a read answer with a bare fence. The `revise` guard rejects a reply
    /// made of nothing but backticks for the same reason, which covers the one-line
    /// spelling this cannot.
    static func unwrappingWholeAnswerFence(_ answer: String) -> String {
        // By `isNewline`, not by the character "\n". A Swift `Character` is a grapheme
        // cluster and CR-LF is *one* of them, so a CRLF reply never matched the "\n"
        // separator at all: the whole answer came back as a single line, `lines.count >=
        // 2` failed, and the one function whose job is catching a fenced answer switched
        // itself off for any provider or proxy that speaks CRLF. Trimming harder does not
        // reach this — there were no lines to trim.
        //
        // Trimmed first, so a trailing line terminator does not leave an empty last line
        // for the closer test to fail on. `revise` already hands this a trimmed string;
        // doing it here too means the function is correct whoever calls it, rather than
        // correct because of the order two lines happen to sit in.
        let lines = answer.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        guard lines.count >= 2, let first = lines.first, let last = lines.last
        else { return answer }
        // A fence is a *run* of three or more backticks, not exactly three — and reading
        // only the three-tick spelling left the hole open exactly where it was widest.
        // A model reaches for the longer form when the thing it is wrapping contains its
        // own ``` block, which is the likeliest shape for a correction to arrive in and
        // the one reason it would think to fence the answer at all.
        // `whitespacesAndNewlines` rather than `whitespaces` as well, which the split
        // above already makes unnecessary for CR — belt and braces for any other line
        // terminator that reaches a line's edge without having split it.
        let opener = first.trimmingCharacters(in: .whitespacesAndNewlines)
        let openingTicks = opener.prefix(while: { $0 == "`" }).count
        guard openingTicks >= 3 else { return answer }
        let label = opener.dropFirst(openingTicks)
            .trimmingCharacters(in: .whitespaces).lowercased()
        guard label.isEmpty || label == "markdown" || label == "md" else { return answer }
        // The closer is backticks and nothing else, and at least as long as the opener.
        // A shorter run does not close the fence — it sits inside it, which is the whole
        // point of opening a longer one.
        let closer = last.trimmingCharacters(in: .whitespacesAndNewlines)
        let closingTicks = closer.prefix(while: { $0 == "`" }).count
        guard closingTicks >= openingTicks, closingTicks == closer.count
        else { return answer }
        return lines.dropFirst().dropLast().joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Rewrites the answer against the findings, when there are findings worth rewriting
    /// for.
    ///
    /// Ordered after the assessment rather than folded into it, which is the only order
    /// that keeps both halves honest: the check grades the answer that was actually
    /// written, and the correction is made against a check that has actually run. The
    /// cost is that the findings on screen describe the draft rather than the prose above
    /// them — so the draft is kept in `draftAnswer`, and a notice says which is which.
    ///
    /// Everything here fails soft. A revision that does not arrive, comes back empty, or
    /// breaks the citation rule leaves the turn exactly as the assessment left it: the
    /// draft on screen, the findings that grade it below, and a notice saying the
    /// correction did not land. The answer has already been streamed and read, and losing
    /// it to a failed rewrite is the worst outcome available here. Cancellation still
    /// propagates, because a Stop is a Stop.
    private func revise(answer: String,
                        findings: [Finding],
                        evidence: [[String: Any]],
                        sources: [Source],
                        question: String,
                        history: [ResearchTurn],
                        today: String,
                        reading: String,
                        chain: ModelChain) async throws {
        let revisable = findings.filter { Self.warrantsRevision($0.verdict) }
        guard !revisable.isEmpty else { return }

        // Every finding the check left unsettled, not only the ones that triggered this.
        // The trigger decides whether the call is worth making; once it is being made,
        // the reviser should see the whole of what the check was unsure about.
        let unsettled = findings
            .filter { Self.isShownToReviser($0.verdict) }
            .map { finding -> [String: Any] in
                ["claim": finding.claim,
                 "verdict": finding.verdict.rawValue,
                 "reasoning": finding.reasoning,
                 "sources": finding.sourceNumbers]
            }
        trace.log("Revising: \(revisable.count) claim(s) the evidence does not carry")
        // `trace.elapsed` counts from the start of the *run*, so the figure logged at
        // the end has to be a difference. Reporting it raw would say "revised the answer
        // in 47 seconds" about a turn that spent 45 of them searching — and how long this
        // stage costs is the number the decision to have it at all rests on.
        let began = trace.elapsed
        update { $0.isRevising = true }
        // Cleared on every path out, including the ones that keep the draft: a label
        // saying a request is outstanding must not outlive the request.
        defer { update { $0.isRevising = false } }

        let context = ResearchContext.assemble(
            question: question, history: history, today: today,
            extra: ["answer": answer, "evidence": evidence,
                    "reading": reading, "findings": unsettled])
        if context.trimmed { update { $0.addNotice(.contextTrimmed) } }

        let revised: String
        do {
            revised = try await chain.perform("Revise") { chat in
                // Streamed for the reason every long call here is — a provider that dies
                // halfway is retried — but into nothing. The draft stays on screen until
                // the whole correction has arrived and been checked, because text that
                // rewrites itself under a reader mid-paragraph is worse than text that
                // changes once.
                try await chat.streamText(system: ResearchPrompts.revise,
                                          payload: context.payload, label: "Revise") { _ in }
            }
        } catch {
            // Every error that is not a Stop, not only the ones this file knows how to
            // name. "Fails soft" was written above as a promise and matching on
            // `ResearchError` alone did not keep it: anything else — a transport error
            // that escaped wrapping, an encoding failure assembling the payload — would
            // propagate out of here and fail a turn whose answer had already been
            // streamed, validated, read and assessed. That is the outcome this whole
            // function is arranged to avoid, arriving through the one path that was not
            // covered.
            let stopped = Task.isCancelled
                || error is CancellationError
                || (error as? ResearchError) == ResearchError.cancelled
            guard !stopped else { throw error }
            // `safeLabel`, not the error's own description: an unknown error can carry a
            // URL with a query string or a path in it, and this trace is written to a
            // log the user may paste somewhere. A type name says enough to debug with.
            trace.warn("Revision unavailable: \(ResearchError.safeLabel(for: error))")
            update { $0.addNotice(.revisionUnavailable) }
            return
        }

        // The reply arrived; a Stop may have arrived with it. Everything below mutates
        // the turn, and the catch above only covers a cancellation thrown *by* the call.
        try Task.checkCancellation()
        // `corrected`, not `trimmed`: the two lines that matter in this function read
        // `turn.draftAnswer = answer` and `turn.answer = corrected`, and under the old
        // name a skimming reader had to work out which of the two was the rewrite — at
        // the one assignment where getting it backwards silently discards the correction.
        let corrected = Self.unwrappingWholeAnswerFence(
            revised.trimmingCharacters(in: .whitespacesAndNewlines))
        // Nothing in it, or nothing in it but fence. A reply of a lone ``` is not caught
        // by unwrapping — there is no closing line to pair it with — and would otherwise
        // read as a perfectly valid revision: non-empty, different from the draft, and
        // citing nothing for the validator to object to.
        guard corrected.contains(where: { !$0.isWhitespace && $0 != "`" }) else {
            // A reply with no content in it is a call that failed and happened to return.
            trace.warn("Revision unavailable: the reply was empty")
            update { $0.addNotice(.revisionUnavailable) }
            return
        }
        guard corrected != answer.trimmingCharacters(in: .whitespacesAndNewlines) else {
            // The reviser read the findings and judged that none of them warranted a
            // change, which is a real answer and not a failure — and not a revision
            // either. Nothing is said, because nothing happened.
            trace.log("Revision returned the answer unchanged")
            return
        }
        // The citation rule is not advice here. A correction that invents a source
        // number, or writes a URL the answer stage would have been refused, is a worse
        // answer than the one it replaces — and it would arrive *after* the validation
        // the reader's trust in these numbers rests on. So it is checked before it is
        // accepted, and dropped whole rather than swapped in and annotated.
        let validation = CitationValidator.validate(answer: corrected, sourceCount: sources.count)
        // Un-citing is the quiet half of the same failure. A revision is only requested
        // because a cited `contradicted` or `mixed` finding survived the assessment
        // parser, so the correction must point back to evidence even when the faulty
        // draft did not. Otherwise an uncited draft and uncited rewrite evade a relative
        // "did it lose citations?" check together.
        let revisionCitedSomething = !validation.citedSourceIndices.isEmpty
        guard validation.isClean, revisionCitedSomething else {
            // Which clause fired, because they are different stories. All but the last
            // are a reviser breaking a rule it was given; the last is the un-citing guard,
            // which is the only one that can also refuse a *correct* rewrite — one that
            // weakened every flagged claim and legitimately dropped its numbers. It fails
            // soft either way, so the only way to know how often that happens is to say
            // which branch it was.
            let broken = !validation.outOfRangeCitations.isEmpty ? "a source number that does not exist"
                : !validation.invalidCitationGroups.isEmpty ? "a citation that could not be read"
                : !validation.forbiddenLinks.isEmpty ? "a forbidden link in the prose"
                : "no citation at all"
            trace.warn("Revision discarded: \(broken)")
            update { $0.addNotice(.revisionUnavailable) }
            return
        }
        update { turn in
            turn.draftAnswer = answer
            turn.answer = corrected
            turn.refreshSingleDomainNotice(using: validation)
            turn.addNotice(.answerRevised)
        }
        trace.log("Revised the answer in " + String(format: "%.1fs", trace.elapsed - began))
    }

    /// How much of a linked page the *planner* is shown. The answer sees the whole
    /// text; this is only enough for the planner to know what the page covers, which is
    /// what it needs to decide what the question still lacks.
    static let linkedExcerptCharacters = 1_500
    /// How much of a linked page becomes its entry in the source list. Long enough to
    /// recognise the page, short enough that three of them do not crowd the list.
    static let linkedSnippetCharacters = 300
    /// The most links one question is read from. The same ceiling as the pages behind
    /// search results, and for the same reason — each is a request and several thousand
    /// characters of the evidence budget.
    static var maxLinks: Int { PageReaderFactory.maxPages }

    /// The turn's sources: what the question linked to, then what the searches found.
    ///
    /// The links come first because the user chose them, and because
    /// `ResearchContext.evidence` keeps a prefix — so an evidence block that will not
    /// fit drops a search hit before it drops the page the question pointed at.
    ///
    /// A search hit for a URL the question already linked is dropped rather than
    /// numbered twice: `EvidenceExtractor` deduplicates within one call, but it never
    /// sees the linked sources, which did not come from a search result. The survivors
    /// are then renumbered, because a hole left by a dropped duplicate would show the
    /// model a numbering that skips — and a gap is an invitation to cite the number that
    /// is missing, which is the same reason `ResearchContext.evidence` drops a suffix
    /// rather than stepping over an entry that does not fit.
    ///
    /// **The numbering is append-only across rebuilds, and the deep rounds depend on
    /// it.** This function is called again after every round over the whole cumulative
    /// result list, and `plannedReads` keys fetched page text by number — a number that
    /// shifted between rebuilds would attach a decisive page to the wrong source, which
    /// is worse than dropping it. Append-only holds because every filter downstream of
    /// the numbering (dedupe by first occurrence, the per-domain cap, the pool cap)
    /// keeps earlier survivors when later results arrive: a new result can only add a
    /// tail, never reorder or displace what a previous round already numbered. Any new
    /// filter must preserve that property or key `plannedReads` by URL instead.
    static func combined(linked: [Source], results: [Any]) -> [Source] {
        guard !linked.isEmpty else { return EvidenceExtractor.sources(from: results) }
        // Compared by `canonicalKey`, not by the raw string. A URL pasted out of a
        // browser carries what the address bar added — a fragment, a trailing slash, a
        // `utm_` tag — and the search engine returns the canonical form without it. Byte
        // equality calls those two pages and numbers one document twice, which is the
        // exact thing this function exists to stop.
        let already = Set(linked.map { SourceHarvester.canonicalKey(for: $0.url) })
        let found = EvidenceExtractor.sources(from: results)
            .filter { !already.contains(SourceHarvester.canonicalKey(for: $0.url)) }
        // Numbered here rather than through `startingAt`, because the filter above can
        // drop an entry and the numbering has to be settled after that — two places
        // assigning numbers to one list is how a gap gets in.
        return linked + found.enumerated().map { offset, source -> Source in
            var renumbered = source
            renumbered.number = linked.count + 1 + offset
            return renumbered
        }
    }

    /// Attaches planner-requested page texts to a rebuilt source list, by number.
    ///
    /// The deep loop rebuilds the sources from raw results after every round, so reads
    /// are kept beside the list in a `[number: text]` map and applied where the list is
    /// consumed: the budget check (which must count what the reads cost), the digest
    /// (which must mark what is already read), and the final harvest. A number that no
    /// longer names a source — the extractor's cap dropped it — is ignored rather than
    /// resurrected.
    static func applyingReads(_ reads: [Int: String], to sources: [Source]) -> [Source] {
        guard !reads.isEmpty else { return sources }
        var applied = sources
        for index in applied.indices {
            guard let text = reads[applied[index].number], !text.isEmpty else { continue }
            applied[index].fullText = text
        }
        return applied
    }

    /// A name for a linked source: the host and path the user typed.
    ///
    /// Built from the URL rather than from the page, because this is the line the reader
    /// scans to see where a claim came from, and the address is the thing they will
    /// recognise — they pasted it. Taking it from the page's own `<title>` would also
    /// work, and every search hit's title arrives that way, but there is no reason to
    /// introduce fetched text into a field the URL already answers.
    static func linkTitle(for url: String) -> String {
        guard let components = URLComponents(string: url), let host = components.host else {
            return HostileText.stripped(ResearchContext.shorten(url, to: 120))
        }
        let name = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        let path = components.path
        // `components.path` percent-decodes, so a pasted link can smuggle a bidi override
        // (…%E2%80%AE) or a NUL into the title through the path; strip like every other
        // displayed field. The title is what the source list shows, never a fetch target.
        return HostileText.stripped(
            ResearchContext.shorten(path.isEmpty || path == "/" ? name : name + path, to: 120))
    }

    /// Reads the pages the question linked to, and turns the ones that answered into
    /// this turn's first sources.
    ///
    /// A link that could not be read does **not** become a source. A numbered entry with
    /// no text is a citation target the model cannot use and a line in the source list
    /// that claims the answer rests on a page nobody read; the honest report is a notice
    /// saying the link was not read, which is what this does. Same posture as the rest of
    /// page reading: never throws, because a page that will not load is not a failure of
    /// the research turn.
    ///
    /// - Returns: the pages that answered, and how many were **asked for**. The two are
    ///   different numbers and the caller needs both: the reads are the evidence, and the
    ///   attempts are what came out of the turn's page budget. A link that failed still
    ///   spent a request and still reached a host, so counting only the successes would
    ///   let a question full of dead links push the turn past a ceiling documented as
    ///   being about requests as well as context.
    ///
    /// A link-bearing turn deliberately pays two reader handshakes: this one before the
    /// plan, and `readPages`'s afterwards for the pages behind the search results. They
    /// are separated by the planning call, so holding a session open across it would mean
    /// keeping an MCP connection alive through the slowest stage of the turn to save one
    /// handshake — and `PageReaderFactory` hands back a reader, not a live session to
    /// pass around. The cost is one extra round trip on a turn that is already fetching
    /// pages.
    private func readLinkedPages(in question: String, settings: ProviderSettings)
        async -> (read: [Source], attempted: Int) {
        let links = SourceHarvester.links(inQuestion: question, limit: Self.maxLinks)
        guard !links.isEmpty else { return ([], 0) }
        // The privacy setting decides, even here. Reading is the one thing Vervellum does
        // that reaches a host the user did not configure, and a link in a question is
        // still that — so a user who turned it off is told their link was left rather
        // than having it fetched on their behalf.
        //
        // Asked before the count below, not after: with reading off, no link is read at
        // all, and adding "some links were past the limit" on top of that would offer a
        // reason that is not the reason.
        guard settings.pageReading != .off else {
            trace.log("Question carries \(links.count) link(s), but page reading is off")
            update { $0.addNotice(.linkReadingOff) }
            return ([], 0)
        }
        if SourceHarvester.linkCount(inQuestion: question) > links.count {
            trace.log("Question carries more than \(Self.maxLinks) links; "
                      + "reading the first \(links.count)")
            update { $0.addNotice(.linkNotRead) }
        }

        let reader: PageReading?
        do {
            reader = try PageReaderFactory.make(settings: settings, readerKey: environment.readerKey,
                                                trace: trace, transport: transport)
            try await reader?.connect()
        } catch {
            trace.warn("Link reading unavailable: \(ResearchError.safeLabel(for: error))")
            update { $0.addNotice(.linkNotRead) }
            return ([], 0)
        }
        guard let reader else {
            update { $0.addNotice(.linkNotRead) }
            return ([], 0)
        }

        // Numbered from one only to key the reader's result; the survivors are numbered
        // again below, so a link that did not answer leaves no hole.
        let asked = links.enumerated().map { offset, url in
            Source(number: offset + 1, url: url, title: Self.linkTitle(for: url), snippet: "")
        }
        // Counted twice over: `pagesAttempted` for the turn's record, `pagesInFlight`
        // for what is happening now. This read runs while the stage is still
        // `.planning`, so without the second the panel says "Planning searches" for as
        // long as three fetches take — see `ResearchTurn.pagesInFlight`.
        update {
            $0.pagesAttempted = asked.count
            $0.pagesInFlight = asked.count
        }
        let started = trace.elapsed
        let pages = await reader.read(asked)
        trace.log("Read \(links.count) linked page(s) via \(reader.readerName) in "
                  + String(format: "%.1fs", trace.elapsed - started))

        var sources: [Source] = []
        for source in asked {
            guard let text = pages[source.number], !text.isEmpty else { continue }
            var read = source
            read.number = sources.count + 1
            read.snippet = ResearchContext.shorten(text, to: Self.linkedSnippetCharacters)
            read.fullText = text
            sources.append(read)
        }
        // Zeroed here rather than the moment `read` returned, so that the one snapshot
        // carries both the end of the fetch and its result. Clearing it on its own
        // publishes a frame in which nothing is in flight and nothing has been read
        // yet — a flicker back to the bare stage label — and costs an extra publish to
        // do it.
        update {
            $0.pagesInFlight = 0
            $0.pagesRead = sources.count
        }
        trace.log("Linked pages read: \(sources.count) of \(asked.count)")
        if sources.count < asked.count { update { $0.addNotice(.linkNotRead) } }
        return (sources, asked.count)
    }

    /// Reads the pages behind the highest-ranked search results, when page reading is on.
    ///
    /// Best-effort throughout, and deliberately so. A reader that cannot be built (a
    /// missing key, an unusable endpoint), a handshake that fails, a page behind a
    /// consent wall — none of those fails the turn. They leave every source with its
    /// snippet, which is exactly the behaviour of the mode that is off, and the notice
    /// says so rather than the run collapsing over an enrichment.
    ///
    /// `budget` is what is left of the turn's page allowance after the question's own
    /// links and the deep rounds' requested reads; `alreadyRead` is how many pages the
    /// turn already has text for, and is what keeps the `noPagesRead` notice honest —
    /// "no page could be read" must not be said over a turn that read the page the user
    /// pasted, or one whose rounds read what they asked for.
    private func readPages(_ sources: [Source],
                           settings: ProviderSettings,
                           budget: Int,
                           alreadyRead: Int) async -> [Source] {
        // Said out loud, because the alternative is a turn whose sources all kept their
        // snippets with nothing anywhere to explain it. The links spending the whole
        // allowance is the one way that happens with reading switched on, and the notice
        // the reader does get is about the *links* — it says nothing about the pages
        // behind the search results also being left.
        if settings.pageReading != .off, budget <= 0, sources.contains(where: { !$0.wasRead }) {
            trace.log("Page budget already spent by the question's links; "
                      + "search-result pages left unread")
        }
        guard settings.pageReading != .off, !sources.isEmpty, budget > 0 else { return sources }

        // Which pages this will fetch, decided before the reader is built rather than
        // after. A turn whose links filled the budget — or a link-only turn, which an
        // empty plan now produces — has nothing unread left, and the MCP reader's
        // handshake is a real request: paying for one on a path that provably fetches
        // nothing costs a round trip and invents a failure surface, since a handshake
        // that fails would warn about reading this turn never intended to do.
        //
        // Skipping what is already read is also what stops a linked page being fetched
        // twice: the linked sources sit at the front of this list and arrive carrying
        // their text.
        //
        // And a search result is a URL nobody in this conversation typed. The question's
        // own links may point wherever the user pointed them, `http://localhost:3000`
        // included — that is the feature working. A URL that arrived from a search
        // engine has no such licence: fetching `http://192.168.1.1/admin` because a page
        // won a search slot would probe the user's own network and hand what it found to
        // the model provider as evidence. The address on the far side of a redirect is
        // held to the same rule inside the reader, which is the only other way one
        // arrives unasked.
        // One consequence worth naming: a question's own link that failed in the linked
        // pass (an empty text — a dev server that was briefly down) is unread, so it
        // would otherwise be retried here. If it is private, it no longer is. That is
        // the policy working rather than an oversight — this pass cannot tell the
        // question's links from the search results — and it costs a retry the linked
        // pass already had its chance at.
        let targets = Array(readableTargets(in: sources).prefix(max(0, budget)))
        guard !targets.isEmpty else {
            // Nothing survived the filter, so nothing will be fetched — and that is the
            // one turn where reading visibly did nothing. It gets the sentence a reader
            // that fetched and failed would get, rather than silence: before this pass
            // learned to refuse an address, these pages reached the reader and came back
            // empty, which is what raised the notice. Refusing earlier must not also
            // mean explaining less. `alreadyRead` keeps it honest — a turn that read the
            // page the user pasted is not a turn that read nothing.
            if alreadyRead == 0 { update { $0.addNotice(.noPagesRead) } }
            return sources
        }

        let (enriched, read) = await performReads(targets, in: sources, settings: settings)
        // One honesty rule for every failure shape — reader broken, fetches empty,
        // targets filtered out: "no page could be read" is said exactly when the turn
        // has no page text. A reader that could not be built used to raise this even
        // over a turn that had read the question's links, which was the one claim the
        // notice exists not to make.
        if read == 0, alreadyRead == 0 { update { $0.addNotice(.noPagesRead) } }
        return enriched
    }

    /// The sources a fetch is both permitted and meaningful for: unread, fetchable,
    /// and publicly routable. Shared by the rank-order fill and the deep rounds'
    /// by-number requests, so the two never drift on what may be fetched.
    ///
    /// A search result is a URL nobody in this conversation typed. The question's
    /// own links may point wherever the user pointed them, `http://localhost:3000`
    /// included — that is the feature working. A URL that arrived from a search
    /// engine has no such licence: fetching `http://192.168.1.1/admin` because a page
    /// won a search slot would probe the user's own network and hand what it found to
    /// the model provider as evidence. The address on the far side of a redirect is
    /// held to the same rule inside the reader, which is the only other way one
    /// arrives unasked.
    /// One consequence worth naming: a question's own link that failed in the linked
    /// pass (an empty text — a dev server that was briefly down) is unread, so it
    /// would otherwise be retried here. If it is private, it no longer is. That is
    /// the policy working rather than an oversight — this pass cannot tell the
    /// question's links from the search results — and it costs a retry the linked
    /// pass already had its chance at.
    private func readableTargets(in sources: [Source]) -> [Source] {
        sources.filter { source in
            guard !source.wasRead else { return false }
            // Two different skips, so the trace does not report a malformed URL as a
            // private one and send whoever reads it looking in the wrong place.
            guard let url = DirectPageReader.fetchableURL(source.url) else {
                trace.log("Page read skipped: not a fetchable address")
                return false
            }
            // The address itself stays out of the log, as in the reader's own refusal.
            guard DirectPageReader.isPubliclyRoutable(url) else {
                trace.log("Page read skipped: not a public address")
                return false
            }
            return true
        }
    }

    /// Reads the pages a deep round asked for by source number.
    ///
    /// Returns the texts keyed by source number rather than attaching them: the caller
    /// rebuilds the source list from raw results after every round, and anything
    /// attached here would be discarded by the next rebuild. `attempted` is what came
    /// out of the page budget — requests and context are spent whether or not the page
    /// answered, matching the rule the question's own links are charged by.
    private func readPlannedPages(_ numbers: [Int],
                                  in sources: [Source],
                                  settings: ProviderSettings,
                                  budget: Int) async -> (texts: [Int: String], attempted: Int) {
        // In the model's order, not the source list's: the request is a priority
        // list, and when the budget takes only some of it, the ones it named first
        // are the ones it wanted most.
        let requested = readableTargets(in: sources)
            .filter { numbers.contains($0.number) }
            .sorted { left, right in
                let leftIndex = numbers.firstIndex(of: left.number) ?? .max
                let rightIndex = numbers.firstIndex(of: right.number) ?? .max
                return leftIndex < rightIndex
            }
        let targets = Array(requested.prefix(max(0, budget)))
        guard !targets.isEmpty else { return ([:], 0) }
        trace.log("Round asked for \(numbers.count) page(s) by number; reading \(targets.count)")
        let (enriched, _) = await performReads(targets, in: sources, settings: settings)
        var texts: [Int: String] = [:]
        for source in enriched where targets.contains(where: { $0.number == source.number }) {
            if let text = source.fullText, !text.isEmpty { texts[source.number] = text }
        }
        return (texts, targets.count)
    }

    /// Fetches `targets` and attaches the texts to the sources they belong to. The
    /// shared core of every read after the question's own links: build the reader,
    /// account the attempt against the turn, attach what answered.
    ///
    /// Never throws and never raises a notice of its own. A reader that cannot be
    /// built or a page that will not load is a source that keeps its snippet — the
    /// caller decides what the turn should say about it, because the honest sentence
    /// depends on what the rest of the turn managed to read.
    private func performReads(_ targets: [Source],
                              in sources: [Source],
                              settings: ProviderSettings)
        async -> (sources: [Source], read: Int) {
        let reader: PageReading?
        do {
            reader = try PageReaderFactory.make(settings: settings, readerKey: environment.readerKey,
                                                trace: trace, transport: transport)
            try await reader?.connect()
        } catch {
            trace.warn("Page reading unavailable: \(ResearchError.safeLabel(for: error))")
            return (sources, 0)
        }
        guard let reader else { return (sources, 0) }

        update {
            $0.pagesAttempted += targets.count
            $0.pagesInFlight = targets.count
        }
        // Not `trace.stage`, which is for throwing work: reading never throws, because
        // a page that cannot be read is a source that keeps its snippet.
        let started = trace.elapsed
        let pages = await reader.read(targets)
        // Interpolate the name, format only the number — the shape the other trace lines
        // in this file already use.
        trace.log("Read pages via \(reader.readerName) in "
                  + String(format: "%.1fs", trace.elapsed - started))

        var enriched = sources
        for index in enriched.indices {
            guard let text = pages[enriched[index].number], !text.isEmpty else { continue }
            enriched[index].fullText = text
        }
        let read = pages.values.filter { !$0.isEmpty }.count
        // One snapshot for the end of the fetch and its result, as above. The count
        // moves here, in the one place reads happen, so the rank-order fill and the
        // rounds' requested reads cannot drift on how a page is tallied.
        update {
            $0.pagesInFlight = 0
            $0.pagesRead += read
        }
        trace.log("Pages read: \(read) of \(targets.count)")
        return (enriched, read)
    }

    /// The `/direct` path: one streamed call, no search, no citations.
    private func answerDirectly(chain: ModelChain,
                                question: String,
                                history: [ResearchTurn],
                                today: String,
                                attachments: (payload: [[String: String]],
                                              images: [ChatCompletionsClient.ImagePart],
                                              imageNames: [String])) async throws {
        update { $0.stage = .answering }
        var directExtra: [String: Any] = [:]
        if !attachments.payload.isEmpty { directExtra["attachments"] = attachments.payload }

        _ = try await streamAnswer(chain: chain, label: "Direct answer",
                                   prompt: ResearchPrompts.direct, answerExtra: directExtra,
                                   question: question, history: history, today: today,
                                   attachments: attachments)
        recordAnsweringModel(from: chain)
        // The same check the research path makes after its answer. A Stop pressed
        // mid-stream ends the stream rather than failing it, and without this the
        // fragment would be completed, persisted and sent as history to every later
        // turn in the thread.
        try Task.checkCancellation()
        // Citations are meaningless here, but a model that emitted a URL anyway is
        // exactly the failure the badge needs to warn about.
        update { $0.applyCitationValidation(sourceCount: 0) }
    }

    /// Records which provider produced the answer, on every turn.
    ///
    /// Called straight after the answering stage, before the assessment can move the
    /// chain on. Until now this was written only when a fallback happened, so the badge
    /// in `TurnView` appeared exactly when something had gone wrong and stayed blank the
    /// rest of the time — which is close to the opposite of what a field documented as
    /// "the model that produced the answer" is for.
    private func recordAnsweringModel(from chain: ModelChain) {
        guard let profile = chain.lastAnswered else {
            // Unreachable: every caller sits directly after a `perform` that returned,
            // and every return writes this. If it ever trips, the wiring is wrong in
            // exactly the way this function exists to fix, and a blank badge is the only
            // symptom — so fail where it can be found instead.
            assertionFailure("The answer streamed but no provider was recorded for it.")
            // And a line for the builds where that assertion is compiled out, which are
            // the ones a reader would be running when they noticed the blank badge.
            trace.warn("The answer finished with no provider recorded; the turn is unattributed.")
            return
        }
        update { turn in
            turn.model = profile.model
            // The note goes with the name, and says what the name shows: the answer came
            // from somewhere other than the selection.
            if profile.id != chain.head?.id { turn.addNotice(.modelFellBack) }
        }
    }
}
