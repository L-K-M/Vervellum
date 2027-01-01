import Foundation

/// Shared citation placement; each renderer supplies its own styling and links.
struct CitationMask {
    /// The one-character sentinel a renderer splits on when replacing citations.
    ///
    /// A fixed private-use character used to collide with real prose: every raw
    /// placeholder in the answer was deleted so it could not impersonate a citation.
    /// Choosing a grapheme that is absent from this block keeps the same simple split
    /// while preserving whatever the model or the reader actually wrote.
    let placeholder: Character
    let text: String
    let sourceIndices: [[Int]]

    init(_ text: String, sourceCount: Int) {
        // Blocks have already been parsed. A table cell's backticks are inline syntax.
        let validation = CitationValidator.validate(answer: text, sourceCount: sourceCount, scope: .inline)
        let base: Character = "\u{E000}"
        var candidate = base
        if text.contains(base) {
            let used = Set(text)
            var combiningMarks = 0
            while used.contains(candidate) {
                combiningMarks += 1
                candidate = Character(String(base)
                    + String(repeating: "\u{034F}", count: combiningMarks))
            }
        }
        var masked = ""
        var citations: [[Int]] = []

        for span in validation.spans {
            switch span {
            case .text(let value):
                masked += value
            case .citation(let indices, _):
                masked.append(candidate)
                citations.append(indices)
            }
        }
        self.placeholder = candidate
        self.text = masked
        sourceIndices = citations
    }
}
