import Foundation

/// Shared citation placement; each renderer supplies its own styling and links.
struct CitationMask {
    /// The fixed placeholder used by the default initializer.
    ///
    /// Existing renderers decode this exact value and rely on raw copies being removed
    /// before citation substitution. Literal preservation is a separate opt-in so that
    /// changing one renderer cannot shift citations in another.
    static let placeholder: Character = "\u{E000}"

    /// The one-character sentinel placed between citations in `text`.
    ///
    /// The default initializer uses `Self.placeholder`. Preserving callers receive a
    /// private-use grapheme that is absent from the prose, so a literal character
    /// cannot impersonate a citation.
    let sentinel: Character
    let text: String
    let sourceIndices: [[Int]]

    init(_ text: String, sourceCount: Int) {
        self.init(text, sourceCount: sourceCount, preservingRawPlaceholders: false)
    }

    /// Masks citations while retaining literal private-use characters in the prose.
    ///
    /// The default path strips raw copies of `placeholder` so they cannot steal a
    /// later citation's position. A renderer that must preserve the model's text
    /// opts in here and splits on `sentinel` instead.
    init(_ text: String, sourceCount: Int, preservingRawPlaceholders: Bool) {
        // Blocks have already been parsed. A table cell's backticks are inline syntax.
        let validation = CitationValidator.validate(answer: text, sourceCount: sourceCount, scope: .inline)
        let sentinel = preservingRawPlaceholders
            ? Self.availableSentinel(in: text)
            : Self.placeholder
        var masked = ""
        var citations: [[Int]] = []

        for span in validation.spans {
            switch span {
            case .text(let value):
                if preservingRawPlaceholders {
                    masked += value
                } else {
                    // Raw placeholders must never steal a later citation's position.
                    masked += value.replacingOccurrences(of: String(Self.placeholder), with: "")
                }
            case .citation(let indices, _):
                masked.append(sentinel)
                citations.append(indices)
            }
        }
        self.sentinel = sentinel
        self.text = masked
        sourceIndices = citations
    }

    /// A one-character private-use sentinel absent from `text`.
    ///
    /// Combining grapheme joiners extend the base into a distinct grapheme when the
    /// prose already contains it. Checking the exact grapheme keeps the literal
    /// before a real citation from being split as that citation.
    private static func availableSentinel(in text: String) -> Character {
        let base = Self.placeholder
        guard text.contains(base) else { return base }

        let used = Set(text)
        var candidate = base
        var combiningMarks = 0
        while used.contains(candidate) {
            combiningMarks += 1
            candidate = Character(String(base)
                + String(repeating: "\u{034F}", count: combiningMarks))
        }
        return candidate
    }
}
