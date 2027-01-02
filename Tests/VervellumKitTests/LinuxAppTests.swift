#if os(Linux)
import XCTest
@testable import VervellumKit

/// What `vervellum` answers a command line with. The streams and exit statuses are
/// covered end to end by `Tests/Integration/linux_launch.py`; these pin the words.
final class LinuxAppTests: XCTestCase {

    // MARK: Unexpected arguments

    /// A bare word was silently ignored and started the panel; it now comes back with
    /// the verb it was missing.
    func testAPositionalArgumentIsRefusedWithTheVerbItWasMissing() {
        XCTAssertEqual(VervellumLinuxApp.unexpectedArgumentMessage(["what is a velvet ant"],
                                                                   after: nil),
                       "vervellum: unexpected argument \"what is a velvet ant\". "
                       + "To ask a question, use: vervellum --ask \"what is a velvet ant\"\n")
    }

    /// Words typed without quotation marks are one question to whoever typed them, and
    /// are offered back as one.
    func testUnquotedWordsAreOfferedAsOneQuestion() {
        XCTAssertEqual(VervellumLinuxApp.unexpectedArgumentMessage(
            ["what", "is", "a", "velvet", "ant"], after: nil),
            "vervellum: unexpected argument \"what is a velvet ant\". "
            + "To ask a question, use: vervellum --ask \"what is a velvet ant\"\n")
    }

    /// Everything after the verb is the question, so a flag typed last is left out of
    /// the question on offer. Suggested inside the quotation marks, it would be sent to
    /// the model as part of what was asked.
    func testAFlagTypedLastIsLeftOutOfTheOfferedQuestion() {
        let message = VervellumLinuxApp.unexpectedArgumentMessage(
            ["what", "is", "X", "--deep"], after: nil)
        XCTAssertEqual(message,
                       "vervellum: unexpected argument \"what is X --deep\". "
                       + "To ask a question, use: vervellum --ask \"what is X\"\n")
    }

    func testAWordAfterAStandaloneOptionNamesTheOption() {
        XCTAssertEqual(VervellumLinuxApp.unexpectedArgumentMessage(["now"], after: "--quit"),
                       "vervellum: unexpected argument \"now\" after --quit\n")
    }

    /// The correction is the whole answer, so nothing is printed after it.
    func testUnexpectedArgumentMessagesEndAfterOneLine() {
        for message in [VervellumLinuxApp.unexpectedArgumentMessage(["a", "b"], after: nil),
                        VervellumLinuxApp.unexpectedArgumentMessage(["a", "b"], after: "-h")] {
            XCTAssertEqual(message.filter { $0 == "\n" }.count, 1, message)
            XCTAssertFalse(message.contains("USAGE"), message)
        }
    }

    func testAnUnknownOptionIsNamedBeforeTheUsage() {
        let diagnostic = VervellumLinuxApp.unknownOptionDiagnostic("--not-an-option")
        XCTAssertTrue(diagnostic.hasPrefix("vervellum: unknown option --not-an-option\n"),
                      diagnostic)
        XCTAssertTrue(diagnostic.contains("USAGE"), diagnostic)
        XCTAssertTrue(diagnostic.hasSuffix("\n"), diagnostic)
    }

    // MARK: Usage text

    /// The usage is where a reader learns the grammar, so a command the parser accepts
    /// and the usage never mentions cannot be discovered.
    func testTheUsageShowsEveryOptionTheGrammarAccepts() {
        let usage = VervellumLinuxApp.usageText()
        // Not `-h`, which is the alias of a listed option, nor `--gapplication-service`,
        // which the session bus passes and a reader never types.
        let listed = LinuxCommand.standaloneOptions.keys.filter {
            $0.hasPrefix("--") && $0 != "--gapplication-service"
        }
        for option in listed {
            XCTAssertTrue(usage.contains(option), option)
        }
        XCTAssertTrue(usage.contains("vervellum --ask \"question\""))
        for level in ResearchLevel.ordered {
            XCTAssertTrue(usage.contains("--\(level.command)"), level.command)
        }
    }

    /// After the verb every word is the question, so the usage has to show the flag in
    /// front of it and never behind it.
    func testTheUsagePutsTheLevelFlagBeforeTheQuestion() {
        let usage = VervellumLinuxApp.usageText()
        XCTAssertTrue(usage.contains("vervellum --deep-rounds \"question\""), usage)
        XCTAssertFalse(usage.contains("\"question\" --"), usage)
    }

    /// The panel tells a reader that an edit applies to the next question; the usage
    /// must not promise that for the two settings that wait for a restart.
    func testTheUsageSaysWhenAnEditApplies() {
        let usage = VervellumLinuxApp.usageText()
        XCTAssertTrue(usage.contains("before each question"), usage)
        XCTAssertTrue(usage.contains("keptThreads"), usage)
        XCTAssertTrue(usage.contains("textScale"), usage)
        XCTAssertTrue(usage.contains("after a restart"), usage)
    }
}
#endif
