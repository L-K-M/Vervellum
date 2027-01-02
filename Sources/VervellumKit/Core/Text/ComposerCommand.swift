import Foundation

/// A slash command typed into the composer.
///
/// Slash commands exist because the panel is summoned by a shortcut and dismissed by
/// one: reaching for a toolbar button breaks the flow that made the shortcut worth
/// having. Everything reachable from the header is therefore also reachable by
/// typing, and the composer's own placeholder advertises it.
///
/// Parsing is deliberately strict. A leading slash only counts as a command when the
/// word that follows is one Vervellum knows — otherwise "/etc/hosts is world
/// readable, right?" would silently become an unknown-command error instead of a
/// question.
///
/// Pure and dependency-free, so it is fully unit-testable.
enum ComposerCommand: Equatable {
    /// A question to research.
    ///
    /// `level` is the level *this question* is asked at, and nil is the answer most of
    /// the time: it means "whatever the selector is set to", which is the sticky
    /// preference the panel's chip writes. A non-nil level comes from the reader having
    /// typed one — `/no-search why is the sky blue` — and is deliberately a **one-shot
    /// override**: it does not move the chip.
    ///
    /// That is the opposite of how `/model` behaves, and the difference is the point.
    /// `/model` names a persistent piece of configuration, and typing it is how you
    /// change it. A level is a property of the question you are asking now, and the one
    /// that would hurt to make sticky by accident is `/no-search`: a reader who asked
    /// one throwaway question without search would otherwise have silently turned a
    /// citation tool into an unsourced one for every question after it.
    case ask(String, level: ResearchLevel?)
    case newThread
    case openHistory
    case openSettings
    case copyLastAnswer
    case showHelp
    /// Choose which configured model provider answers from here on. An empty name
    /// means "show me what there is" rather than "pick the one called nothing".
    case selectModel(String)

    /// One command as the completion list shows it.
    ///
    /// A named struct rather than a tuple: a key path cannot reference a tuple element
    /// (`\.name` on `(name: String, …)` is rejected outright), which rules out both
    /// `ForEach(_:id:)` and `map(\.name)` — and both are wanted.
    struct Entry: Identifiable, Equatable {
        var name: String
        var summary: String
        var id: String { name }
    }

    /// Commands offered in the composer's completion list.
    ///
    /// The four levels lead, in the order the selector shows them, and they are
    /// generated from `ResearchLevel` rather than typed: the list and the chip describe
    /// the same four things, and a summary written twice is a summary that disagrees
    /// with itself after the first edit.
    ///
    /// Only the canonical command word gets a row. `/direct`, `/deep-research`,
    /// `/agent-research` and `/new` still work — `parse` knows them — but listing
    /// them would put seven rows in front of a reader looking for four levels, and a
    /// second name under the one command that starts a thread, which is the confusion
    /// this whole change exists to remove.
    static let catalogue: [Entry] = ResearchLevel.ordered.map {
        Entry(name: $0.command, summary: $0.summary)
    } + [
        Entry(name: "model", summary: "List the configured models, or switch to one by name"),
        Entry(name: "clear", summary: "Start a fresh thread"),
        Entry(name: "history", summary: "Search earlier threads"),
        Entry(name: "settings", summary: "Open Vervellum Settings"),
        Entry(name: "copy", summary: "Copy the last answer with its sources"),
        Entry(name: "help", summary: "List the commands"),
    ]

    /// The words `parse`'s switch below answers to, and which therefore cannot also name
    /// a research level: the level table is consulted first, so a level word equal to one
    /// of these would take it permanently and silently.
    ///
    /// Here rather than in the test that enforces it, so the list a reader must keep in
    /// step sits directly above the switch it mirrors. `testEveryReservedWordIsStillA`
    /// `Command` catches a word that leaves the switch but stays here; a word added to
    /// the switch and not added here is the half no test can see, which is what the
    /// adjacency is for.
    static let reservedWords: Set<String> = [
        "model", "models", "new", "clear", "history", "threads",
        "settings", "prefs", "preferences", "copy", "help", "?",
    ]

