import Foundation

/// Talks to an OpenAI-compatible Chat Completions endpoint.
///
/// Vervellum needs two different shapes from the same endpoint, and they are kept
/// separate on purpose:
///
/// * `completeJSON` — a **non-streaming** call whose whole reply must parse as one
///   JSON object. Used for the search plan and the claim assessment, where a
///   half-formed reply is worthless and strict validation is the point.
/// * `streamText` — a **streaming** call whose deltas are handed to the UI as they
///   arrive. Used for the prose answer, where the first token mattering within a
///   second is worth more than structure.
///
/// The endpoint is untrusted: it is whatever URL the user pasted. So the JSON path
/// re-parses defensively and every failure becomes a `ResearchError` naming the
/// likely fix, rather than a decoding trace the user cannot act on.
///
/// ## Optional request parameters
///
/// Two parameters improve the calls but are not universally accepted: a low
/// `temperature` (OpenAI's reasoning models reject any value but their default with
/// HTTP 400) and `response_format: json_object` for the two structured stages (some
/// gateways return 400 for a field they do not know). A rejected parameter must never
/// make a model unusable, so on the first HTTP 400 for a request that carried them the
/// call is retried once without them — safe, because a 400 arrives before any streamed
/// content — and the outcome is remembered for the rest of the turn. That memory is
/// why this is a class: a runner builds one client per turn and makes three calls
/// through it, and paying the rejected request three times would be silly.
final class ChatCompletionsClient {

    let url: URL
    let model: String
    let apiKey: String?
    /// Whether this provider was configured to be shown images. Carried on the client
    /// because the chain decides *which* provider answers, and a fallback that has no
    /// eyes must be sent the same turn without the pictures rather than a request it
    /// will reject — see `ModelProfile.sendsImages`.
    let sendsImages: Bool
    let trace: ResearchTrace
    let transport: any HTTPTransporting

    /// Whether the endpoint has, so far, accepted the optional parameters.
    private var sendsOptionalParameters = true

    /// Whether the endpoint has, so far, accepted the images.
    ///
    /// Learned rather than configured: a provider that answers 400 to a request carrying
    /// an `image_url` part has said no, and there is no reason to make it say so once per
    /// stage. Once false it stays false for the turn — see `withImages`.
    private var imagesAccepted = true

    /// Whether the most recent call dropped its images because the provider refused them.
    ///
    /// The runner reads this immediately after a stage to say on the turn that the
    /// picture was left out. `false` for a call that sent them, and for a call that had
    /// none to send.
    private(set) var withheldImages = false

    init(url: URL, model: String, apiKey: String?, sendsImages: Bool = false,
         trace: ResearchTrace, transport: any HTTPTransporting = HTTPTransport.shared) {
        self.url = url
        self.model = model
        self.apiKey = apiKey
        self.sendsImages = sendsImages
        self.trace = trace
        self.transport = transport
    }

    private var headers: [String: String] {
        guard let apiKey, !apiKey.isEmpty else { return [:] }
        return ["Authorization": "Bearer " + apiKey]
    }

    /// One image on the user message, already encoded.
    ///
    /// Built by the caller rather than read from disk here, so this file keeps knowing
    /// nothing about where an attachment's bytes live.
    struct ImagePart: Equatable {
        let mediaType: String
        let base64: String

        /// The `data:` URL an OpenAI-compatible endpoint takes in place of a link.
        /// Inline rather than hosted because the alternative is uploading the user's
        /// screenshot somewhere to get a URL for it, which is the opposite of what this
        /// app promises about where their data goes.
        var dataURL: String { "data:\(mediaType);base64,\(base64)" }
    }

    /// Whether a call made now would carry images: the user's setting, and the
    /// provider's own answer so far.
    ///
    /// Read by `ResearchRunner` before a stage so it builds the payload that matches what
    /// will actually be sent — a provider that refused a picture during the plan stage is
    /// not offered one again for the answer. The answer is only about *this* turn: a
    /// rejection is remembered on the client, which the chain builds once per run.
    var imagesWillBeSent: Bool { sendsImages && imagesAccepted }

