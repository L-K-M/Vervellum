#if os(Linux)
import XCTest
@testable import VervellumKit

/// The grammar of `vervellum`'s command line, which `VervellumLinuxApp.main` runs.
final class LinuxCommandTests: XCTestCase {

    func testManualDocumentsEveryPrimaryOptionAndOnlyValidFlags() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let page = try String(contentsOf: root.appendingPathComponent("packaging/debian/vervellum.1"),
                              encoding: .utf8).replacingOccurrences(of: "\\-", with: "-")
        let tokens = page.split { !$0.isLetter && !$0.isNumber && $0 != "-" }
        let flags = Set(tokens.map(String.init).filter { $0.hasPrefix("-") && $0.count > 1 })
        let required = Set(LinuxCommand.standaloneOptions.keys)
            .union(ResearchLevel.ordered.map { "--\($0.command)" }).union(["--ask"])
        XCTAssertEqual(required.subtracting(flags), [])
        for flag in flags {
            XCTAssertNotEqual(LinuxCommand(arguments: [flag]), .unknownOption(flag), flag)
        }
    }

    func testNoArgumentsStartsThePanel() {
        XCTAssertEqual(LinuxCommand(arguments: []), .panel)
    }

    func testStandaloneOptionsKeepTheirMeaning() {
        XCTAssertEqual(LinuxCommand(arguments: ["--help"]), .help)
        XCTAssertEqual(LinuxCommand(arguments: ["-h"]), .help)
        XCTAssertEqual(LinuxCommand(arguments: ["--version"]), .version)
        XCTAssertEqual(LinuxCommand(arguments: ["--install-shortcut"]), .installShortcut)
        XCTAssertEqual(LinuxCommand(arguments: ["--quit"]), .quit)
        XCTAssertEqual(LinuxCommand(arguments: ["--gapplication-service"]), .service)
    }

    /// A stray word must stop the option rather than ride along with it: one after
    /// `--quit` must not stop a running panel, one after `--install-shortcut` must not
    /// reach the desktop's settings, and one after `--gapplication-service` must not
    /// start a resident service.
    func testAWordAfterAStandaloneOptionIsRefusedBeforeTheOptionRuns() {
        for option in LinuxCommand.standaloneOptions.keys.sorted() {
            XCTAssertEqual(LinuxCommand(arguments: [option, "unexpected"]),
                           .unexpectedArgument(["unexpected"], after: option), option)
            XCTAssertEqual(LinuxCommand(arguments: [option, "one", "two"]),
                           .unexpectedArgument(["one", "two"], after: option), option)
        }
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

    /// A question is natural language and may contain a word that starts with a dash,
    /// so nothing after the verb is ever parsed. It is also why a level flag has to be
    /// typed first: after the verb it is simply asked about.
    func testEverythingAfterTheVerbIsTheQuestion() {
        XCTAssertEqual(LinuxCommand(arguments: ["--ask", "what", "does", "--verbose", "do"]),
                       .ask(flag: "--ask", level: .standard,
                            arguments: ["what", "does", "--verbose", "do"]))
    }

    func testAPositionalTypoIsNotAPanelLaunch() {
        XCTAssertEqual(LinuxCommand(arguments: ["quesiton"]),
                       .unexpectedArgument(["quesiton"], after: nil))
        XCTAssertEqual(LinuxCommand(arguments: ["what", "is", "a", "velvet", "ant"]),
                       .unexpectedArgument(["what", "is", "a", "velvet", "ant"], after: nil))
        XCTAssertEqual(LinuxCommand(arguments: ["question", "--ask"]),
                       .unexpectedArgument(["question", "--ask"], after: nil))
    }

    func testUnknownOptionsRemainUnknownOptions() {
        XCTAssertEqual(LinuxCommand(arguments: ["--askk", "question"]),
                       .unknownOption("--askk"))
        // A single dash is not a level flag with its dashes stripped.
        XCTAssertEqual(LinuxCommand(arguments: ["-deep-rounds", "question"]),
                       .unknownOption("-deep-rounds"))
        XCTAssertEqual(LinuxCommand(arguments: ["-Xdeep-rounds", "question"]),
                       .unknownOption("-Xdeep-rounds"))
        XCTAssertEqual(LinuxCommand(arguments: ["--"]), .unknownOption("--"))
    }
}
#endif
