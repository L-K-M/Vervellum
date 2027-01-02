#if os(Linux)
import Foundation

/// Renders a research turn as Pango markup for the GTK front end.
///
/// The macOS panel builds a SwiftUI view tree; GTK gets markup strings instead. That is
/// not a lesser choice — Pango markup gives bold, italic, monospace, colour, size and
/// clickable links in one attributed string, which is most of what an answer needs, and
/// it avoids managing a widget per span.
///
/// What matters is that the *structure* is shared: block parsing comes from
/// `MarkdownParser` and citation parsing from `CitationValidator`, exactly as on macOS.
/// Only the final serialisation differs, so a fix to either parser reaches both.
///
/// Everything that came from the model or the web is escaped. An unescaped `<` in a
/// search-result title makes `gtk_label_set_markup` reject the whole string, and the
/// paragraph renders as an error message.
enum PangoMarkup {

    /// The thread's colours for one appearance scheme.
    ///
    /// Two sets rather than one, because every hex here is drawn over whatever
    /// the theme paints behind the window, and the light and dark grounds sit on
    /// opposite sides of the midpoint. Measured against GTK's Default theme (light
    /// `#f6f5f4`, dark `#353535`; Adwaita's grounds are lighter and darker still,
    /// so they are easier), the single set this file used to draw on both put
    /// every verdict colour between 1.95:1 and 3.00:1 on the dark ground and left
    /// the accent at 3.75:1 on the light one, where WCAG asks 4.5:1 of normal
    /// text. Each set below measures at least 4.8:1 on its own ground, and
    /// `PangoMarkupTests` holds that line. Meaning was never carried by colour
    /// alone (each verdict keeps its glyph and its word), so nothing was lost on
    /// the way; what changes is that the words can be read.
    ///
    /// Secondary text is deliberately not in here. It is the theme's own text
    /// colour at reduced alpha (`dim`), which follows any theme and both schemes
    /// without a hex to maintain, and which measured 5.5:1 and up where the old
    /// fixed grey measured 2.86:1 and 3.94:1.
    struct Palette: Equatable {
        let accent: String
        let supported: String
        let contradicted: String
        let mixed: String
        let insufficient: String
        let opinion: String
        /// Behind code: one step off the window background, in the direction the
        /// scheme has room for, so a block reads as a block without a border.
        let codeBackground: String

        static let light = Palette(accent: "#a04c07",
                                    supported: "#1d6b41",
                                    contradicted: "#a32626",
                                    mixed: "#8a5d0b",
                                    insufficient: "#4d5c73",
                                    opinion: "#5b4790",
                                    codeBackground: "#e9e7e5")

        static let dark = Palette(accent: "#ffa469",
                                   supported: "#57d990",
                                   contradicted: "#ff7b74",
                                   mixed: "#ffc857",
                                   insufficient: "#a3b8d6",
                                   opinion: "#c3adff",
                                   codeBackground: "#424242")

        /// The set to draw with when the theme's text colour has `textLuminance`
        /// (0 black, 1 white): a theme that writes in light ink is a dark theme,
        /// whatever it calls itself. The midpoint rather than a name, because the
        /// panel cannot see which theme is in use, only what it writes with.
        static func matching(textLuminance: Double) -> Palette {
            textLuminance > 0.5 ? dark : light
        }

        func verdict(_ verdict: Verdict) -> String {
            switch verdict {
            case .supported: return supported
            case .contradicted: return contradicted
            case .mixed: return mixed
            case .insufficient: return insufficient
            case .opinion: return opinion
            }
        }
    }

    /// How opaque secondary text is, relative to the theme's text colour.
    ///
    /// 72% measures 9.1:1 on the light Default ground and 7.5:1 on the dark one;
    /// the fixed grey it replaces measured under 4:1 on both.
    static let secondaryAlpha = "72%"
    /// And the detail line under a source title, one step quieter again (5.5:1).
    private static let detailAlpha = "60%"

    /// Secondary text in the theme's own colour, so it follows light, dark and
    /// every theme the reader picks without a hex to keep in step.
    private static func dim(_ markup: String, alpha: String = secondaryAlpha) -> String {
        "<span alpha=\"\(alpha)\">\(markup)</span>"
    }

    /// A glyph per verdict, so meaning is never carried by colour alone — the same rule
    /// the macOS panel follows with SF Symbols.
    static func glyph(_ verdict: Verdict) -> String {
        switch verdict {
        case .supported: return "✓"
        case .contradicted: return "✗"
        case .mixed: return "≈"
        case .insufficient: return "?"
        case .opinion: return "❞"
        }
    }