    /// The images this provider may actually be sent.
    ///
    /// Enforced here, where every request is built, rather than left to each caller. The
    /// rule is one a caller could forget exactly once and lose a turn to: a text-only
    /// endpoint handed an `image_url` part answers 400. A caller may still filter earlier
    /// — `ResearchRunner` does, because it has to *know* whether the pictures went in
    /// order to say so on the turn — and this makes the guarantee structural rather than
    /// a matter of discipline. The 400 is not fatal either way: `withImages` retries
    /// without the picture.
    private func allowed(_ images: [ImagePart]) -> [ImagePart] {
        imagesWillBeSent ? images : []
    }

    // MARK: Structured call

    /// Sends `system` plus a JSON-encoded `payload` and decodes the reply as a JSON
    /// object.
    ///
    /// `withoutImages` is the same payload with every picture named as withheld rather
    /// than as sent. It exists for the retry `withImages` makes: a provider that refuses
    /// the pictures must be asked again with prose that does not claim they arrived, or
    /// the model is told an image accompanies a message that carries none — the setup for
    /// a confidently invented answer this app exists to prevent.
    func completeJSON(system: String, payload: Any, withoutImages: Any? = nil,
                      label: String, images: [ImagePart] = []) async throws -> [String: Any] {
        guard let userContent = Self.encodeUserContent(payload)
        else { throw ResearchError.invalidContext }
        // Encoded before the call so the retry swaps a body rather than encoding a second
        // one. Nil when there is nothing to fall back to, and the retry then reuses the
        // payload it was given.
        let textOnlyContent = withoutImages.flatMap { Self.encodeUserContent($0) }

        let response = try await withImages(label: label, hadImages: !images.isEmpty) { dropImages in
            try await self.withOptionalParameters(label: label) { optional in
                let body = Self.requestBody(model: self.model, system: system,
                                            userContent: dropImages ? (textOnlyContent ?? userContent)
                                                                    : userContent,
                                            images: dropImages ? [] : self.allowed(images),
                                            stream: false, optionalParameters: optional)
                // `"stream": false` above, so do not advertise SSE — see HTTPTransport.request.
                let request = try HTTPTransport.request(url: self.url, payload: body,
                                                        headers: self.headers,
                                                        acceptsEventStream: false)
                return try await self.trace.stage(label) {
                    try await self.transport.sendJSON(request)
                }.body
            }
        }
        let text = try Self.messageContent(from: response)
        guard let object = Self.decodeJSONObject(from: text) else {
            throw ResearchError("The model did not return the requested JSON. "
                                + "Try again, or choose a model that follows JSON instructions.")
        }
        return object
    }

    // MARK: Streaming call

