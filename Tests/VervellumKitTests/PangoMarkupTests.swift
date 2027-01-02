#if os(Linux)
import Foundation
import XCTest
@testable import VervellumKit

/// The inline renderer for the GTK front end. `GTK.escape` is a plain GLib call, so
/// these run without a display.
final class PangoMarkupTests: XCTestCase {

    private let sources = [
        Source(number: 1, url: "https://one.example.com", title: "One", snippet: ""),
        Source(number: 2, url: "https://two.example.com", title: "Two", snippet: ""),
    ]

    func testResearchDetailsIncludeEscapedPlanSearchesAndPageCounts() {
        var turn = ResearchTurn(question: "Question")
        turn.reading = "Check <sources>"
        turn.searches = [PlannedSearch(purpose: "Verify <claim>",
                                      argumentsJSON: "{\"query\":\"fixture & evidence\"}")]
        turn.pagesAttempted = 3
        turn.pagesRead = 2

        let details = PangoMarkup.researchDetails(turn)!
        XCTAssertTrue(details.contains("Check &lt;sources&gt;"), details)
        XCTAssertTrue(details.contains("Verify &lt;claim&gt;: fixture &amp; evidence"), details)
        XCTAssertTrue(details.contains("2 of 3 pages read"), details)
        XCTAssertNil(PangoMarkup.researchDetails(ResearchTurn(question: "Empty")))
    }

    func testTablesKeepLongCellsAndActionableCitations() {
        let cell = String(repeating: "evidence ", count: 20) + "[2]"
        let markdown = "| Claim | Detail |\n| --- | --- |\n| <tag> | \(cell) |"
        let markup = MarkdownParser.parse(markdown).map { PangoMarkup.block($0, sources: sources) }.joined()
        XCTAssertTrue(markup.contains(String(repeating: "evidence ", count: 20)))
        XCTAssertTrue(markup.contains("&lt;tag&gt;"))
        XCTAssertTrue(markup.contains("<a href=\"https://two.example.com\" title="))
        // No ellipsis anywhere: a table cell is never truncated. That holds only while
        // the fixture sources stay under the tooltip's own caps, which are the one other
        // thing here that can produce one — so the coupling is checked rather than
        // written down. Without the loop, lengthening a fixture title later fails this
        // test on a bare `…` with nothing to say which of the two truncations made it.
        XCTAssertFalse(markup.contains("…"))
        for source in sources {
            XCTAssertFalse(PangoMarkup.preview(of: source).contains("…"),
                           "the fixture for \(source.url) now trips the tooltip cap, so "
                            + "the assertion above is no longer about table cells")
        }
    }

    func testRendersACitationAsALink() {
        let markup = PangoMarkup.inline("As shown [1].", sources: sources)
        XCTAssertTrue(markup.contains("<a href=\"https://one.example.com\" title="))
        XCTAssertTrue(markup.contains("[1]</span></a>."))
        XCTAssertTrue(markup.hasPrefix("As shown "))
    }

    func testGroupedCitationLinksEachNumberToItsOwnSource() {
        let markup = PangoMarkup.inline("Evidence [1,2].", sources: sources)

        XCTAssertEqual(markup.components(separatedBy: "<a href=").count - 1, 2)
        XCTAssertEqual(markup.components(separatedBy: "</a>").count - 1, 2)
        XCTAssertTrue(markup.contains("href=\"https://one.example.com\""), markup)
        XCTAssertTrue(markup.contains("href=\"https://two.example.com\""), markup)
        XCTAssertTrue(markup.contains(">1</a>,<a href="), markup)
        XCTAssertTrue(markup.contains(">2</a>]</span>"), markup)
        XCTAssertTrue(markup.contains("title=\"[1] One"), markup)
        XCTAssertTrue(markup.contains("title=\"[2] Two"), markup)
    }

    /// Hovering a citation says what it cites, which on GTK is one attribute rather than
    /// a hit test: `title` on an `<a>` is the link tooltip a `GtkLabel` already draws.
    func testACitationCarriesItsSourceAsATooltip() {
        // `wasRead` is derived from the page text, so a source that was read is one that
        // carries some.
        let read = Source(number: 1, url: "https://one.example.com", title: "One & Only",
                          snippet: "", publishedAt: "2026-01-05", fullText: "The page.")
        let markup = PangoMarkup.inline("As shown [1].", sources: [read])

        XCTAssertTrue(markup.contains("title=\"[1] One &amp; Only · one.example.com "
                                      + "· 2026-01-05 · page read\""),
                      markup)
    }