    /// The one whitespace definition every command-text scan in this type uses.
    ///
    /// `parse` used `Character.isWhitespace` for its interior split while `commandWord`
    /// used `CharacterSet.whitespacesAndNewlines` for its trim and interior test, and the
    /// two disagree on pasted format characters depending on platform: U+200B is in
    /// Darwin's set but is not `isWhitespace`, and is absent from the Linux set — so a
    /// command word carrying one could parse one way and complete another, and Return
    /// could send a half-typed command to the model as a question. The invisible format
    /// characters (ZWSP, ZWNJ, ZWJ, word joiner, BOM) are unioned in explicitly so the
    /// shared set means the same thing on every platform, and one predicate asked of a
    /// `Character` scalar by scalar keeps the paths from drifting again.
    private static let whitespace = CharacterSet.whitespacesAndNewlines
        .union(CharacterSet(charactersIn: "\u{200B}\u{200C}\u{200D}\u{2060}\u{FEFF}"))
    private static func isWhitespace(_ character: Character) -> Bool {
        character.unicodeScalars.allSatisfy { whitespace.contains($0) }
    }

    /// Parses composer text. Returns nil for input that is only whitespace.
    static func parse(_ input: String) -> ComposerCommand? {
        let trimmed = input.trimmingCharacters(in: Self.whitespace)
        guard !trimmed.isEmpty else { return nil }
        guard trimmed.hasPrefix("/") else { return .ask(trimmed, level: nil) }

        let body = trimmed.dropFirst()
        let split = body.firstIndex(where: Self.isWhitespace)
        let word = String(split.map { body[..<$0] } ?? body).lowercased()
        let rest = split.map { String(body[$0...]).trimmingCharacters(in: Self.whitespace) } ?? ""

        // A level word is argument-wanting: the bare word names a level with no question
        // yet, so the composer keeps the text rather than sending "/deep-rounds" to a
        // model as prose. `isHalfTypedCommand` reads the nil and declines to withhold
        // Return a second time.
        //
        // Asked before the switch, and through `ResearchLevel.named`, so the canonical
        // words and the older aliases are one lookup against one table. Spelling seven
        // cases out here is how the list and the parser drift.
        if let level = ResearchLevel.named(word) {
            return rest.isEmpty ? nil : .ask(rest, level: level)
        }

        switch word {
        case "model", "models":
            // Unlike "/direct", a bare "/model" is a complete request: list them.
            return .selectModel(rest)
        case "clear", "new":
            return .newThread
        case "history", "threads":
            return .openHistory
        case "settings", "prefs", "preferences":
            return .openSettings
        case "copy":
            return .copyLastAnswer
        case "help", "?":
            return .showHelp
        default:
            // Not a command Vervellum knows: it is part of the question.
            return .ask(trimmed, level: nil)
        }
    }

    /// Command names matching a partially typed `/prefix`, for the completion list.
    ///
    /// Nil when the input is not a bare command word being typed — and nil, not `[]`,
    /// when it is one that matches nothing. A caller holding a list is holding rows, so
    /// nothing has to decide what an empty completion card would look like.
    static func completions(for input: String) -> [Entry]? {
        guard let prefix = commandWord(of: input) else { return nil }
        // Both sides lowered. Every catalogue name is lowercase today, so this is a
        // no-op — but `parse` matches case-insensitively, and a name that arrived
        // capitalised would otherwise submit fine while never appearing in the list.
        let matches = catalogue.filter { $0.name.lowercased().hasPrefix(prefix) }
        return matches.isEmpty ? nil : matches
    }

    /// A slash and one unbroken word: `/`, `/h`, `/model`. Not `/model gpt-4o`, and not
    /// prose that happens to contain a slash.
    ///
    /// One function because two things depend on it and they must not drift, and each
    /// asks something *narrower* than this rather than the same question: the completion
    /// list can only open on one of these inputs — a bare word matching no command, `/zzz`,
    /// keeps it shut — and `isHalfTypedCommand` only withholds Return inside them, not for
    /// every one. So this is the ceiling on both, not their definition. Widening it widens
    /// both, which is the right coupling: it is what "still typing the command word" means.
    static func isBareCommandWord(_ input: String) -> Bool { commandWord(of: input) != nil }

