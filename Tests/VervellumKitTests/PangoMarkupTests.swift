#if os(Linux)
import XCTest
@testable import VervellumKit

/// The inline renderer for the GTK front end. `GTK.escape` is a plain GLib call, so
/// these run without a display.
final class PangoMarkupTests: XCTestCase {

    private let sources = [
        Source(number: 1, url: "https://one.example.com", title: "One", snippet: ""),
        Source(number: 2, url: "https://two.example.com", title: "Two", snippet: ""),
    ]

    func testTablesKeepLongCellsAndActionableCitations() {
        let cell = String(repeating: "evidence ", count: 20) + "[2]"
        let markdown = "| Claim | Detail |\n| --- | --- |\n| <tag> | \(cell) |"
        let markup = PangoMarkup.answer(markdown, sources: sources)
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
        XCTAssertTrue(markup.contains("[1]</span></a></span>."))
        XCTAssertTrue(markup.hasPrefix("As shown "))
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
        // Each link sits inside the palette's accent span; see `inline`.
        let accent = PangoMarkup.Palette.light.accent
        XCTAssertTrue(markup.hasPrefix("The <b>Swift 6 toolchain <span foreground=\"\(accent)\" alpha=\"100%\"><a href="), markup)
        XCTAssertTrue(markup.hasSuffix("</a></span></b> is required."), markup)
    }

    func testItalicAndCodeAcrossACitation() {
        let italic = PangoMarkup.inline("*see [1] and [2]* now", sources: sources)
        let accent = PangoMarkup.Palette.light.accent
        XCTAssertTrue(italic.hasPrefix("<i>see <span foreground=\"\(accent)\" alpha=\"100%\"><a href="), italic)
        XCTAssertTrue(italic.contains("</a></span> and <span foreground=\"\(accent)\" alpha=\"100%\"><a href="), italic)
        XCTAssertTrue(italic.hasSuffix("</a></span></i> now"), italic)
    }

    /// Markup characters in the prose are escaped, on both sides of a citation.
    func testEscapesTheProse() {
        let markup = PangoMarkup.inline("a < b [1] & c > d", sources: sources)
        let accent = PangoMarkup.Palette.light.accent
        XCTAssertTrue(markup.hasPrefix("a &lt; b <span foreground=\"\(accent)\" alpha=\"100%\"><a href="), markup)
        XCTAssertTrue(markup.hasSuffix("</a></span> &amp; c &gt; d"), markup)
    }