    /// A headline with a quotation mark in it would terminate the `title` attribute
    /// early and corrupt every byte of markup after it — the whole paragraph would
    /// render as escaped text. `g_markup_escape_text` handles it (`&quot;`, and `&apos;`
    /// for the single quote), which is why the attribute is safe; this pins that rather
    /// than trusting it, because the failure is silent until a source is titled the way
    /// newspapers title things.
    func testAQuotedTitleCannotEscapeTheTooltipAttribute() {
        let quoted = Source(number: 1, url: "https://one.example.com",
                            title: "The \"Best\" Widgets of 2026", snippet: "")
        let markup = PangoMarkup.inline("As shown [1].", sources: [quoted])

        XCTAssertFalse(markup.contains("\"Best\""), markup)
        XCTAssertTrue(markup.contains("&quot;Best&quot;"), markup)
        // And the attribute still closes where it should: one `title="` and, after it,
        // the tag's own `>` rather than a stray one from the title.
        XCTAssertTrue(markup.contains("&quot;Best&quot; Widgets of 2026 · one.example.com"
                                      + " · search summary\">"),
                      markup)
    }

    /// And the apostrophe, the other character that could close the attribute early.
    ///
    /// Pinned rather than described: `g_markup_escape_text` spells it `&apos;`, a round
    /// of review read it as `&#39;`, and nothing on this side of the call can be read to
    /// settle which a build produced. The entity itself is not the point — that the
    /// character cannot survive raw is — but an assertion that names it is the only kind
    /// that would notice GLib changing its mind.
    func testAnApostropheInATitleIsEscapedToo() {
        let quoted = Source(number: 1, url: "https://one.example.com",
                            title: "It's Widgets", snippet: "")
        let markup = PangoMarkup.inline("As shown [1].", sources: [quoted])

        XCTAssertFalse(markup.contains("It's"), markup)
        XCTAssertTrue(markup.contains("It&apos;s"), markup)
    }

    /// And the angle brackets, which would inject a tag rather than merely close the
    /// attribute early. Pinned in a *title* for the same reason the quote is: the prose
    /// path already has a test, and this is the newer surface.
    func testAngleBracketsInATitleAreEscapedToo() {
        let tagged = Source(number: 1, url: "https://one.example.com",
                            title: "Cheap <b>Widgets", snippet: "")
        let markup = PangoMarkup.inline("As shown [1].", sources: [tagged])

        XCTAssertFalse(markup.contains("<b>"), markup)
        XCTAssertTrue(markup.contains("&lt;b&gt;"), markup)
    }

    /// A domain too long for the tooltip keeps the end that names the site.
    ///
    /// Cut from the other end, every host under a long shared prefix reads the same and
    /// none of them names a site the reader can place — which is the ambiguity the caps
    /// were added to prevent, reintroduced by the cap itself.
    func testALongDomainIsCutFromTheFrontSoTheSiteSurvives() {
        let long = Source(number: 1,
                          url: "https://cdn.assets.internal.widgets.example.com/notes",
                          title: "Notes", snippet: "")
        let preview = PangoMarkup.preview(of: long)

        XCTAssertTrue(preview.contains("widgets.example.com"), preview)
        XCTAssertFalse(preview.contains("cdn.assets"), preview)
        XCTAssertTrue(preview.contains("…"), preview)
    }

    /// A citation to a page nobody read is worth less than one to a page that was, and
    /// the number in the prose cannot say which — so the tooltip does, either way.
    func testTheTooltipAlwaysSaysWhetherThePageWasRead() {
        let summary = PangoMarkup.preview(of: Source(number: 1, url: "https://one.example.com",
                                                     title: "One", snippet: ""))
        XCTAssertTrue(summary.hasSuffix("search summary"), summary)
        XCTAssertFalse(summary.contains("·  ·"), "an absent date must not leave a gap: \(summary)")

        // The other half, which this test's name promised and only the exact-string
        // assertion above happened to cover: loosen that one and nothing would have
        // been left saying what a page that *was* read looks like.
        let read = PangoMarkup.preview(of: Source(number: 2, url: "https://two.example.com",
                                                  title: "Two", snippet: "",
                                                  fullText: "The page."))
        XCTAssertTrue(read.hasSuffix("page read"), read)
        XCTAssertFalse(read.contains("search summary"), read)
    }