    /// The lowercased word after the slash, or nil when `input` is not a bare command
    /// word at all.
    ///
    /// One home for the trim and the interior scan. `completions(for:)` asked
    /// `isBareCommandWord` and then re-derived the same trimmed word for itself, so the
    /// character set was named twice a few lines apart — which is the shape of the bug
    /// this predicate was extracted to fix in the first place, at one remove.
    private static func commandWord(of input: String) -> String? {
        // The edges and the interior scan ask the one shared set and predicate above —
        // `parse` splits on `isWhitespace(_:)`, which is defined over that set, so a
        // character the two ever disagreed about would be a command to one and prose to
        // the other. They did once: trimming `CharacterSet.whitespaces` while testing
        // `Character.isWhitespace` left `/h\n` failing the interior test where `/h `
        // passed it, so a half-typed command plus Shift-Return closed the list, escaped
        // the withhold, and went to the model as the question "/h". Naming the set twice
        // fixed that case and left the general shape of it — two different notions of
        // whitespace, agreeing today because Foundation's `Z*` and Unicode's `White_Space`
        // happen to line up on everything a keyboard produces. Asking one set removes the
        // question rather than answering it again for the next character somebody pastes.
        let trimmed = input.trimmingCharacters(in: whitespace)
        guard trimmed.hasPrefix("/"),
              !trimmed.dropFirst().contains(where: Self.isWhitespace)
        else { return nil }
        return String(trimmed.dropFirst()).lowercased()
    }

    /// Where ↑/↓ moves the highlight in a completion list of `count` rows.
    ///
    /// `count <= 0` answers nil whatever `current` holds. An empty list cannot hold a
    /// highlight, and an index left over from the list it replaced is no exception — the
    /// view relies on that to keep a collapsed list safe.
    ///
    /// Pure and here rather than in the view so the edges are testable on both platforms,
    /// because the edges are the whole design:
    ///
    /// * **Nothing is highlighted to begin with**, as far as this function is concerned:
    ///   it is told the current row and answers with the next one, and "no row" is a
    ///   state it both accepts and returns. Whether a list *offers* a row unasked is
    ///   `offeredRowIndex`'s question, not this one — and the answer there is the same
    ///   rule read from the other end, since Return accepts a highlighted row and
    ///   preselecting under a finished `/clear` would fill the field instead of starting
    ///   a thread.
    /// * **↓ enters at the top, ↑ enters at the bottom**, the way a menu opened upward
    ///   behaves.
    /// * **↑ off the top returns to nothing highlighted** rather than wrapping. Wrapping
    ///   would leave no way back to plain typing without the mouse. A further ↑ then
    ///   enters at the bottom again, by the rule above — which is not the wrap this
    ///   forbids, because the state in between is a real one: nothing is highlighted, and
    ///   Return submits rather than accepting. Going 0 → last in a single press would
    ///   skip past it.
    /// * **↓ off the bottom stays**, because there is nowhere below the list to go.
    static func moveSelection(_ current: Int?, up: Bool, count: Int) -> Int? {
        guard count > 0 else { return nil }
        let last = count - 1
        switch (up, current) {
        case (false, nil): return 0
        case (true, nil): return last
        // Both ends are clamped on both paths, because an index that is out of range is
        // the same hazard whichever way it points: it highlights nothing, and the view's
        // own `indices.contains` guard then falls through to submitting the draft — with
        // a half-typed slash command in the field. Before the clamping, `-1` was the one
        // negative the down path survived, `min(-1 + 1, last)` having landed on `0` by
        // luck, and `-2` and below came back negative.
        // `index >= last` before the step, not `min` after it: this function's whole job
        // is to take any integer and return a safe one, and `Int.max + 1` traps rather
        // than clamping. The one input it exists to survive should not be the one input
        // that crashes.
        case (false, let index?): return index >= last ? last : max(index + 1, 0)
        case (true, let index?):
            // An index left over from a longer list must step up from the last row that
            // exists, not from where it used to be: stepping up from 9 in a two-row list
            // would return 8. A negative clamps to 0 and then deselects, on purpose: it
            // is a row that no longer exists rather than "nothing highlighted" the way
            // `nil` is, so ↑ hands typing back instead of entering at the bottom.
            let clamped = min(max(index, 0), last)
            return clamped == 0 ? nil : clamped - 1
        }
    }

