import XCTest
#if canImport(VervellumKit)
@testable import VervellumKit
#else
@testable import Vervellum
#endif

final class CitationMaskTests: XCTestCase {
    func testRawPrivateUseCharactersSurviveMasking() {
        let raw = "\u{E000}"
        let mask = CitationMask("\(raw) Wrong [2, 1]. \(raw) Last [1]\(raw)", sourceCount: 2)

        XCTAssertNotEqual(mask.placeholder, Character(raw))
        XCTAssertEqual(mask.text.components(separatedBy: raw).count - 1, 3)
        XCTAssertEqual(mask.sourceIndices, [[1, 0], [0]])
        XCTAssertEqual(mask.text.filter { $0 == mask.placeholder }.count, 2)
    }

    func testRawPlaceholdersCannotMoveOrCreateCitations() {
        let raw = "\u{E000}"
        let mask = CitationMask("\(raw)Wrong. Right [2, 1].\(raw) Last [1]\(raw)", sourceCount: 2)
        let marker = String(mask.placeholder)
        XCTAssertEqual(mask.text, "\(raw)Wrong. Right \(marker).\(raw) Last \(marker)\(raw)")
        XCTAssertEqual(mask.sourceIndices, [[1, 0], [0]])
        XCTAssertEqual(mask.text.filter { $0 == mask.placeholder }.count, mask.sourceIndices.count)
    }

    func testPlaceholderOnlyTextHasNoCitations() {
        let raw = String(repeating: "\u{E000}", count: 3)
        let mask = CitationMask(raw, sourceCount: 2)
        XCTAssertEqual(mask.text, raw)
        XCTAssertTrue(mask.sourceIndices.isEmpty)
    }

    func testInlineFragmentsDoNotInventBlockFences() {
        let mask = CitationMask("```items[0]``` claim [1]", sourceCount: 1)
        XCTAssertEqual(mask.text, "```items[0]``` claim \(mask.placeholder)")
        XCTAssertEqual(mask.sourceIndices, [[0]])
    }

    func testCodeAndUnknownCitationsRemainLiteral() {
        let mask = CitationMask("`items[0]` [9] fact [1]", sourceCount: 1)
        XCTAssertEqual(mask.text, "`items[0]` [9] fact \(mask.placeholder)")
        XCTAssertEqual(mask.sourceIndices, [[0]])
    }

    func testRangeBecomesOneChipWithEveryMember() {
        let mask = CitationMask("Span [1-3].", sourceCount: 3)
        XCTAssertEqual(mask.text, "Span \(mask.placeholder).")
        XCTAssertEqual(mask.sourceIndices, [[0, 1, 2]])
    }

    func testReversedRangeStaysLiteral() {
        let mask = CitationMask("Backwards [9-2].", sourceCount: 9)
        XCTAssertEqual(mask.text, "Backwards [9-2].")
        XCTAssertTrue(mask.sourceIndices.isEmpty)
    }

    func testARangeOverlappingASingleNumberKeepsOneEntry() {
        let mask = CitationMask("Overlap [1-3, 2].", sourceCount: 3)
        XCTAssertEqual(mask.text, "Overlap \(mask.placeholder).")
        XCTAssertEqual(mask.sourceIndices, [[0, 1, 2]])
    }
}