    /// A page's own `<title>` is unbounded, and a headline written for a search engine
    /// runs long enough to push everything after it off the end of a one-line tooltip —
    /// including the read-versus-summary fact, which is the one worth hovering for.
    func testALongTitleCannotSwallowTheTooltip() {
        let shouty = Source(number: 1, url: "https://one.example.com",
                            title: String(repeating: "Widget", count: 40), snippet: "")
        let preview = PangoMarkup.preview(of: shouty)

        XCTAssertTrue(preview.hasSuffix("· one.example.com · search summary"), preview)
        XCTAssertTrue(preview.contains("…"), preview)
        XCTAssertLessThan(preview.count, 120, preview)
    }

    /// A cut queue question says that it was cut, within the same visible budget.
    func testTruncationEarnsItsEllipsis() {
        let exact = String(repeating: "x", count: 90)
        XCTAssertEqual(PangoMarkup.truncated(exact, to: 90), exact)

        let long = exact + " ask the rest"
        let shown = PangoMarkup.truncated(long, to: 90)
        XCTAssertTrue(shown.hasSuffix("…"), shown)
        XCTAssertEqual(shown.count, 90)
    }

    /// The cap counts what the reader will be shown, not what the page's markup held.
    ///
    /// The two halves of one bug. A `<title>` is usually a line break and the
    /// indentation around it, so a title that reads short can be long in characters:
    /// counted raw, the cap fires on padding — cutting a title nobody would call long
    /// and stamping an ellipsis on it for text that was never going to be drawn. The
    /// second case is the same fact taken to its end: indented far enough, the whole cap
    /// lands inside the whitespace and the tooltip is an ellipsis and nothing else.
    func testTheTooltipCapCountsVisibleCharacters() {
        let indented = Source(number: 1, url: "https://one.example.com",
                              title: "\n" + String(repeating: " ", count: 100) + "Widgets\n",
                              snippet: "")
        XCTAssertEqual(PangoMarkup.preview(of: indented),
                       "[1] Widgets · one.example.com · search summary")

        // And a title that really is too long is still cut, with the ellipsis earned.
        let long = Source(number: 1, url: "https://one.example.com",
                          title: String(repeating: "W", count: 65), snippet: "")
        XCTAssertEqual(PangoMarkup.preview(of: long),
                       "[1] " + String(repeating: "W", count: 64)
                        + "… · one.example.com · search summary")
    }

    /// The cap holds for every field that comes off the network, not only the title.
    ///
    /// A cap on one field is a cap on nothing: the domain and the date are whatever the
    /// search backend returned, and either could be long enough to push the
    /// read-versus-summary fact — the one worth hovering for — off the end of the line
    /// the title cap was written to protect.
    func testNoSingleFieldCanSwallowTheTooltip() {
        let shouty = Source(number: 1,
                            url: "https://" + String(repeating: "long", count: 30) + ".example",
                            title: "Widgets", snippet: "",
                            publishedAt: String(repeating: "x", count: 200))
        let preview = PangoMarkup.preview(of: shouty)

        XCTAssertTrue(preview.hasSuffix("· search summary"), preview)
        XCTAssertLessThan(preview.count, 160, preview)

        // And the longest field a backend returns is not in the tooltip at all. A
        // snippet is a paragraph; a tooltip is a line, and GTK will not wrap it well.
        // Documented above `preview`, and pinned here, because the way that decision
        // gets undone is somebody adding the snippet to the list of "facts worth
        // showing" without noticing which of them is measured in sentences.
        let wordy = Source(number: 1, url: "https://one.example.com", title: "Widgets",
                           snippet: String(repeating: "snippet ", count: 40))
        let wordyPreview = PangoMarkup.preview(of: wordy)
        XCTAssertFalse(wordyPreview.contains("snippet"), wordyPreview)
        XCTAssertLessThan(wordyPreview.count, 120, wordyPreview)
    }

    /// A tooltip is one line, and neither of the two fields that come off the network
    /// can be trusted to be one: a title carries whatever was between the page's own
    /// `<title>` tags, and a date field is sometimes present but blank.
    func testATooltipIsOneLineWhateverTheSourceCarries() {
        let ragged = Source(number: 1, url: "https://one.example.com",
                            title: "\n  Widgets\n  and Gadgets  ", snippet: "",
                            publishedAt: "   ")
        XCTAssertEqual(PangoMarkup.preview(of: ragged),
                       "[1] Widgets and Gadgets · one.example.com · search summary")
    }