    /// Whether `input` is a slash word Vervellum does not recognise — a command still
    /// being typed, rather than a question.
    ///
    /// `parse` sends an unknown slash word to `.ask`, on the reasoning that a stray
    /// slash mid-sentence is part of the question. That reasoning does not survive the
    /// completion list: while `/h` is on screen under `history` and `help`, the user is
    /// visibly picking a command, and Return sending `/h` to the model as a question
    /// spends a real request on a typo.
    ///
    /// So Return declines instead, which is what `/direct` with no argument already
    /// does — a command that is not finished is not a question, and the composer keeps
    /// the text so the next keystroke continues it. An exact command still submits:
    /// `parse` recognises `/clear`, so this is false for it, and Return starts a thread.
    ///
    /// What the two answers mean, because only one of them is a decision: `true` means
    /// keep the text and send nothing. `false` means carry on to `parse`, which can
    /// still keep it — `/direct` alone returns nil there and the composer holds the
    /// draft. `false` is not, on its own, permission to submit, and a caller that
    /// treated it as one would break the command this function deliberately leaves
    /// alone.
    ///
    /// Pure and here rather than in the view for the same reason as `moveSelection` —
    /// the rule is the interesting part, and it should be testable on both platforms.
    static func isHalfTypedCommand(_ input: String) -> Bool {
        // The shape is asked for directly rather than inferred from a non-nil list. It is
        // what makes an unknown slash word like `/asdf hello` fall through to `parse` and
        // be asked as a question — and asking for it here means widening how names are
        // *matched* (substrings, fuzzy, an argument-aware list) cannot widen what Return
        // withholds. Only widening `isBareCommandWord` does that, and that is the one
        // change that should. The direction being refused is a real question silently
        // never sent.
        guard isBareCommandWord(input), completions(for: input) != nil else { return false }
        // `parse` already returns nil for a command that is complete but wants an
        // argument (`/direct`), and the composer handles that by keeping the text.
        // Withholding it a second time here would be the same answer twice.
        guard let command = parse(input) else { return false }
        if case .ask = command { return true }
        return false
    }

    /// Which row a command list highlights, given what the reader has chosen and what
    /// they have typed.
    ///
    /// The whole "what will Return do" contract, in one place. A highlighted row is one
    /// the submit gesture *takes*, so the list may only offer a row when taking it is
    /// the useful answer:
    ///
    /// * **An explicit choice always wins**, finished word or not. A reader who has
    ///   typed `/clear` in full and then arrowed onto the `clear` row has asked for
    ///   the row, and Return fills the field rather than starting a thread — which is
    ///   the answer to the gesture they actually made. The offer below is what happens in the
    ///   *absence* of a choice, never a filter over one.
    /// * **Otherwise row 0 is offered while the word is unfinished.** `/dee` and Return
    ///   finishes the word rather than answering "Finish the command name" — the thing
    ///   that made the list look broken, because it was plainly *showing* the answer.
    /// * **Never under a finished command.** Offering a row under `/clear` would mean
    ///   Return filled the field instead of starting a thread.
    /// * **Never after the reader leaves.** ↑ off the top and Escape are ways out, and
    ///   an offer that re-highlighted row 0 on the way out would make the exit invisible.
    ///   Both of those exits reach here as `isDismissed` — there is no third parameter
    ///   for the arrow one, and none is wanted: the handler turns the nil that
    ///   `moveSelection` answers off the top into the flag, so the two ways out are one
    ///   fact by the time this reads them.
    ///
    /// `explicit` is handed back as given, without being checked against `completions`
    /// — and that is the contract, not an oversight. A choice is the reader's, and this
    /// function is not the place a stale one is caught, because a stale one cannot get
    /// here: `clearCompletionChoices` empties both indices on every draft change, so a
    /// row selected against a longer list does not survive the keystroke that shortened
    /// it. The two callers that could subscript with the result guard anyway —
    /// `submitFromComposer` with `indices.contains`, the arrow handler by mapping an
    /// out-of-range index to nil before it moves — so the belt and the braces are both
    /// on. Bounds-checking here as well would only add a third place for the rule to be
    /// stated and a third place for it to drift.
    ///
    /// A *negative* is the exception, and it is not the same kind of check. Bounds need
    /// `completions` — that is what makes checking them here a second reading of the
    /// callers' rule. "Below zero is not a row" needs nothing: it is true of every list
    /// there will ever be, so it can be settled at the one place that owns the contract
    /// rather than left to both guards happening to ask `indices.contains` (which
    /// rejects a negative) instead of comparing against a count (which does not). A
    /// negative is treated as no choice at all, so the offer rules answer instead.
    ///
    /// The same goes for a choice under `isDismissed`. Escape clears the choice as it
    /// sets the flag, so the two are not live together by that route — but the pointer
    /// *can* make them live together, because hovering a row after an Escape sets
    /// `hoverIndex` without ending the dismissal. That is why the choice is answered
    /// first: a reader who backs out with Escape and then reaches for the mouse gets the
    /// row under the pointer, not nothing.
    ///
    /// Pure and here rather than in the view for the same reason as `moveSelection` and
    /// `isHalfTypedCommand`: the rule is the interesting part, the regressions it guards
    /// against are ones only manual poking would find, and the GTK panel has no command
    /// list yet — when it grows one, this is the rule it should grow, not a second
    /// reading of it.
    static func offeredRowIndex(explicit: Int?,
                                isDismissed: Bool,
                                draft: String,
                                completions: [Entry]?) -> Int? {
        if let explicit, explicit >= 0 { return explicit }
        guard !isDismissed, isHalfTypedCommand(draft),
              let completions, !completions.isEmpty else { return nil }
        return 0
    }