    /// Streams a prose reply, invoking `onDelta` for each chunk, and returns the full
    /// accumulated text.
    ///
    /// `onDelta` is called on whichever thread the stream is being consumed on, and is
    /// deliberately *not* `@MainActor`. Marshalling belongs to the caller because the
    /// platforms answer it differently: on macOS the main actor is the main dispatch
    /// queue, but a GTK application runs a GLib main loop instead, so a `MainActor` hop
    /// there would never execute and the answer would never appear.
    ///
    /// `withoutImages` is the same payload with every picture named as withheld rather
    /// than as sent; see `completeJSON`.
    func streamText(system: String,
                    payload: Any,
                    withoutImages: Any? = nil,
                    label: String,
                    images: [ImagePart] = [],
                    onDelta: @escaping (String) -> Void) async throws -> String {
        guard let userContent = Self.encodeUserContent(payload)
        else { throw ResearchError.invalidContext }
        let textOnlyContent = withoutImages.flatMap { Self.encodeUserContent($0) }

        trace.log("\(label) started")
        let began = Date()
        // The retry is safe here too: a 400 is delivered as the response head, before
        // the first frame, so no delta has reached the caller when it is thrown. The
        // same is true of the image retry inside `withImages`.
        let reply = try await withImages(label: label, hadImages: !images.isEmpty) { dropImages in
            try await self.withOptionalParameters(label: label) { optional in
                let body = Self.requestBody(model: self.model, system: system,
                                            userContent: dropImages ? (textOnlyContent ?? userContent)
                                                                    : userContent,
                                            images: dropImages ? [] : self.allowed(images),
                                            stream: true, optionalParameters: optional)
                let request = try HTTPTransport.request(url: self.url, payload: body,
                                                        headers: self.headers,
                                                        acceptsEventStream: true)
                var reply = StreamingReply()
                do {
                    for try await event in self.transport.streamJSONEvents(request) {
                        try Task.checkCancellation()
                        if let chunk = try reply.apply(event) { onDelta(chunk) }
                    }
                } catch let error as ResearchError {
                    self.trace.warn(String(format: "%@ failed after %.2fs: %@", label,
                                           Date().timeIntervalSince(began), error.message))
                    throw error
                } catch is CancellationError {
                    throw ResearchError.cancelled
                } catch {
                    throw ResearchError.connectionFailed
                }
                return reply
            }
        }

        // Checked again *after* the loop, not only inside it. Cancelling the consuming
        // task while it is suspended in `next()` terminates the stream rather than
        // failing it: the iterator returns nil, the loop above exits normally, and the
        // in-loop check never runs because no element was delivered. Without this line
        // the fragment streamed so far would be returned — and recorded — as a whole
        // answer.
        try Task.checkCancellation()

        try Self.checkFinishReason(reply.finishReason)
        guard !reply.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ResearchError("The model returned an empty answer. Try again or choose another model.")
        }
        trace.log(String(format: "%@ completed in %.2fs, %d characters", label,
                         Date().timeIntervalSince(began), reply.text.count))
        return reply.text
    }

    /// Accumulates a streamed Chat Completions reply, one SSE event at a time.
    ///
    /// A value type with no I/O so the event rules can be unit-tested. The rule that
    /// matters most: a provider that fails mid-stream does not fail the connection —
    /// it sends one frame carrying an `error` object instead of a delta and then closes
    /// the stream cleanly, usually without `[DONE]`. Skipping that frame as "not a
    /// delta" would return the text streamed so far as if it were the whole answer, which
    /// is the silently truncated, confidently wrong outcome this app exists to prevent.
    struct StreamingReply {
        private(set) var text = ""
        private(set) var finishReason: String?

        /// Applies one event and returns the text it contributed, if any.
        mutating func apply(_ event: [String: Any]) throws -> String? {
            // The provider's own message is discarded, never surfaced: gateway errors
            // have been seen echoing request data and credentials.
            if let error = event["error"], !(error is NSNull) {
                throw ResearchError.streamInterrupted
            }
            // Usage frames carry no prose. Other missing or wrongly typed fields are
            // protocol errors, not empty deltas that can silently remove answer text.
            if event["choices"] == nil, event["usage"] is [String: Any] { return nil }
            guard let choices = event["choices"] as? [[String: Any]] else {
                throw ResearchError.invalidResponse
            }
            guard let first = choices.first else {
                guard event["usage"] is [String: Any] else { throw ResearchError.invalidResponse }
                return nil
            }
            // A later stop must not overwrite an earlier truncation or filter verdict.
            guard finishReason == nil else { throw ResearchError.invalidResponse }
            if let value = first["finish_reason"], !(value is NSNull) {
                guard let reason = value as? String else { throw ResearchError.invalidResponse }
                finishReason = reason
            }
            // Whole-response fallback must retain its finish reason and validation errors.
            if first["message"] != nil {
                guard text.isEmpty else { throw ResearchError.invalidResponse }
                let whole = try ChatCompletionsClient.messageContent(from: event)
                text = whole
                return whole
            }
            guard let value = first["delta"] else {
                guard first["finish_reason"] is String else { throw ResearchError.invalidResponse }
                return nil
            }
            guard let delta = value as? [String: Any] else { throw ResearchError.invalidResponse }
            if let role = delta["role"], !(role is String) { throw ResearchError.invalidResponse }
            guard let content = delta["content"], !(content is NSNull) else { return nil }
            guard let chunk = content as? String else { throw ResearchError.invalidResponse }
            guard !chunk.isEmpty else { return nil }
            text += chunk
            return chunk
        }
    }

    // MARK: Request shaping

    /// Runs `attempt`, and once more without the images if the provider answered HTTP
    /// 400.
    ///
    /// The same rule as `withOptionalParameters`, for the same reason and with a worse
    /// outcome if it is missing: a rejected parameter is a nuisance, and a rejected image
    /// used to be the whole turn. Plenty of OpenAI-compatible endpoints are text-only,
    /// and they answer 400 to a request carrying an `image_url` part — which is exactly
    /// why the setting existed, and why sending images by default would otherwise fail
    /// every question to such an endpoint. The 400 arrives before any content, so
    /// dropping the picture and trying again costs one request and cannot duplicate
    /// prose.
    ///
    /// The second attempt is given `dropImages: true` rather than reading a flag off
    /// `self`, because the caller holds the payload that has to change with it: the
    /// request that goes without pictures must also stop claiming they were sent.
    private func withImages<T>(label: String,
                               hadImages: Bool,
                               _ attempt: (_ dropImages: Bool) async throws -> T) async throws -> T {
        withheldImages = false
        do {
            return try await attempt(false)
        } catch let error as ResearchError
            where error == .badRequest && hadImages && sendsImages && imagesAccepted {
            // Factual until the retry answers: the 400 may be about the optional
            // parameters, the model name or the endpoint rather than the picture.
            trace.log("\(label): the request with images returned 400; retrying without them")
            // The retry is the proof. Recording the rejection before it runs meant a
            // second failure — a 400 caused by a wrong model name rather than the
            // picture, a dead endpoint — still marked the provider as refusing images
            // for the rest of the turn, and a later stage was not offered one it might
            // have accepted. `withheldImages` is read only after a successful stage, so
            // it describes a retry that actually answered.
            let value = try await attempt(true)
            // Remembered for the rest of the turn: a provider that has said no once
            // will say it again, and re-learning it in every stage would cost a request
            // each.
            imagesAccepted = false
            withheldImages = true
            return value
        }
    }

    /// Runs `attempt` with the optional parameters, and once more without them if the
    /// provider answered HTTP 400 — see the type's documentation.
    private func withOptionalParameters<T>(label: String,
                                           _ attempt: (_ optional: Bool) async throws -> T) async throws -> T {
        guard sendsOptionalParameters else { return try await attempt(false) }
        do {
            return try await attempt(true)
        } catch let error as ResearchError where error == .badRequest {
            sendsOptionalParameters = false
            trace.log("\(label): the provider rejected the request; retrying without optional parameters")
            return try await attempt(false)
        }
    }

    /// The request body for one call.
    ///
    /// `optionalParameters` adds the two fields not every endpoint accepts: a low
    /// temperature — these calls are extraction and adjudication, not composition, and
    /// sampling variance there shows up as flaky validation — and, for the non-streaming
    /// JSON stages, `response_format: json_object`, which stops a model wrapping the
    /// object in a fence or a sentence of commentary at the source. The word "JSON"
    /// that OpenAI requires in the prompt when that mode is on is in `ResearchPrompts`.
    static func requestBody(model: String,
                            system: String,
                            userContent: String,
                            images: [ImagePart] = [],
                            stream: Bool,
                            optionalParameters: Bool) -> [String: Any] {
        // A plain string when there are no images, and only then. The parts array is the
        // newer shape and every vision-capable endpoint takes it, but plenty of the
        // OpenAI-compatible servers this app is pointed at — a local llama.cpp, an older
        // gateway — accept only a string and fail the request outright on an array. A
        // turn with nothing attached must send exactly the bytes it sent before this
        // feature existed.
        let userContentValue: Any = images.isEmpty
            ? userContent
            : [["type": "text", "text": userContent] as [String: Any]]
                + images.map { image in
                    ["type": "image_url",
                     "image_url": ["url": image.dataURL]] as [String: Any]
                }
        var body: [String: Any] = [
            "model": model,
            "stream": stream,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": userContentValue],
            ],
        ]
        if optionalParameters {
            body["temperature"] = stream ? 0.4 : 0.2
            if !stream { body["response_format"] = ["type": "json_object"] }
        }
        return body
    }

    /// The user message: the context payload as JSON text.
    ///
    /// Keys are sorted so the same inputs produce the same bytes. Unsorted, the
    /// question's position relative to a 70 KB evidence block would depend on Swift's
    /// per-process hash seed, which made two runs of one question send different prompts,
    /// defeated deterministic replay when diagnosing a bad answer, and defeated any
    /// prefix caching a provider offers across retries. Sorted, `evidence` precedes
    /// `question`, which is also where long-context guidance says the query belongs.
    static func encodeUserContent(_ payload: Any) -> String? {
        guard JSONSerialization.isValidJSONObject(payload),
              let encoded = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]),
              encoded.count <= ResearchContext.maxCharacters
        else { return nil }
        return String(data: encoded, encoding: .utf8)
    }

    // MARK: Response shaping

    /// The assistant message text from a non-streaming Chat Completions response.
    static func messageContent(from response: [String: Any]) throws -> String {
        guard let choices = response["choices"] as? [[String: Any]], let first = choices.first else {
            // A provider that returns its own error object instead of `choices` is the
            // single most common misconfiguration (wrong path, wrong model name).
            throw ResearchError("The model endpoint did not return a completion. "
                                + "Check the endpoint path and model name in \(SettingsGuidance.providers).")
        }
        try checkFinishReason(first["finish_reason"] as? String)
        guard let message = first["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw ResearchError.invalidResponse
        }
        return content.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func checkFinishReason(_ reason: String?) throws {
        switch reason {
        case "length":
            throw ResearchError("The model's reply was cut off by its output limit. "
                                + "Try a shorter question or a model with a larger output limit.")
        case "content_filter":
            throw ResearchError("The model's provider filtered the reply. Try rephrasing the question.")
        case "stop":
            return
        default:
            throw ResearchError.streamInterrupted
        }
    }

    /// Decodes a JSON object from a model reply, tolerating the three things models do
    /// even when told not to: wrapping the object in a ```json fence, prefixing it with
    /// a sentence of commentary, and — for a reasoning model served through a gateway
    /// that leaks its scratchpad — preceding it with a `<think>` block.
    static func decodeJSONObject(from text: String) -> [String: Any]? {
        // Parse valid JSON before recovery so literal reasoning tags remain data.
        if let object = parseObject(text) { return object }
        var candidate = stripReasoning(text).trimmingCharacters(in: .whitespacesAndNewlines)
        if candidate.hasPrefix("```") {
            candidate = stripFence(candidate)
        }
        if let object = parseObject(candidate) { return object }
        // Fall back to the brace-balanced runs, in order, until one parses. The *first*
        // run is not enough on its own: a preamble that quotes the expected shape —
        // `{"reading": ..., "searches": [...]}` with literal ellipses — is balanced and
        // unparseable, and the real object follows it.
        var from = candidate.startIndex
        while let range = objectRange(in: candidate, from: from) {
            if let object = parseObject(String(candidate[range])) { return object }
            from = range.upperBound
        }
        return nil
    }

    private static func parseObject(_ text: String) -> [String: Any]? {
        guard let data = text.data(using: .utf8) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    /// Removes `<think>…</think>` and `<reasoning>…</reasoning>` blocks, which some
    /// OpenAI-compatible servers pass through in the content rather than in a
    /// separate field. Only the JSON stages are affected: the streamed answer shows
    /// whatever the model wrote.
    static func stripReasoning(_ text: String) -> String {
        guard let regex = reasoningBlock else { return text }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: "")
    }

    private static let reasoningBlock = try? NSRegularExpression(
        pattern: #"(?is)^\s*<(think|reasoning)>.*?</\1>\s*"#)

    /// Removes a surrounding ``` fence.
    ///
    /// Handles the one-line form — ```` ```json {"a": 1} ``` ```` — separately, because
    /// dropping "the first line" there discards the entire object and leaves nothing to
    /// parse. Models produce that shape often enough for a short reply.
    private static func stripFence(_ text: String) -> String {
        var lines = text.components(separatedBy: .newlines)
        if lines.count == 1 {
            var single = Substring(text)
            single = single.drop(while: { $0 == "`" })
            while let last = single.last, last == "`" { single = single.dropLast() }
            // Drop an info string such as `json` that is now leading the content.
            let trimmed = single.trimmingCharacters(in: .whitespaces)
            if let brace = trimmed.firstIndex(where: { $0 == "{" || $0 == "[" }) {
                return String(trimmed[brace...])
            }
            return trimmed
        }
        if lines.first?.hasPrefix("```") == true { lines.removeFirst() }
        while let last = lines.last, last.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeLast() }
        if lines.last?.trimmingCharacters(in: .whitespaces).hasPrefix("```") == true { lines.removeLast() }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The substring from the first `{` to its matching `}`, ignoring braces inside
    /// string literals so a brace in prose content cannot end the scan early.
    static func outermostObject(in text: String) -> String? {
        objectRange(in: text, from: text.startIndex).map { String(text[$0]) }
    }

    private static let objectRecoveryStartLimit = 64
    private static let objectRecoveryCharacterLimit = 8_000_000

    /// The range of the first brace-balanced run at or after `from`.
    ///
    /// Each opening brace gets its own attempt. A model can leave a brace open in a
    /// prose preamble and then emit a complete JSON object; treating that first brace as
    /// the only possible start would hide the valid reply that follows it. Both limits
    /// are defensive: the HTTP response itself is smaller, and retrying every unmatched
    /// brace in a corrupt response would otherwise make this scan quadratic.
    static func objectRange(in text: String, from: String.Index) -> Range<String.Index>? {
        var searchStart = from
        var startsRemaining = objectRecoveryStartLimit
        var charactersRemaining = objectRecoveryCharacterLimit
        while startsRemaining > 0,
              charactersRemaining > 0,
              let start = text[searchStart...].firstIndex(of: "{") {
            startsRemaining -= 1
            if let range = balancedObjectRange(in: text, startingAt: start,
                                               remaining: &charactersRemaining) {
                return range
            }
            searchStart = text.index(after: start)
        }
        return nil
    }

    private static func balancedObjectRange(
        in text: String,
        startingAt start: String.Index,
        remaining: inout Int
    ) -> Range<String.Index>? {
        var depth = 0
        var inString = false
        var escaped = false
        var index = start
        while index < text.endIndex, remaining > 0 {
            remaining -= 1
            let character = text[index]
            if escaped {
                escaped = false
            } else if character == "\\" && inString {
                escaped = true
            } else if character == "\"" {
                inString.toggle()
            } else if !inString {
                if character == "{" { depth += 1 }
                if character == "}" {
                    depth -= 1
                    if depth == 0 { return start..<text.index(after: index) }
                }
            }
            index = text.index(after: index)
        }
        return nil
    }
}