    /// `**Cost [2]:**` is the commonest shape a model writes. Parsing the text on
    /// either side of the citation separately left both asterisk pairs literal.
    func testEmphasisSpanningACitationStillRenders() {
        let markup = PangoMarkup.inline("The **Swift 6 toolchain [1]** is required.", sources: sources)
        XCTAssertFalse(markup.contains("**"), markup)
        XCTAssertTrue(markup.hasPrefix("The <b>Swift 6 toolchain <a href="), markup)
        XCTAssertTrue(markup.hasSuffix("</a></b> is required."), markup)
    }

    func testItalicAndCodeAcrossACitation() {
        let italic = PangoMarkup.inline("*see [1] and [2]* now", sources: sources)
        XCTAssertTrue(italic.hasPrefix("<i>see <a href="), italic)
        XCTAssertTrue(italic.contains("</a> and <a href="), italic)
        XCTAssertTrue(italic.hasSuffix("</a></i> now"), italic)
    }

    func testATurnThatNeverStartedDoesNotShowZeroSeconds() {
        var turn = ResearchTurn(question: "What changed?")
        turn.stage = .complete
        for duration in [0.0, 0.032] {
            turn.duration = duration
            XCTAssertFalse(PangoMarkup.trail(turn).contains("0.0s"))
        }
        turn.duration = 0.3
        XCTAssertTrue(PangoMarkup.trail(turn).contains("0.3s"))
    }

    func testIncompleteTripleDelimiterStaysLiteral() {
        XCTAssertEqual(PangoMarkup.emphasis("***bold**"), "***bold**")
        XCTAssertEqual(PangoMarkup.emphasis("***bold****"), "***bold****")
    }

    func testSharedStarRunsRenderBoldItalicNesting() {
        XCTAssertEqual(PangoMarkup.emphasis("***both***"), "<b><i>both</i></b>")
        XCTAssertEqual(PangoMarkup.emphasis("**bold *italic***"),
                       "<b>bold <i>italic</i></b>")
        XCTAssertEqual(PangoMarkup.emphasis("*italic **bold***"),
                       "<i>italic <b>bold</b></i>")
        XCTAssertEqual(PangoMarkup.emphasis("***bold** italic*"),
                       "<i><b>bold</b> italic</i>")
        XCTAssertEqual(PangoMarkup.emphasis("***bold* italic**"),
                       "<b><i>bold</i> italic</b>")
    }

    func testUnmatchedStarRunsStayLiteralWhileStreaming() {
        XCTAssertEqual(PangoMarkup.emphasis("**open *half"), "**open *half")
        XCTAssertEqual(PangoMarkup.emphasis("***both"), "***both")
        XCTAssertEqual(PangoMarkup.emphasis("a * b"), "a * b")
    }

    func testCodeWinsOverStarMarkers() {
        XCTAssertEqual(PangoMarkup.emphasis("`**literal**` and **bold**"),
                       "<tt>**literal**</tt> and <b>bold</b>")
        XCTAssertEqual(PangoMarkup.emphasis("**bold `*literal*`**"),
                       "<b>bold <tt>*literal*</tt></b>")
    }

    func testSharedStarRunCanContainCitations() {
        let markup = PangoMarkup.inline("***see [1]***", sources: sources)
        XCTAssertTrue(markup.hasPrefix("<b><i>see <a href="), markup)
        XCTAssertTrue(markup.hasSuffix("</a></i></b>"), markup)
    }

    /// Markup characters in the prose are escaped, on both sides of a citation.
    func testEscapesTheProse() {
        let markup = PangoMarkup.inline("a < b [1] & c > d", sources: sources)
        XCTAssertTrue(markup.hasPrefix("a &lt; b <a href="), markup)
        XCTAssertTrue(markup.hasSuffix("</a> &amp; c &gt; d"), markup)
    }

    /// A private-use character before a citation is content, not a citation sentinel.
    func testAPrivateUseCharacterBeforeACitationIsPreserved() {
        let markup = PangoMarkup.inline("odd \u{E000} text [1].", sources: sources)
        XCTAssertEqual(markup.components(separatedBy: "<a href=").count - 1, 1)
        XCTAssertEqual(markup.components(separatedBy: "\u{E000}").count - 1, 1)
        XCTAssertTrue(markup.hasPrefix("odd \u{E000} text <a href="), markup)
        XCTAssertTrue(markup.hasSuffix("</a>."), markup)
    }