    /// The configured model providers as markdown, for a bare `/model`.
    ///
    /// Lives here rather than on `ProviderSettings` so both front ends print the same
    /// list, and so the wording sits with the rest of the command text instead of on the
    /// value it describes.
    static func modelListing(
        _ settings: ProviderSettings,
        providersGuidance: String = "Add one in Settings ▸ Providers."
    ) -> String {
        guard !settings.modelProfiles.isEmpty else {
            return "## Models\n\nNo model provider is configured yet. "
                + providersGuidance
        }
        let active = settings.selectedModel?.id
        let rows = settings.modelProfiles.map { profile -> String in
            let mark = profile.id == active ? "**·**" : "-"
            let identifier = profile.model.trimmingCharacters(in: .whitespacesAndNewlines)
            let detail = identifier.isEmpty || identifier == profile.displayName
                ? "" : " — `\(identifier)`"
            let suffix = profile.id == active ? " *(active)*" : ""
            return "\(mark) **\(profile.displayName)**\(detail)\(suffix)"
        }.joined(separator: "\n")
        // Worth a line only when it can happen: with one provider, or with fallback off,
        // saying nothing is the accurate description of what a failure will do.
        let chain = settings.modelChain.count > 1
            ? "\n\nIf one fails the next is tried, in the order above starting from the "
                + "active one."
            : ""
        return "## Models\n\n\(rows)\n\nSwitch with `/model <name>`.\(chain)"
    }

    /// What to say when `/model <name>` matched nothing.
    static func unknownModel(_ name: String, in settings: ProviderSettings) -> String {
        let known = settings.modelProfiles.map { "`\($0.displayName)`" }.joined(separator: ", ")
        let suffix = known.isEmpty ? "" : " Configured: \(known)."
        return "## No such model\n\nNothing configured is named “\(name)”.\(suffix)"
    }

    /// The help text `/help` prints into the thread.
    ///
    /// The levels are lifted out of the command list into a section of their own. In one
    /// flat list they read as four unrelated commands, which is exactly how they read in
    /// the panel before there was a selector — and the thing worth saying about them is
    /// the relationship between them, which no per-row summary can carry.
    static var helpText: String { helpText(legend: .macOS) }