    /// The placeholder is a private-use character; one that arrives in the answer
    /// must not become a citation.
    func testAPrivateUseCharacterInTheAnswerIsNotACitation() {
        let markup = PangoMarkup.inline("odd \u{E000} text [1]", sources: sources)
        XCTAssertEqual(markup.components(separatedBy: "<a href=").count - 1, 1)
        XCTAssertTrue(markup.hasPrefix("odd  text "), markup)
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

    /// The tone mapping is shared with macOS, so a status change is not drawn in the
    /// warning colour and an unchecked answer is.
    func testNoticesUseTheirToneColourAndGlyph() {
        let palette = PangoMarkup.Palette.dark
        let status = PangoMarkup.notices([.answerRevised], palette: palette)!
        XCTAssertTrue(status.contains("alpha=\"\(PangoMarkup.secondaryAlpha)\""), status)
        XCTAssertFalse(status.contains("foreground="), "an informational notice is secondary text: \(status)")
        XCTAssertTrue(status.contains("ℹ"), status)

        let caveat = PangoMarkup.notices([.contextTrimmed], palette: palette)!
        XCTAssertTrue(caveat.contains(palette.mixed), caveat)
        XCTAssertTrue(caveat.contains("⚠"), caveat)

        let critical = PangoMarkup.notices([.assessmentUnavailable], palette: palette)!
        XCTAssertTrue(critical.contains(palette.contradicted), critical)
        XCTAssertTrue(critical.contains("✗"), critical)
    }

    // MARK: Contrast

    /// WCAG relative luminance of `#rrggbb`.
    private func luminance(_ hex: String) -> Double {
        let value = UInt64(hex.dropFirst(), radix: 16)!
        func linear(_ component: UInt64) -> Double {
            let component = Double(component) / 255
            return component <= 0.04045 ? component / 12.92 : pow((component + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear((value >> 16) & 0xFF) + 0.7152 * linear((value >> 8) & 0xFF)
            + 0.0722 * linear(value & 0xFF)
    }

    private func contrast(_ foreground: String, _ background: String) -> Double {
        let lighter = max(luminance(foreground), luminance(background))
        let darker = min(luminance(foreground), luminance(background))
        return (lighter + 0.05) / (darker + 0.05)
    }

    /// The window backgrounds the two sets are drawn over: GTK's Default theme, and
    /// Adwaita's, which is lighter on the light side and darker on the dark side.
    private let lightGrounds = ["#f6f5f4", "#fafafa"]
    private let darkGrounds = ["#353535", "#1e1e1e"]

    /// Every coloured word in the thread meets WCAG AA for normal text on the ground
    /// it is drawn over. The single set this file used for both schemes measured
    /// 1.95:1 to 3.00:1 on the dark ground, and under 4:1 on the light one for the
    /// accent; the glyphs and labels beside them carried the meaning, but the words
    /// could not be read comfortably.
    func testEveryPaletteColourMeetsAAOnItsOwnGround() {
        let palette = PangoMarkup.Palette.light
        for ground in lightGrounds {
            for colour in [palette.accent, palette.supported, palette.contradicted, palette.mixed,
                           palette.insufficient, palette.opinion] {
                XCTAssertGreaterThanOrEqual(contrast(colour, ground), 4.5, "\(colour) on \(ground)")
            }
        }
        let dark = PangoMarkup.Palette.dark
        for ground in darkGrounds {
            for colour in [dark.accent, dark.supported, dark.contradicted, dark.mixed,
                           dark.insufficient, dark.opinion] {
                XCTAssertGreaterThanOrEqual(contrast(colour, ground), 4.5, "\(colour) on \(ground)")
            }
        }
    }

    /// Each set is meant for one scheme only, which is why there are two.
    func testAPaletteIsChosenByTheInkItWritesWith() {
        XCTAssertEqual(PangoMarkup.Palette.matching(textLuminance: 0), .light)
        XCTAssertEqual(PangoMarkup.Palette.matching(textLuminance: 0.5), .light)
        XCTAssertEqual(PangoMarkup.Palette.matching(textLuminance: 0.51), .dark)
        XCTAssertEqual(PangoMarkup.Palette.matching(textLuminance: 1), .dark)
    }

    // MARK: Structure

    /// A level-three heading is a step up from the body, not down: Pango's "small"
    /// is 83% of the body size, and it used to be the level-three size.
    func testEveryHeadingIsAtLeastBodySize() {
        let markup = PangoMarkup.answer("# One\n\n## Two\n\n### Three", sources: [])
        XCTAssertTrue(markup.contains("size=\"x-large\""), markup)
        XCTAssertTrue(markup.contains("size=\"large\""), markup)
        XCTAssertTrue(markup.contains("size=\"medium\""), markup)
        XCTAssertFalse(markup.contains("size=\"small\" weight=\"bold\""), markup)
    }

    /// A source row says whether the page was read, on the title's own line, where
    /// the citation's number cannot.
    func testASourceRowSaysWhetherThePageWasRead() {
        let read = Source(number: 1, url: "https://one.example.com", title: "One", snippet: "",
                          fullText: "The page.")
        let summary = Source(number: 2, url: "https://two.example.com", title: "Two", snippet: "")
        let markup = PangoMarkup.sources([read, summary], cited: [1], palette: .light)!

        XCTAssertTrue(markup.contains(">One</a></span><span alpha=\"60%\"> · one.example.com · page read</span>"), markup)
        XCTAssertTrue(markup.contains("two.example.com · search summary"), markup)
        // One row per source: the domain no longer starts a line of its own.
        XCTAssertEqual(markup.components(separatedBy: "\n").count, 3, markup)
    }

    /// A run that failed before it started prints no duration: "no search · 0.0s"
    /// is noise beside a failure that says the same thing in words.
    func testAFinishedTurnHidesADurationThatMeasuresNothing() {
        var turn = ResearchTurn(question: "q")
        turn.stage = .failed
        turn.duration = 0.0
        XCTAssertFalse(PangoMarkup.trail(turn).contains("0.0s"), PangoMarkup.trail(turn))
        turn.duration = 0.3
        XCTAssertTrue(PangoMarkup.trail(turn).contains("0.3s"), PangoMarkup.trail(turn))
    }

    /// A citation inside a quotation keeps the accent at full opacity: the quote
    /// dims its whole run, and an inherited alpha would take the accent under the
    /// contrast its colour was chosen for.
    func testACitationInsideAQuotationKeepsFullOpacity() {
        let markup = PangoMarkup.answer("> see [1].", sources: sources)
        let accent = PangoMarkup.Palette.light.accent
        XCTAssertTrue(markup.contains("<span alpha=\"72%\">see <span foreground=\"\(accent)\" alpha=\"100%\"><a href="),
                      markup)
    }

    /// Code carries its own background so a block reads as a block.
    func testCodeSitsOnThePaletteBackground() {
        let palette = PangoMarkup.Palette.dark
        let opening = "<span font_family=\"monospace\" background=\"\(palette.codeBackground)\">"
        XCTAssertEqual(PangoMarkup.answer("```\nlet x = 1\n```", sources: [], palette: palette), opening + "let x = 1</span>")
        XCTAssertEqual(PangoMarkup.inline("run `this` now", sources: [], palette: palette), "run " + opening + "this</span> now")
    }
}
#endif