    /// An out-of-range citation stays as the model wrote it, without a link.
    func testAnUnknownCitationStaysLiteral() {
        let markup = PangoMarkup.inline("**bold [7]** end", sources: sources)
        XCTAssertEqual(markup, "<b>bold [7]</b> end")
    }

    /// A follow-up is an ask link: the question percent-encoded in the href — a space,
    /// a quote or a newline must not end it — and escaped in the visible text.
    func testAFollowupIsALinkThatCarriesItsQuestion() {
        let markup = PangoMarkup.followups(["What <next>?"])!
        XCTAssertTrue(markup.contains("<a href=\"vervellum-ask:What%20%3Cnext%3E%3F\">"),
                      markup)
        XCTAssertTrue(markup.contains("↳ What &lt;next&gt;?</a>"), markup)
        // The href decodes back to exactly the question the link will ask.
        let marker = "href=\"" + PangoMarkup.askScheme
        let start = markup.range(of: marker)!.upperBound
        let end = markup.index(after: markup[start...].firstIndex(of: "\"")!)
        let href = String(markup[start..<markup.index(before: end)])
        XCTAssertEqual(href.removingPercentEncoding, "What <next>?")
    }

    func testAttachmentRowsShowWhatWasSentAndWhetherItIsStored() {
        let image = Attachment(kind: .image, name: "Screen <one>.png",
                               mediaType: "image/png", byteCount: 1024 * 1024)
        let stored = PangoMarkup.attachmentRows([image], historyEnabled: true,
                                                isStored: { _ in true })!
        XCTAssertTrue(stored.contains("Image"))
        XCTAssertTrue(stored.contains("Screen &lt;one&gt;.png"))
        XCTAssertTrue(stored.contains("1.0 MB"))
        XCTAssertTrue(stored.contains("\n"))
        XCTAssertEqual(stored.components(separatedBy: "\n").count, 2)
        XCTAssertFalse(stored.contains("\\n"))
        XCTAssertFalse(stored.contains("stored file missing"))

        let missing = PangoMarkup.attachmentRows([image], historyEnabled: true,
                                                 isStored: { _ in false })!
        XCTAssertTrue(missing.contains("stored file missing"))

        let historyOff = PangoMarkup.attachmentRows([image], historyEnabled: false,
                                                    isStored: { _ in false })!
        XCTAssertTrue(historyOff.contains("not stored because history is off"))
        XCTAssertFalse(historyOff.contains("stored file missing"))

        let historyOffButStored = PangoMarkup.attachmentRows([image], historyEnabled: false,
                                                             isStored: { _ in true })!
        XCTAssertFalse(historyOffButStored.contains("not stored because history is off"))
        XCTAssertFalse(historyOffButStored.contains("stored file missing"))
        XCTAssertNil(PangoMarkup.attachmentRows([], historyEnabled: true,
                                                isStored: { _ in true }))
    }

    /// The tone mapping is shared with macOS, so a status change is not drawn in the
    /// warning colour and an unchecked answer is.
    func testNoticesUseTheirToneColourAndGlyph() {
        let status = PangoMarkup.notices([.answerRevised])!
        XCTAssertTrue(status.contains(PangoMarkup.Palette.light.secondary), status)
        XCTAssertTrue(status.contains("ℹ"), status)

        let caveat = PangoMarkup.notices([.contextTrimmed])!
        XCTAssertTrue(caveat.contains(PangoMarkup.Palette.light.mixed), caveat)
        XCTAssertTrue(caveat.contains("⚠"), caveat)

        let critical = PangoMarkup.notices([.assessmentUnavailable])!
        XCTAssertTrue(critical.contains(PangoMarkup.Palette.light.contradicted), critical)
        XCTAssertTrue(critical.contains("✗"), critical)
    }

    func testEveryLightAndDarkSemanticColourClearsNormalTextContrast() {
        for colour in PangoMarkup.Palette.light.colours {
            XCTAssertGreaterThanOrEqual(contrast(colour, "#f6f5f4"), 4.5,
                                        "light palette \(colour)")
        }
        for colour in PangoMarkup.Palette.dark.colours {
            XCTAssertGreaterThanOrEqual(contrast(colour, "#353535"), 4.5,
                                        "dark palette \(colour)")
        }
    }