    /// `helpText` for a specific front end.
    ///
    /// One built-in screen cannot truthfully name keys the platform does not have. macOS
    /// routes Command-modified keys through the panel; GTK has no in-app global
    /// shortcut at all, no history or settings command to bind one to, and different
    /// editing keys. A legend is a value rather than a second copy of the text so the
    /// levels, the command rows and every other sentence exist once.
    static func helpText(legend: KeyLegend) -> String {
        let levelWords = Set(ResearchLevel.ordered.map(\.command))
        let levels = ResearchLevel.ordered.map { level in
            "- `/\(level.command)` **\(level.displayName)** — \(level.summary)"
        }.joined(separator: "\n")
        let rows = catalogue
            .filter { !levelWords.contains($0.name) && !legend.hiddenCommands.contains($0.name) }
            .map { "- `/\($0.name)` — \($0.summary)" }
            .joined(separator: "\n")

        var keys = [
            "- `\(legend.submitKey)` — ask, or a new line if Settings says so",
            "- `\(legend.newlineKeys)` — a new line, whichever way Return is configured",
            "- `\(legend.alwaysSubmitKey)` — ask, whichever way Return is configured",
            "- `Esc` — clear the draft, then close the \(legend.closeNoun)",
        ]
        if legend.hasRecall {
            keys.append("- `↑` / `↓` — earlier questions in this thread")
        }
        if let newThread = legend.newThreadKey {
            keys.append("- `\(newThread)` — new thread")
        }
        if let history = legend.historyKey {
            keys.append("- `\(history)` — earlier threads")
        }
        if let stop = legend.stopKey {
            keys.append("- `\(stop)` — stop the running research")
        }
        if let settings = legend.settingsKey {
            keys.append("- `\(settings)` — Settings")
        }
        if let close = legend.windowCloseKey {
            keys.append("- `\(close)` — close the \(legend.closeNoun)")
        }
        if let scroll = legend.scrollKeys {
            keys.append("- \(scroll)")
        }

        return """
            ## How hard to look

            Every question is asked at one of four levels, set by the selector above the \
            composer and remembered until you change it. Typing one of these commands \
            asks *this* question at that level without moving the selector.

            \(levels)

            **\(ResearchLevel.standard.displayName)** is the level a new install asks at. \
            **\(ResearchLevel.deep.displayName)** and **\(ResearchLevel.agent.displayName)** \
            spend the same page and evidence allowance as each other; they differ in who \
            picks the next search — planned rounds, or a loop reacting to each result.

            ## Commands

            \(rows)

            ## Choosing a model

            `/model` lists the configured providers and marks the active one; \
            `/model <name>` switches to one by its name or its model identifier. \
            \(legend.providersGuidance)

            ## Keys

            \(keys.joined(separator: "\n"))
            """
    }

    /// The parts of `/help` that depend on what the front end can actually do.
    ///
    /// Values rather than a platform check inside the text: both front ends print the
    /// same screen, and the difference is a fact about their key handling rather than
    /// about the pipeline. A new platform adds a legend instead of a second copy.
    struct KeyLegend: Equatable {
        /// The key that asks, when the preference says so.
        var submitKey: String
        /// The modified Returns that always break a line.
        var newlineKeys: String
        /// The key that always asks, whichever way Return is configured.
        var alwaysSubmitKey: String
        /// What Escape ultimately closes ("panel" / "window").
        var closeNoun: String
        /// Whether ↑/↓ recall earlier questions in this thread.
        var hasRecall: Bool
        /// Panel commands this front end implements, as key labels.
        var newThreadKey: String?
        var historyKey: String?
        var stopKey: String?
        var settingsKey: String?
        var windowCloseKey: String?
        /// A pre-formatted line naming the keys that jump the transcript to its top and
        /// bottom, or nil where no such keys exist. Formatted whole rather than split into
        /// key and meaning because the pair "⌘↑ / ⌘↓" is one affordance, not two.
        var scrollKeys: String?
        /// Command names this front end does not implement, omitted from the list.
        var hiddenCommands: Set<String>
        /// Where a reader adds or removes providers.
        var providersGuidance: String

        static let macOS = KeyLegend(
            submitKey: "Return",
            newlineKeys: "Shift-Return / ⌥Return",
            alwaysSubmitKey: "⌘Return",
            closeNoun: "panel",
            hasRecall: true,
            newThreadKey: "⌘N",
            historyKey: "⌘Y",
            stopKey: "⌘.",
            settingsKey: "⌘,",
            windowCloseKey: "⌘W",
            scrollKeys: "`⌘↑` / `⌘↓` — top / bottom of the thread, when the composer is empty",
            hiddenCommands: [],
            providersGuidance: "Add and remove providers in Settings ▸ Providers.")

        /// `settingsFile` is where this install keeps its settings, which the XDG
        /// variables and the Flatpak move.
        static func linux(settingsFile: String) -> KeyLegend {
            KeyLegend(
                submitKey: "Return",
                newlineKeys: "Shift-Return / Alt-Return",
                alwaysSubmitKey: "Ctrl-Return",
                closeNoun: "window",
                hasRecall: false,
                newThreadKey: nil,
                historyKey: nil,
                stopKey: nil,
                settingsKey: nil,
                windowCloseKey: nil,
                scrollKeys: nil,
                // `/history` and `/copy` work here; `/settings` has no window to open, so
                // the legend points at the settings file instead.
                hiddenCommands: ["settings"],
                providersGuidance: "Edit \(settingsFile), then restart Vervellum, "
                    + "to add or remove providers.")
        }
    }
}
