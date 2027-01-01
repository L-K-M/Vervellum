#if os(Linux)

/// The Linux executable's command-line grammar, separate from running a command.
///
/// Only an empty argument list starts the panel. Treating an accidental word as a
/// panel launch makes a typo fail with a display error on a headless machine instead
/// of explaining the mistake.
enum LinuxCommand: Equatable {
    case panel
    case help
    case version
    case installShortcut
    case service
    case unknownOption(String)
    case unexpectedArgument(String)
    case ask(flag: String, level: ResearchLevel, arguments: [String])

    init(arguments: [String]) {
        guard let first = arguments.first else {
            self = .panel
            return
        }
        switch first {
        case "--help", "-h":
            self = .help
        case "--version":
            self = .version
        case "--install-shortcut":
            self = .installShortcut
        case "--gapplication-service":
            self = .service
        case "--ask":
            self = .ask(flag: first, level: .standard, arguments: Array(arguments.dropFirst()))
        default:
            if first.hasPrefix("--"), let level = ResearchLevel.named(String(first.dropFirst(2))) {
                self = .ask(flag: first, level: level, arguments: Array(arguments.dropFirst()))
            } else if first.hasPrefix("--"),
                      let level = ResearchLevel.ordered.first(where: {
                          $0.rawValue == String(first.dropFirst(2)).lowercased()
                      }) {
                // The pre-levels flags named the level itself: --direct, --deep, --agent.
                self = .ask(flag: first, level: level, arguments: Array(arguments.dropFirst()))
            } else if first.hasPrefix("-") {
                self = .unknownOption(first)
            } else {
                self = .unexpectedArgument(first)
            }
        }
    }
}

#endif
