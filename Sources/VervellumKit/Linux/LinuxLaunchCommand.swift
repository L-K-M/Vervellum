#if os(Linux)
import Foundation

/// The Linux executable's command line, parsed without starting GTK or touching the
/// session bus. Keeping this pure makes exit behavior testable without a desktop.
enum LinuxLaunchCommand {

    enum Command: Equatable {
        case panel(asService: Bool)
        case help
        case version
        case quit
        case installShortcut
        case ask(String, level: ResearchLevel)
        case unexpectedArguments([String])
        case unknownOption(String)
        case missingQuestion(flag: String)
    }

    static func parse(_ arguments: [String]) -> Command {
        guard let first = arguments.first else { return .panel(asService: false) }

        switch first {
        case "--gapplication-service": return .panel(asService: true)
        case "--help", "-h": return .help
        case "--version": return .version
        case "--quit": return .quit
        case "--install-shortcut": return .installShortcut
        case "--ask": return question(arguments, flag: first, level: .standard)
        default:
            if first.hasPrefix("-"), let level = level(for: first) {
                return question(arguments, flag: first, level: level)
            }
            if first.hasPrefix("-") { return .unknownOption(first) }
            return .unexpectedArguments(arguments)
        }
    }

    private static func question(_ arguments: [String], flag: String,
                                 level: ResearchLevel) -> Command {
        guard let text = CLIQuestion.joined(arguments.dropFirst()) else {
            return .missingQuestion(flag: flag)
        }
        return .ask(text, level: level)
    }

    private static func level(for flag: String) -> ResearchLevel? {
        guard flag.hasPrefix("--") else { return nil }
        let word = String(flag.dropFirst(2))
        if let named = ResearchLevel.named(word) { return named }
        return ResearchLevel.ordered.first { $0.rawValue == word.lowercased() }
    }
}
#endif