    func testMarkupUsesTheResolvedAppearancePalette() {
        let finding = Finding(claim: "A claim", verdict: .supported,
                              reasoning: "Reasoning", sourceNumbers: [1])
        let darkFindings = PangoMarkup.findings([finding], palette: .dark)!
        XCTAssertTrue(darkFindings.contains(PangoMarkup.Palette.dark.supported), darkFindings)
        XCTAssertFalse(darkFindings.contains(PangoMarkup.Palette.light.supported), darkFindings)

        let darkNotice = PangoMarkup.notices([.answerRevised], palette: .dark)!
        XCTAssertTrue(darkNotice.contains(PangoMarkup.Palette.dark.secondary), darkNotice)
        XCTAssertFalse(darkNotice.contains(PangoMarkup.Palette.light.secondary), darkNotice)
    }

    private func contrast(_ foreground: String, _ background: String) -> Double {
        let values = [foreground, background].map { hex -> Double in
            let digits = hex.dropFirst()
            let components = stride(from: 0, to: 6, by: 2).map { offset -> Double in
                let start = digits.index(digits.startIndex, offsetBy: offset)
                let end = digits.index(start, offsetBy: 2)
                return Double(Int(digits[start..<end], radix: 16) ?? 0) / 255
            }
            let linear = components.map {
                $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
        }
        return (max(values[0], values[1]) + 0.05) / (min(values[0], values[1]) + 0.05)
    }

    // MARK: Evidence

    func testSourceRowsDistinguishPageTextFromSnippetsEvenWithoutAHost() throws {
        let read = Source(number: 1, url: "https://one.example.com", title: "One",
                          snippet: "", fullText: "Read this page.")
        let blank = Source(number: 3, url: "  ", title: "Missing <host>", snippet: "")
        let markup = try XCTUnwrap(PangoMarkup.sources([read, sources[1], blank], cited: [1]))
        XCTAssertTrue(markup.contains("one.example.com · page read"))
        XCTAssertTrue(markup.contains("two.example.com · search summary"))
        let missing = try XCTUnwrap(markup.components(separatedBy: "Missing &lt;host&gt;").last)
        XCTAssertTrue(missing.contains("search summary"))
        XCTAssertFalse(missing.contains("· search summary"))
        XCTAssertEqual(markup.components(separatedBy: "<a href=").count - 1, 2)
    }

    func testFindingsResolveBySourceNumberAndRefuseCommands() throws {
        let unsafe = Source(number: 3, url: "vervellum-ask:unexpected", title: "Action", snippet: "")
        let finding = Finding(claim: "Claim", verdict: .mixed, reasoning: "", sourceNumbers: [2, 3])
        let markup = try XCTUnwrap(PangoMarkup.findings([finding], sources: [sources[1], unsafe]))
        XCTAssertTrue(markup.contains("href=\"https://two.example.com\""))
        XCTAssertFalse(markup.contains("vervellum-ask:"))
        XCTAssertTrue(markup.contains("[3]"))
    }

    func testEvidenceCannotBecomeAFollowupCommand() throws {
        let source = Source(number: 1, url: "vervellum-ask:unexpected", title: "Action", snippet: "")
        let entries = try XCTUnwrap(PangoMarkup.sources([source], cited: [1]))
        XCTAssertFalse(entries.contains("href="))
        XCTAssertFalse(PangoMarkup.inline("[1]", sources: [source]).contains("href="))
    }

    func testAVerdictLinksEachOfItsSources() throws {
        let finding = Finding(claim: "A claim", verdict: .contradicted, reasoning: "", sourceNumbers: [1, 2, 9])
        let markup = try XCTUnwrap(PangoMarkup.findings([finding], sources: sources))
        XCTAssertTrue(markup.contains("<a href=\"https://one.example.com\""))
        XCTAssertTrue(markup.contains("<a href=\"https://two.example.com\""))
        XCTAssertFalse(markup.contains("[9]"), "a number with no source has nothing to open")
    }

    func testUncitedSourcesAreListedOnlyOnRequest() throws {
        let short = try XCTUnwrap(PangoMarkup.sources(sources, cited: [2], includingUncited: false))
        XCTAssertTrue(short.contains("two.example.com"))
        XCTAssertFalse(short.contains("one.example.com"))
        XCTAssertTrue(short.contains("1 of 2 cited"), "the heading still says how many there were")

        let full = try XCTUnwrap(PangoMarkup.sources(sources, cited: [2], includingUncited: true))
        XCTAssertTrue(full.contains("one.example.com"))
        XCTAssertTrue(full.contains("search summary"))
    }
}
#endif

