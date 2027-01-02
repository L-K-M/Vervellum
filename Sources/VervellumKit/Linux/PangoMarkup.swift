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

    /// Semantic colours for one resolved GTK appearance. A single hex cannot clear
    /// 4.5:1 on both light and dark Adwaita, so the panel chooses the palette from the
    /// widget's resolved foreground rather than assuming a background.
    struct Palette: Equatable {
        let accent: String
        let secondary: String
        let supported: String
        let contradicted: String
        let mixed: String
        let insufficient: String
        let opinion: String

        var colours: [String] {
            [accent, secondary, supported, contradicted, mixed, insufficient, opinion]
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

        /// Measured against the resolved Adwaita surfaces used by the Linux panel:
        /// `rgb(246, 245, 244)` light and `rgb(53, 53, 53)` dark.
        static let light = Palette(
            accent: "#9a4a0a",
            secondary: "#5e5e5e",
            supported: "#1b6b3f",
            contradicted: "#a32222",
            mixed: "#7a5200",
            insufficient: "#47566c",
            opinion: "#5b3f99")

        static let dark = Palette(
            accent: "#ffb86b",
            secondary: "#c9c9c9",
            supported: "#7bdca4",
            contradicted: "#ff9090",
            mixed: "#f4c56b",
            insufficient: "#a9bfd9",
            opinion: "#c7adff")

        static func forAppearance(dark: Bool) -> Palette {
            dark ? .dark : .light
        }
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

    /// One block's text as markup, with `[n]` citations turned into links. `AnswerView`
    /// draws what markup cannot: list markers, indentation, surfaces and table columns.
    static func block(_ block: MarkdownParser.Block, sources: [Source], palette: Palette = .light) -> String {
        switch block.kind {
        case .paragraph, .bullet, .ordered:
            return inline(block.text, sources: sources, palette: palette)
        case .heading(let level):
            let size = level == 1 ? "x-large" : (level == 2 ? "large" : "medium")
            return "<span size=\"\(size)\" weight=\"bold\">"
                + inline(block.text, sources: sources, palette: palette) + "</span>"
        case .quote:
            return "<span foreground=\"\(palette.secondary)\">"
                + inline(block.text, sources: sources, palette: palette) + "</span>"
        case .code:
            // Not run through `inline`: inside a code block, markdown emphasis
            // markers and bracketed numbers are literal text.
            return "<tt>" + GTK.escape(block.text) + "</tt>"
        case .table(let headers, let rows):
            return table(headers, rows: rows, sources: sources, palette: palette)
        case .rule:
            return ""
        }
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
        // Pango must display whatever private-use characters the model wrote. Choose a
        // collision-free sentinel for this block instead of the shared default one.
        let mask = CitationMask(text, sourceCount: sources.count,
                                preservingRawPlaceholders: true)
        let citations = mask.sourceIndices.map { indices -> String in
            let cited = indices.map { sources[$0] }
            guard let first = cited.first else { return "" }
            if cited.count == 1 {
                return sourceLink(first, markup: "<span font_family=\"monospace\" foreground=\"\(palette.accent)\">[\(first.number)]</span>")
            }
            let links = cited.map { source in
                sourceLink(source, markup: String(source.number))
            }.joined(separator: ",")
            return "<span font_family=\"monospace\" foreground=\"\(palette.accent)\">[\(links)]</span>"
        }

        var result = ""
        var pending = citations.makeIterator()
        for piece in emphasis(mask.text).split(separator: mask.sentinel, omittingEmptySubsequences: false) {
            result += piece
            if let citation = pending.next() { result += citation }
        }
        return result
    }

    /// Only validated web addresses may become evidence links. The private
    /// follow-up scheme belongs exclusively to suggestions built by the app.
    private static func sourceLink(_ source: Source, markup: String) -> String {
        guard SourceHarvester.openableURL(source.url) != nil else { return markup }
        return "<a href=\"\(GTK.escape(source.url))\" title=\"\(GTK.escape(preview(of: source)))\">"
            + markup + "</a>"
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

    /// `text` cut to at most `limit` visible characters, with the ellipsis inside that
    /// budget rather than added after it.
    ///
    /// The queue uses this for user-written questions rather than source metadata, so it
    /// deliberately does not flatten newlines: the first lines of a multi-line question
    /// are real question text, not markup padding. The ellipsis is what makes the cut
    /// honest; without it a row reads as if the user asked only the visible fragment.
    static func truncated(_ text: String, to limit: Int) -> String {
        precondition(limit > 0, "a truncated string needs room for its ellipsis")
        guard text.count > limit else { return text }
        return String(text.prefix(limit - 1)) + "…"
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
    static func emphasis(_ text: String) -> String {
        renderEmphasis(Substring(text), depth: 0)
    }

    /// Deeply nested model output becomes visible markers rather than an unbounded
    /// recursive call stack.
    private static let maxEmphasisDepth = 24

    private struct StarMatch {
        var content: String
        var end: Substring.Index
        var open: String
        var close: String
    }

    /// Renders one span, recursively, so a bold run may contain italic emphasis and a
    /// triple run may contain both. Matching stars by run length is what prevents
    /// `***both***` from pairing the first two stars with the first two of the closer
    /// and leaving a stray `*` behind.
    private static func renderEmphasis(_ text: Substring, depth: Int) -> String {
        guard depth < maxEmphasisDepth else { return GTK.escape(String(text)) }
        var result = ""
        var cursor = text.startIndex

        while cursor < text.endIndex {
            let character = text[cursor]
            if character == "`" {
                let after = text.index(after: cursor)
                if after < text.endIndex,
                   let close = text[after...].firstIndex(of: "`"),
                   close > after {
                    result += "<tt>" + GTK.escape(String(text[after..<close])) + "</tt>"
                    cursor = text.index(after: close)
                } else {
                    result += "`"
                    cursor = after
                }
                continue
            }

            guard character == "*" else {
                result += GTK.escape(String(character))
                cursor = text.index(after: cursor)
                continue
            }

            let runEnd = starRunEnd(in: text, from: cursor)
            let runLength = text.distance(from: cursor, to: runEnd)
            let match: StarMatch?
            switch runLength {
            case 1:
                match = starMatch(in: text, openerLength: 1, contentStart: runEnd)
            case 2:
                match = starMatch(in: text, openerLength: 2, contentStart: runEnd)
            case 3:
                if let triple = starMatch(in: text, openerLength: 3, contentStart: runEnd) {
                    match = triple
                } else {
                    // `***bold** italic*` opens italic then bold; `***bold* italic**`
                    // opens bold then italic. Try both one-character and two-character
                    // prefixes and keep the interpretation that reaches farther.
                    let italic = starMatch(in: text, openerLength: 1,
                                           contentStart: text.index(after: cursor))
                    let bold = starMatch(in: text, openerLength: 2,
                                         contentStart: text.index(cursor, offsetBy: 2))
                    // A split close needs both halves. A lone ** after
                    // three stars is still an unfinished streamed marker.
                    if let italic, let bold {
                        match = italic.end >= bold.end ? italic : bold
                    } else {
                        match = nil
                    }
                }
            default:
                match = nil
            }

            if let match {
                result += match.open
                    + renderEmphasis(Substring(match.content), depth: depth + 1)
                    + match.close
                cursor = match.end
            } else {
                result += String(text[cursor..<runEnd])
                cursor = runEnd
            }
        }
        return result
    }

    private static func starRunEnd(in text: Substring,
                                   from start: Substring.Index) -> Substring.Index {
        var cursor = start
        while cursor < text.endIndex, text[cursor] == "*" {
            cursor = text.index(after: cursor)
        }
        return cursor
    }

    /// A closing run for the star delimiter opened at `contentStart`.
    ///
    /// A single star deliberately ignores a `**` run because that can be an inner bold
    /// opener. A bold closer accepts the last two stars of a `***` run, leaving the
    /// extra star in its content to close an inner italic. Backtick spans are skipped
    /// so stars inside code never terminate surrounding emphasis.
    private static func starMatch(in text: Substring,
                                  openerLength: Int,
                                  contentStart: Substring.Index) -> StarMatch? {
        var cursor = contentStart
        while cursor < text.endIndex {
            if text[cursor] == "`" {
                let after = text.index(after: cursor)
                if after < text.endIndex,
                   let close = text[after...].firstIndex(of: "`"),
                   close > after {
                    cursor = text.index(after: close)
                    continue
                }
            }

            guard text[cursor] == "*" else {
                cursor = text.index(after: cursor)
                continue
            }

            let runStart = cursor
            let runEnd = starRunEnd(in: text, from: runStart)
            let runLength = text.distance(from: runStart, to: runEnd)
            let canClose = runLength == openerLength || runLength == 3
            guard canClose else {
                cursor = runEnd
                continue
            }

            let extraStars = max(0, runLength - openerLength)
            var content = String(text[contentStart..<runStart])
            if extraStars > 0 {
                content += String(repeating: "*", count: extraStars)
            }
            let wrapper: (open: String, close: String)
            switch openerLength {
            case 1: wrapper = ("<i>", "</i>")
            case 2: wrapper = ("<b>", "</b>")
            default: wrapper = ("<b><i>", "</i></b>")
            }
            return StarMatch(content: content, end: runEnd,
                             open: wrapper.open, close: wrapper.close)
        }
        return nil
    }

    // MARK: Tables

    /// Labeled rows wrap without truncating evidence or disabling cell citations.
    static func table(_ headers: [String], rows: [[String]], sources: [Source], palette: Palette = .light) -> String {
        guard !rows.isEmpty else {
            return headers.map { inline($0, sources: sources, palette: palette) }
                .joined(separator: " · ")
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

    /// The records of what was sent with a question, including whether the bytes are
    /// still available for a retry. History-off is an intentional storage choice, not a
    /// missing file, so the two states need different words.
    static func attachmentRows(_ attachments: [Attachment], historyEnabled: Bool,
                               isStored: (Attachment) -> Bool) -> String? {
        guard !attachments.isEmpty else { return nil }
        return attachments.map { attachment in
            let kind: String
            switch attachment.kind {
            case .image: kind = "Image"
            case .text: kind = "Text file"
            case .other: kind = "File"
            }
            var detail = attachment.sizeDescription
            if !isStored(attachment) {
                detail += historyEnabled
                    ? " · stored file missing"
                    : " · not stored because history is off"
            }
            return "<span size=\"small\"><b>" + kind + "</b> "
                + GTK.escape(attachment.name) + "\n" + GTK.escape(detail) + "</span>"
        }.joined(separator: "\n")
    }

    static func researchDetails(_ turn: ResearchTurn) -> String? {
        var sections: [String] = []
        if !turn.reading.isEmpty {
            sections.append("<span size=\"small\"><b>Plan</b>\n"
                + GTK.escape(turn.reading) + "</span>")
        }
        if !turn.searches.isEmpty {
            let rows = turn.searches.enumerated().map { index, search in
                let purpose = search.purpose.trimmingCharacters(in: .whitespacesAndNewlines)
                let query = search.displayQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                var text: String
                if purpose.isEmpty { text = query }
                else if query.isEmpty || query == purpose { text = purpose }
                else { text = purpose + ": " + query }
                if text.isEmpty { text = "Search" }
                return "\(index + 1). " + GTK.escape(text)
            }.joined(separator: "\n")
            sections.append("<span size=\"small\"><b>Searches</b>\n" + rows + "</span>")
        }
        if turn.pagesAttempted > 0 {
            sections.append("<span size=\"small\"><b>Pages</b>\n"
                + "\(turn.pagesRead) of \(turn.pagesAttempted) pages read</span>")
        }
        return sections.isEmpty ? nil : sections.joined(separator: "\n\n")
    }

    static func trail(_ turn: ResearchTurn, palette: Palette = .light) -> String {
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
            // A failed start should not claim it took 0.0 seconds.
            if let duration = turn.duration, duration >= 0.05 {
                parts.append(Formatting.duration(duration))
            }
            var line = small(parts.joined(separator: " · "), palette: palette)
            // When nothing was searched, the planner's reading is the explanation of
            // why — and, on this platform, the only place it is shown.
            if turn.searches.isEmpty, !turn.reading.isEmpty {
                line += "\n" + small(GTK.escape(turn.reading), palette: palette)
            }
            return line
        }
        return small(turn.runningProgressLabel + "…", palette: palette)
    }

    static func notices(_ notices: [TurnNotice], palette: Palette = .light) -> String? {
        guard !notices.isEmpty else { return nil }
        return notices
            .map { "<span foreground=\"\(colour(for: $0.tone, palette: palette))\">"
                + glyph(for: $0.tone) + " " + GTK.escape($0.message) + "</span>" }
            .joined(separator: "\n")
    }

    /// A colour per notice tone, mirroring the macOS palette's meaning. Informational
    /// notices are secondary rather than a verdict colour, so a status change does not
    /// borrow the findings table's vocabulary.
    private static func colour(for tone: NoticeTone, palette: Palette) -> String {
        switch tone {
        case .informational: return palette.secondary
        case .caution: return palette.mixed
        case .critical: return palette.contradicted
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

    static func findings(_ findings: [Finding], sources: [Source] = [], palette: Palette = .light) -> String? {
        guard !findings.isEmpty else { return nil }
        let rows = findings.map { finding -> String in
            let colour = palette.verdict(finding.verdict)
            var row = "<span foreground=\"\(colour)\" weight=\"bold\">"
                + "\(glyph(finding.verdict)) \(GTK.escape(finding.verdict.label.uppercased()))</span>"
            let links = finding.sourceNumbers.compactMap { number -> String? in
                guard let source = sources.first(where: { $0.number == number }) else {
                    return sources.isEmpty ? "[\(number)]" : nil
                }
                return sourceLink(source, markup: "[\(number)]")
            }
            if !links.isEmpty { row += " " + links.joined(separator: " ") }
            row += "\n" + GTK.escape(finding.claim)
            if !finding.reasoning.isEmpty {
                row += "\n" + small(GTK.escape(finding.reasoning), palette: palette)
            }
            return row
        }
        return sectionLabel("Claims", palette: palette) + "\n" + rows.joined(separator: "\n\n")
    }

    static func limitations(_ text: String, palette: Palette = .light) -> String? {
        guard !text.isEmpty else { return nil }
        return sectionLabel("Limitations", palette: palette) + "\n"
            + small(GTK.escape(text), palette: palette)
    }

    /// The sources the answer cites, and the others only on request: a deep turn finds
    /// dozens, and listing them all buried the follow-up questions underneath.
    static func sources(_ sources: [Source], cited: Set<Int>, includingUncited: Bool = true,
                        palette: Palette = .light) -> String? {
        guard !sources.isEmpty else { return nil }
        var ordered = sources.filter { cited.contains($0.number) }
        if includingUncited { ordered += sources.filter { !cited.contains($0.number) } }
        let rows = ordered.map { source -> String in
            let isCited = cited.contains(source.number)
            let number = "<span font_family=\"monospace\" foreground=\""
                + (isCited ? palette.accent : palette.secondary) + "\">[\(source.number)]</span>"
            let name = flattened(source.title)
            let title = sourceLink(source, markup: GTK.escape(name.isEmpty ? "Source \(source.number)" : name))
            let metadata = [flattened(source.domain), source.wasRead ? "page read" : "search summary"]
                .filter { !$0.isEmpty }.joined(separator: " · ")
            return "\(number) \(title)\n" + small(GTK.escape(metadata), palette: palette)
        }
        let heading = sectionLabel("Sources · \(cited.count) of \(sources.count) cited", palette: palette)
        return ([heading] + rows).joined(separator: "\n")
    }

    /// While the answer is being written: how much there is to cite, in one line that does
    /// not push the growing text out of view.
    static func sourceCount(_ count: Int, palette: Palette = .light) -> String {
        small("\(count) source\(count == 1 ? "" : "s") found", palette: palette)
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
        return sectionLabel("Next", palette: palette)
            + "\n<span foreground=\"\(palette.accent)\">\(rows)</span>"
    }

    static func failure(_ message: String, palette: Palette = .light) -> String {
        "<span foreground=\"\(palette.contradicted)\">⚠ " + GTK.escape(message) + "</span>"
    }

    // MARK: Helpers

    private static func sectionLabel(_ text: String, palette: Palette) -> String {
        "<span weight=\"bold\" foreground=\"\(palette.secondary)\">"
            + GTK.escape(text) + "</span>"
    }

    private static func small(_ markup: String, palette: Palette) -> String {
        "<span size=\"small\" foreground=\"\(palette.secondary)\">\(markup)</span>"
    }
}
#endif
