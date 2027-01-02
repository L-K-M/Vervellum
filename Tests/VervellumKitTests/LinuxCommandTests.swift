#if os(Linux)
import XCTest
@testable import VervellumKit

final class LinuxCommandTests: XCTestCase {

    func testNoArgumentsStartsThePanel() {
        XCTAssertEqual(LinuxCommand(arguments: []), .panel)
    }

    func testHelpVersionShortcutAndServiceFlagsKeepTheirMeaning() {
        XCTAssertEqual(LinuxCommand(arguments: ["--help"]), .help)
        XCTAssertEqual(LinuxCommand(arguments: ["-h"]), .help)
        XCTAssertEqual(LinuxCommand(arguments: ["--version"]), .version)
        XCTAssertEqual(LinuxCommand(arguments: ["--install-shortcut"]), .installShortcut)
        XCTAssertEqual(LinuxCommand(arguments: ["--gapplication-service"]), .service)
    }

    func testAskAndEveryLevelFlagPreserveTheirArguments() {
        XCTAssertEqual(LinuxCommand(arguments: ["--ask", "What", "changed?"]),
                       .ask(flag: "--ask", level: .standard, arguments: ["What", "changed?"]))
        for level in ResearchLevel.ordered {
            let expected = LinuxCommand.ask(flag: "--\(level.command)", level: level,
                                            arguments: ["question"])
            XCTAssertEqual(LinuxCommand(arguments: ["--\(level.command)", "question"]), expected)
        }
        XCTAssertEqual(LinuxCommand(arguments: ["--DEEP-ROUNDS", "question"]),
                       .ask(flag: "--DEEP-ROUNDS", level: .deep, arguments: ["question"]))
        XCTAssertEqual(LinuxCommand(arguments: ["--deep", "question"]),
                       .ask(flag: "--deep", level: .deep, arguments: ["question"]))
    }

    func testAPositionalTypoIsNotAPanelLaunch() {
        XCTAssertEqual(LinuxCommand(arguments: ["quesiton"]), .unexpectedArgument("quesiton"))
        XCTAssertEqual(LinuxCommand(arguments: ["question", "--ask"]),
                       .unexpectedArgument("question"))
    }

    func testUnknownOptionsRemainUnknownOptions() {
        XCTAssertEqual(LinuxCommand(arguments: ["--askk", "question"]),
                       .unknownOption("--askk"))
        // The old hasPrefix("-") path stripped these first two characters and would
        // have mistaken this for the valid --deep-rounds flag.
        XCTAssertEqual(LinuxCommand(arguments: ["-deep-rounds", "question"]),
                       .unknownOption("-deep-rounds"))
        XCTAssertEqual(LinuxCommand(arguments: ["-Xdeep-rounds", "question"]),
                       .unknownOption("-Xdeep-rounds"))
    }
}
#endif