    // MARK: Answer

    /// The answer's markdown as markup, with `[n]` citations turned into links.
    ///
    /// `palette` is the scheme's colour set; see `Palette`.
    static func answer(_ markdown: String, sources: [Source], palette: Palette = .light) -> String {
        MarkdownParser.parse(markdown).map { block in
            switch block.kind {
            case .paragraph:
                return inline(block.text, sources: sources, palette: palette)
            case .heading(let level):
                // Three steps up from the body, none below it. Pango's "small" is
                // 83% of the body size, and mapping level three to it drew a
                // heading smaller than the paragraph under it, with only its
                // weight to say what it was.
                let size = level == 1 ? "x-large" : (level == 2 ? "large" : "medium")
                return "<span size=\"\(size)\" weight=\"bold\">"
                    + inline(block.text, sources: sources, palette: palette) + "</span>"
            case .bullet(let depth):
                return String(repeating: "    ", count: depth) + "• "
                    + inline(block.text, sources: sources, palette: palette)
            case .ordered(let number, let depth):
                return String(repeating: "    ", count: depth) + "\(number). "
                    + inline(block.text, sources: sources, palette: palette)
            case .quote:
                return dim(inline(block.text, sources: sources, palette: palette))
            case .code:
                // Not run through `inline`: inside a code block, markdown emphasis
                // markers and bracketed numbers are literal text.
                return code(block.text, palette: palette)
            case .table(let headers, let rows):
                return table(headers, rows: rows, sources: sources, palette: palette)
            case .rule:
                return dim("──────────", alpha: "40%")
            }
        }.joined(separator: "\n\n")
    }

    /// Inline markdown plus citations, as markup.
    ///
    /// Citations are resolved first, so a `[3]` becomes a link before emphasis is
    /// parsed and cannot be mistaken for markdown link syntax. Emphasis is then parsed
    /// over the *whole* run, with each citation standing in as one placeholder
    /// character. Parsing the text between citations piece by piece would leave a bold
    /// run that contains a citation — `**Cost [2]:**`, the commonest shape a model
    /// writes — with its opening marker in one piece and its closing marker in
    /// another, and both would be printed as literal asterisks.
    static func inline(_ text: String, sources: [Source], palette: Palette = .light) -> String {
        let mask = CitationMask(text, sourceCount: sources.count)
        let citations = mask.sourceIndices.map { indices -> String in
            let cited = indices.map { sources[$0] }
            // A grouped marker links and describes its *first* source, the same rule the
            // macOS chip follows: a tooltip is a line about one page, not a list, and
            // `[3,7]` still shows both numbers and still has both rows in the source
            // list under the answer. What it must not become is a summary of two pages
            // in one line — least of all one line saying "page read" for a pair where
            // only one was.
            guard let first = cited.first else { return "" }
            let label = cited.map { String($0.number) }.joined(separator: ",")
            // In the palette's accent, like every other link in the thread: the
            // theme's own link blue was a third colour in a panel whose links
            // were already orange (follow-ups) and amber (finding chips).
            //
            // At full opacity, stated rather than inherited: a quotation is dimmed
            // by wrapping its whole run at reduced alpha, and a citation inside one
            // would otherwise inherit that alpha and fall under the 4.5:1 the
            // accent is chosen for.
            return "<span foreground=\"\(palette.accent)\" alpha=\"100%\">"
                + "<a href=\"\(GTK.escape(first.url))\" title=\"\(GTK.escape(preview(of: first)))\">"
                + "<span size=\"small\" font_family=\"monospace\">[\(label)]</span></a></span>"
        }

        var result = ""
        var pending = citations.makeIterator()
        for piece in emphasis(mask.text, palette: palette).split(separator: CitationMask.placeholder, omittingEmptySubsequences: false) {
            result += piece
            if let citation = pending.next() { result += citation }
        }
        return result
    }

