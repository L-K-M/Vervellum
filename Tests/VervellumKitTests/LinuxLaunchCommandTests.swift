#if os(Linux)
import XCTest
@testable import VervellumKit

final class LinuxLaunchCommandTests: XCTestCase {

    func testNoArgumentsStartThePanel() {
        XCTAssertEqual(LinuxLaunchCommand.parse([]), .panel(asService: false))
    }

    func testDBusActivationStartsAServiceRatherThanToggling() {
        XCTAssertEqual(LinuxLaunchCommand.parse(["--gapplication-service"]),
                       .panel(asService: true))
    }

    func testInformationalAndApplicationCommands() {
        XCTAssertEqual(LinuxLaunchCommand.parse(["--help"]), .help)
        XCTAssertEqual(LinuxLaunchCommand.parse(["-h"]), .help)
        XCTAssertEqual(LinuxLaunchCommand.parse(["--version"]), .version)
        XCTAssertEqual(LinuxLaunchCommand.parse(["--quit"]), .quit)
        XCTAssertEqual(LinuxLaunchCommand.parse(["--install-shortcut"]), .installShortcut)
    }

    func testAskKeepsItsStableStandardLevel() {
        XCTAssertEqual(LinuxLaunchCommand.parse(["--ask", "a", "question"]),
                       .ask("a question", level: .standard))
    }

    func testLevelFlagsAndLegacyAliasesRemainStable() {
        XCTAssertEqual(LinuxLaunchCommand.parse(["--no-search", "question"]),
                       .ask("question", level: .direct))
        XCTAssertEqual(LinuxLaunchCommand.parse(["--one-pass", "question"]),
                       .ask("question", level: .standard))
        XCTAssertEqual(LinuxLaunchCommand.parse(["--deep-rounds", "question"]),
                       .ask("question", level: .deep))
        XCTAssertEqual(LinuxLaunchCommand.parse(["--agent-loop", "question"]),
                       .ask("question", level: .agent))
        XCTAssertEqual(LinuxLaunchCommand.parse(["--direct", "question"]),
                       .ask("question", level: .direct))
        XCTAssertEqual(LinuxLaunchCommand.parse(["--deep", "question"]),
                       .ask("question", level: .deep))
        XCTAssertEqual(LinuxLaunchCommand.parse(["--agent", "question"]),
                       .ask("question", level: .agent))
    }

    func testOptionLikeWordsAfterTheQuestionFlagRemainPartOfTheQuestion() {
        XCTAssertEqual(LinuxLaunchCommand.parse(["--ask", "compare", "--deep", "research"]),
                       .ask("compare --deep research", level: .standard))
    }

    func testBlankQuestionIsAUsageError() {
        XCTAssertEqual(LinuxLaunchCommand.parse(["--ask", " \n\t "]),
                       .missingQuestion(flag: "--ask"))
        XCTAssertEqual(LinuxLaunchCommand.parse(["--no-search"]),
                       .missingQuestion(flag: "--no-search"))
    }

    func testPositionalArgumentsDoNotLaunchAnUnexpectedGUI() {
        XCTAssertEqual(LinuxLaunchCommand.parse(["question"]),
                       .unexpectedArguments(["question"]))
    }

    func testUnknownOptionIsAUsageError() {
        XCTAssertEqual(LinuxLaunchCommand.parse(["--unknown"]), .unknownOption("--unknown"))
    }
}
#endif
