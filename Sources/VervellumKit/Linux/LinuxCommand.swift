#if os(Linux)
import Foundation

/// The Linux executable's command-line grammar, kept apart from running a command.
///
/// The whole command line is classified before anything runs, so a typo is answered
/// with a message instead of being acted on. Only an empty argument list starts the
/// panel. Treating an unrecognised word as a panel launch made
/// `vervellum "what is a velvet ant"` open a window and answer nothing, and on a
/// machine with no display fail with a GTK error instead of naming the mistake.
enum LinuxCommand: Equatable {
    case panel
    case help
    case version
    case installShortcut
    case quit
    case service
    /// A flag this command line does not know.
    case unknownOption(String)
    /// Words that are no command: bare words where a flag belongs, or words after an
    /// option that takes none. `after` names that option, when there was one.
    case unexpectedArgument([String], after: String?)
    /// Everything after the flag is the question, whatever those words look like: a
    /// question is natural language and may contain a word that starts with a dash.
    /// That is also why a level flag belongs before the question rather than after it.
    case ask(flag: String, level: ResearchLevel, arguments: [String])

    /// The options that stand alone. None takes an argument, so a word after one is a
    /// mistake and is refused before the option runs: it must not stop a running panel
    /// (`--quit`), change the desktop's settings (`--install-shortcut`) or start the
    /// service. `--gapplication-service` is among them because the session bus starts
    /// the app with exactly that and nothing else.
    ///
    /// `--ask` and the level flags are deliberately absent: they take a question, which
    /// is any number of words.
    static let standaloneOptions: [String: LinuxCommand] = [
        "--help": .help,
        "-h": .help,
        "--version": .version,
        "--quit": .quit,
        "--install-shortcut": .installShortcut,
        "--gapplication-service": .service,
    ]

    init(arguments: [String]) {
        self = Self.parse(arguments)
    }

    private static func parse(_ arguments: [String]) -> LinuxCommand {
        guard let first = arguments.first else { return .panel }
        let rest = Array(arguments.dropFirst())
        if let command = standaloneOptions[first] {
            return rest.isEmpty ? command : .unexpectedArgument(rest, after: first)
        }
        guard first.hasPrefix("-") else { return .unexpectedArgument(arguments, after: nil) }

        // `--ask` is the verb and not a level: it means the level this app has always
        // asked at, rather than whatever the panel's selector was last set to. A script
        // that pins nothing must not change behaviour because somebody moved a chip.
        let level = first == "--ask" ? ResearchLevel.standard : namedLevel(for: first)
        guard let level else { return .unknownOption(first) }
        return .ask(flag: first, level: level, arguments: rest)
    }

    /// The level a `--flag` names, or nil when it names something else.
    ///
    /// Both the canonical `--deep-rounds` and the older `--deep` shapes, because a flag
    /// is the half of this app most likely to be sitting in somebody's shell script.
    ///
    /// Case-insensitive throughout, though only one of the two lines below says so:
    /// `ResearchLevel.named` lowercases what it is given, so `--DEEP-ROUNDS` resolves
    /// exactly as `--deep` does. Said here because the call site cannot show it, and a
    /// reader who assumes otherwise concludes the two spellings disagree.
    private static func namedLevel(for flag: String) -> ResearchLevel? {
        guard flag.hasPrefix("--") else { return nil }
        let word = String(flag.dropFirst(2))
        if let named = ResearchLevel.named(word) { return named }
        // The pre-levels flags, which were the level's bare name rather than its command
        // word: `--deep`, `--agent`, `--direct`.
        return ResearchLevel.ordered.first { $0.rawValue == word.lowercased() }
    }
}
#endif