    /// What hovering a citation says about the source it names.
    ///
    /// Pango's `title` on an `<a>` is GTK's own link tooltip, so this costs one attribute
    /// rather than a hit test — the macOS panel has to draw its prose through an
    /// `NSTextView` to answer the same gesture, because a SwiftUI `Text` has no per-run
    /// hit testing at all.
    ///
    /// Three facts, in the order the source list gives them, and the third is the one
    /// that matters: a citation to a page that was read is worth more than one to a
    /// search summary, and the number in the prose cannot say which. Deliberately not the
    /// snippet — a tooltip is a line, not a card, and GTK will not wrap it well.
    static func preview(of source: Source) -> String {
        // The title, flattened and *then* capped. A page's own `<title>` is unbounded and
        // a headline written for a search engine runs to a few hundred characters, which
        // would push the three facts after it — and the read-versus-summary one most of
        // all — off the end of a one-line tooltip. Sixty-four is enough to tell two
        // sources apart.
        //
        // Flattened first because the cap has to count what the reader will see. A
        // `<title>` is usually a line break and the indentation around it, as the `.map`
        // below says — so counting the raw string measures the whitespace, and a title
        // that fits comfortably gets cut mid-word and stamped with an ellipsis for
        // padding nobody was going to be shown. Deeply indented, it could be cut to
        // nothing but the ellipsis.
        //
        // And the two fields after it are capped too, at a shorter length. The title is
        // the one that runs long by design, but a domain and a date are whatever the
        // search backend put in them — the `.map` below already treats the date as
        // possibly a bare space — and either could be returned long enough to push the
        // read-versus-summary fact off the end, which is the whole failure the title cap
        // was written to stop. A cap on one field only holds while the others behave.
        // Led by the number, because a grouped marker links its first source only: the
        // label reads `[3,7]` and everything after this describes 3, so a reader hovering
        // it could otherwise attribute "page read" to 7 — the misattribution the
        // read-versus-summary fact exists to prevent. The macOS card has always opened
        // with the number for the same reason; this is the GTK half of that.
        let capped = clipped(source.title, to: maxTooltipTitle)
        var parts = ["[\(source.number)] \(capped)", clippedHost(source.domain)]
        if let published = source.publishedAt {
            parts.append(clipped(published, to: maxTooltipField))
        }
        parts.append(source.wasRead ? "page read" : "search summary")
        return parts
            // Every part is flattened before it is judged empty, because a title is
            // whatever a page's own `<title>` held — a line break and the indentation
            // around it, most often — and a date is whatever the search backend put in
            // the field, which is sometimes a space. Unflattened, the first would break
            // a one-line tooltip across two, and the second would pass the emptiness
            // test below and leave a bare `·  ·` in the middle of the line.
            .map(flattened)
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    /// `text` flattened to one line and cut to `limit` visible characters.
    ///
    /// Flattened first, so the cut counts what the reader will be shown rather than the
    /// whitespace a page's own `<title>` wraps itself in.
    private static func clipped(_ text: String, to limit: Int) -> String {
        let flat = flattened(text)
        return flat.count > limit ? String(flat.prefix(limit)) + "…" : flat
    }

    /// A host cut to the same length, but from the front.
    ///
    /// A domain identifies itself by its tail. Cut from the other end,
    /// `cdn.assets.internal.widgets.example.com` becomes
    /// `cdn.assets.internal.widgets.exam…`, which names no site the reader can place and
    /// reads identically to every sibling under the same long prefix — while the part
    /// that would have told them apart, and told them whose page this is, is the part
    /// thrown away. The whole reason the tooltip carries a domain at all is to answer
    /// "whose page is `[21]`", so the answer is the end of it.
    private static func clippedHost(_ domain: String) -> String {
        let flat = flattened(domain)
        return flat.count > maxTooltipField
            ? "…" + String(flat.suffix(maxTooltipField)) : flat
    }

    /// One line's worth of whatever a page or a search backend put in a field.
    ///
    /// Idempotent, which is what lets the title go through it twice — once before the
    /// cap, so the cap counts visible characters, and once with everything else.
    private static func flattened(_ text: String) -> String {
        text.components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// How much of a source's title a tooltip will carry.
    private static let maxTooltipTitle = 64

    /// And of a domain or a date, which are shorter by nature and longer only when
    /// something upstream has gone wrong.
    private static let maxTooltipField = 32

    /// The inline markdown Pango can express: bold, italic and code.
    ///
    /// Deliberately small. Pango markup is not markdown, and a half-implemented
    /// converter that mangles an unmatched marker is worse than one that leaves it
    /// visible — which is the streaming case, where every answer is briefly malformed.
    static func emphasis(_ text: String, palette: Palette = .light) -> String {
        var result = ""
        var rest = Substring(text)

        while let marker = nextMarker(in: rest, palette: palette) {
            result += GTK.escape(String(rest[rest.startIndex..<marker.start]))
            result += marker.open + GTK.escape(String(marker.content)) + marker.close
            rest = rest[marker.end...]
        }
        result += GTK.escape(String(rest))
        return result
    }

    private struct Marker {
        var start: Substring.Index
        var end: Substring.Index
        var content: Substring
        var open: String
        var close: String
    }

    /// The earliest complete `**bold**`, `*italic*` or `` `code` `` run.
    ///
    /// Only *complete* pairs match, so a marker whose partner has not streamed in yet
    /// stays literal and settles into place when it arrives.
    private static func nextMarker(in text: Substring, palette: Palette) -> Marker? {
        let candidates: [(String, String, String)] = [
            ("**", "<b>", "</b>"),
            ("`", codeOpening(palette), "</span>"),
            ("*", "<i>", "</i>"),
        ]
        var best: Marker?
        for (delimiter, open, close) in candidates {
            guard let openRange = text.range(of: delimiter) else { continue }
            let afterOpen = openRange.upperBound
            guard afterOpen < text.endIndex,
                  let closeRange = text.range(of: delimiter, range: afterOpen..<text.endIndex),
                  closeRange.lowerBound > afterOpen
            else { continue }
            let marker = Marker(start: openRange.lowerBound,
                                end: closeRange.upperBound,
                                content: text[afterOpen..<closeRange.lowerBound],
                                open: open, close: close)
            if best == nil || marker.start < best!.start { best = marker }
        }
        return best
    }

    // MARK: Tables

    /// Labeled rows wrap without truncating evidence or disabling cell citations.
    private static func table(_ headers: [String], rows: [[String]], sources: [Source],
                              palette: Palette) -> String {
        guard !rows.isEmpty else {
            return headers.map { inline($0, sources: sources, palette: palette) }.joined(separator: " · ")
        }
        return rows.map { row in
            headers.indices.map { column in
                let value = row.indices.contains(column) ? row[column] : ""
                return "<b>" + inline(headers[column], sources: sources, palette: palette) + ":</b> "
                    + inline(value, sources: sources, palette: palette)
            }.joined(separator: "\n")
        }.joined(separator: "\n\n")
    }

    // MARK: Turn sections

    static func question(_ text: String) -> String {
        "<span weight=\"bold\">" + GTK.escape(text) + "</span>"
    }

    static func trail(_ turn: ResearchTurn) -> String {
        guard !turn.stage.isTerminal else {
            var parts: [String] = []
            // A stopped run must say so: a truncated paragraph over an ordinary-looking
            // summary line reads as the model simply stopping there, and nobody would
            // know its claims were never checked.
            if turn.stage == .cancelled { parts.append("Stopped") }
            parts.append(turn.searches.isEmpty
                         ? "no search"
                         : "\(turn.searches.count) search\(turn.searches.count == 1 ? "" : "es")")
            if !turn.sources.isEmpty {
                parts.append("\(turn.sources.count) source\(turn.sources.count == 1 ? "" : "s")")
            }
            if !turn.findings.isEmpty {
                parts.append("\(turn.findings.count) claim\(turn.findings.count == 1 ? "" : "s") checked")
            }
            // A run that failed before it started did not take "0.0s"; the figure is
            // noise beside a failure that says the same thing in words.
            if let duration = turn.duration, duration >= minimumShownDuration {
                parts.append(Formatting.duration(duration))
            }
            var line = small(parts.joined(separator: " · "))
            // When nothing was searched, the planner's reading is the explanation of
            // why — and, on this platform, the only place it is shown.
            if turn.searches.isEmpty, !turn.reading.isEmpty {
                line += "\n" + small(GTK.escape(turn.reading))
            }
            return line
        }
        return small(turn.runningProgressLabel + "…")
    }

    /// Below this many seconds a finished turn does not print its duration.
    private static let minimumShownDuration: TimeInterval = 0.05

    static func notices(_ notices: [TurnNotice], palette: Palette = .light) -> String? {
        guard !notices.isEmpty else { return nil }
        return notices
            .map { span(for: $0.tone, palette: palette) + glyph(for: $0.tone) + " " + GTK.escape($0.message) + "</span>" }
            .joined(separator: "\n")
    }

    /// The opening span for a notice tone. Informational notices are secondary text
    /// rather than a verdict colour, so a status change does not borrow the findings
    /// table's vocabulary.
    private static func span(for tone: NoticeTone, palette: Palette) -> String {
        switch tone {
        case .informational: return "<span alpha=\"\(secondaryAlpha)\">"
        case .caution: return "<span foreground=\"\(palette.mixed)\">"
        case .critical: return "<span foreground=\"\(palette.contradicted)\">"
        }
    }

    /// A glyph per notice tone, so the distinction survives a monochrome screenshot —
    /// the same rule the verdict glyphs follow.
    private static func glyph(for tone: NoticeTone) -> String {
        switch tone {
        case .informational: return "ℹ"
        case .caution: return "⚠"
        case .critical: return "✗"
        }
    }

    static func findings(_ findings: [Finding], palette: Palette = .light) -> String? {
        guard !findings.isEmpty else { return nil }
        let rows = findings.map { finding -> String in
            let colour = palette.verdict(finding.verdict)
            var row = "<span foreground=\"\(colour)\" weight=\"bold\">"
                + "\(glyph(finding.verdict)) \(GTK.escape(finding.verdict.label.uppercased()))</span>"
            if !finding.sourceNumbers.isEmpty {
                let numbers = finding.sourceNumbers.map(String.init).joined(separator: ",")
                row += " <span size=\"small\" font_family=\"monospace\" foreground=\"\(palette.accent)\">"
                    + "[\(numbers)]</span>"
            }
            row += "\n" + GTK.escape(finding.claim)
            if !finding.reasoning.isEmpty { row += "\n" + small(GTK.escape(finding.reasoning)) }
            return row
        }
        return sectionLabel("Claims") + "\n" + rows.joined(separator: "\n\n")
    }

    static func limitations(_ text: String) -> String? {
        guard !text.isEmpty else { return nil }
        return sectionLabel("Limitations") + "\n" + small(GTK.escape(text))
    }

    /// The numbered source list, one row per source.
    ///
    /// The domain and the read-versus-summary fact share the title's line: a
    /// domain on a line of its own doubled the height of the list, and whether
    /// the page was read is the one fact a citation's number cannot carry. The
    /// transcript has always said it; the panel now does too.
    static func sources(_ sources: [Source], cited: Set<Int>, palette: Palette = .light) -> String? {
        guard !sources.isEmpty else { return nil }
        let rows = sources.map { source -> String in
            let isCited = cited.contains(source.number)
            let number = "<span font_family=\"monospace\" "
                + (isCited ? "foreground=\"\(palette.accent)\"" : "alpha=\"\(secondaryAlpha)\"")
                + ">[\(source.number)]</span>"
            let title = "<span foreground=\"\(palette.accent)\"><a href=\"\(GTK.escape(source.url))\" "
                + "title=\"\(GTK.escape(preview(of: source)))\">" + GTK.escape(source.title) + "</a></span>"
            return "\(number) \(title)" + dim(GTK.escape(" · " + source.domain
                + " · " + (source.wasRead ? "page read" : "search summary")), alpha: detailAlpha)
        }
        let heading = sectionLabel("Sources — \(cited.count) of \(sources.count) cited")
        return heading + "\n" + rows.joined(separator: "\n")
    }

    /// The scheme a follow-up link carries. A private prefix rather than a bare
    /// question, so a link that is a web URL can never be mistaken for one.
    static let askScheme = "vervellum-ask:"

    /// A follow-up as a link whose target is the question itself, percent-encoded —
    /// a space, a quote or a newline in a question must not end the href.
    static func askLink(_ question: String) -> String {
        // Encoding against `.alphanumerics` cannot fail for a Swift `String` (it holds no
        // lone surrogates), but an empty question is the safe answer if it ever did.
        askScheme + (question.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")
    }

    static func followups(_ followups: [String], palette: Palette = .light) -> String? {
        guard !followups.isEmpty else { return nil }
        let rows = followups.map { followup in
            "<a href=\"" + askLink(followup) + "\">↳ " + GTK.escape(followup) + "</a>"
        }.joined(separator: "\n")
        return sectionLabel("Next") + "\n<span foreground=\"\(palette.accent)\">\(rows)</span>"
    }

    static func failure(_ message: String, palette: Palette = .light) -> String {
        "<span foreground=\"\(palette.contradicted)\">⚠ " + GTK.escape(message) + "</span>"
    }

    // MARK: Helpers

    private static func sectionLabel(_ text: String) -> String {
        "<span size=\"x-small\" weight=\"bold\" alpha=\"\(secondaryAlpha)\">"
            + GTK.escape(text.uppercased()) + "</span>"
    }

    private static func small(_ markup: String) -> String {
        dim("<span size=\"small\">\(markup)</span>")
    }

    /// A code run: monospace, on the palette's code background.
    private static func code(_ text: String, palette: Palette) -> String {
        codeOpening(palette) + text + "</span>"
    }

    /// The opening tag of a code run, for the emphasis scanner.
    ///
    /// A `span` rather than the `tt` shorthand, which Pango allows no
    /// attributes on beyond its own meaning: `background` on a `tt` is a parse
    /// error, and a failed parse takes the whole label's text with it.
    private static func codeOpening(_ palette: Palette) -> String {
        "<span font_family=\"monospace\" background=\"\(palette.codeBackground)\">"
    }
}
#endif
