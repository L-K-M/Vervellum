#if os(Linux)
import Foundation
import CGtk

/// The Linux entry point.
///
/// Two modes, one pipeline:
///
/// * **`--ask "…"`** runs a research turn headlessly and prints the answer, its
///   verdicts and its sources. No GTK, no display, no session bus — which makes it the
///   thing to reach for on a server, in a script, and in CI, where it exercises the
///   entire shared core end to end.
/// * **No arguments** starts the panel: a GTK window that a desktop shortcut toggles.
///
/// Both are the *same* `ResearchRunner` the macOS app drives, so a fix to the pipeline
/// reaches every one of them.
public enum VervellumLinuxApp {

    /// The reverse-DNS identity, shared with the rest of the app. This one string is
    /// the D-Bus name, the `.desktop` basename and `StartupWMClass`, and all three break
    /// silently if they diverge: single-instance handling, the dock icon and desktop
    /// activation each key off it.
    static let applicationID = AppIdentity.bundleIdentifier

    public static func main() -> Int32 {
        let arguments = Array(CommandLine.arguments.dropFirst())

        switch arguments.first {
        case "--help", "-h":
            printUsage()
            return 0
        case "--version":
            print("vervellum \(AppIdentity.version)")
            return 0
        case "--quit":
            return runQuit()
        case "--install-shortcut":
            return ShortcutInstaller.install() ? 0 : 1
        case "--ask":
            return ask(arguments, flag: "--ask", level: ResearchLevel.standard)
        case "--gapplication-service":
            // D-Bus activation passes this. GLib's own convention, and it must not be
            // treated as an unknown option: the session bus starts the app this way when
            // the keyboard shortcut fires and nothing is running yet.
            return runPanel(asService: true)
        case .some(let flag) where flag.hasPrefix("-"):
            // Every level's own flag, and the older spellings, from one table — see
            // `level(for:)`. Asked here rather than in a `where` clause of its own, so
            // the lookup happens once and its answer is the one that is used: a `where`
            // that tested it and a body that asked again would need a fallback for a
            // case that cannot occur, which is a line nobody can ever check.
            //
            // After `--ask`, which is not a level: it is the verb, and it means the
            // level this app has always asked at rather than whatever the panel's
            // selector was last set to. A script that pins nothing must not change
            // behaviour because somebody moved a chip.
            if let level = level(for: flag) {
                return ask(arguments, flag: flag, level: level)
            }
            FileHandle.standardError.write(Data("vervellum: unknown option \(flag)\n".utf8))
            printUsage()
            return 2
        default:
            return runPanel(asService: false)
        }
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
    private static func level(for flag: String) -> ResearchLevel? {
        guard flag.hasPrefix("--") else { return nil }
        let word = String(flag.dropFirst(2))
        if let named = ResearchLevel.named(word) { return named }
        // The pre-levels flags, which were the level's bare name rather than its command
        // word: `--deep`, `--agent`, `--direct`.
        return ResearchLevel.ordered.first { $0.rawValue == word.lowercased() }
    }

    /// Runs one headless turn from `--flag "question"`, or explains the usage.
    private static func ask(_ arguments: [String], flag: String,
                            level: ResearchLevel) -> Int32 {
        guard let question = CLIQuestion.joined(arguments.dropFirst()) else {
            FileHandle.standardError.write(
                Data("usage: vervellum \(flag) \"your question\"\n".utf8))
            return 2
        }
        return runHeadless(question: question, mode: level)
    }

    /// Wraps `text` at `width` columns, indenting every line after the first.
    ///
    /// Hand-rolled because the alternative on Linux is `NSAttributedString` layout, and
    /// this is a terminal: words, spaces, and a column count is the whole problem.
    private static func wrapped(_ text: String, width: Int, indent: Int) -> String {
        let padding = String(repeating: " ", count: indent)
        var lines: [String] = []
        var line = ""
        for word in text.split(separator: " ") {
            if line.isEmpty {
                line = String(word)
            } else if line.count + 1 + word.count <= width {
                line += " " + word
            } else {
                lines.append(line)
                line = String(word)
            }
        }
        if !line.isEmpty { lines.append(line) }
        return lines.joined(separator: "\n" + padding)
    }

    private static func printUsage() {
        // Two columns, wrapped at the width the rest of this text is written to, with a
        // hanging indent under the flag. Built rather than typed because the summaries
        // come from `ResearchLevel` — the same words the panel and `/help` show — and
        // those are longer than a line.
        // Derived, not chosen: `padding(toLength:)` *truncates* a string longer than the
        // length it is given, so a level whose command word outgrew a hard-coded gutter
        // would have its flag silently clipped in `--help` — the one output whose job is
        // to tell someone what to type. Floored at the width the block was laid out to.
        let gutter = max(17, (ResearchLevel.ordered.map { "  --\($0.command)".count }.max() ?? 0) + 2)
        let levels = ResearchLevel.ordered.map { level -> String in
            let flag = "  --\(level.command)".padding(toLength: gutter, withPad: " ",
                                                      startingAt: 0)
            // No display name: the flag *is* the name, hyphenated. Printing both
            // ("--no-search  No search — Answers from…") puts two em-dashes in one line.
            let prose = level.summary
            return flag + wrapped(prose, width: 78 - gutter, indent: gutter)
        }.joined(separator: "\n")
        print("""
            vervellum — a hotkey-summoned research panel

            USAGE
              vervellum                     start the panel (or toggle a running one)
              vervellum --ask "question"    research a question and print the answer
              vervellum --install-shortcut  bind the summon shortcut in your desktop
              vervellum --version
              vervellum --quit               quit the running panel and its sessions
              vervellum --help

            HOW HARD TO LOOK
            \(levels)

              --ask asks at the level above named \(ResearchLevel.standard.displayName).
              The older flags --direct, --deep and --agent still work.

            The panel is toggled by a desktop keyboard shortcut, which runs:
              gapplication action \(applicationID) toggle

            CONFIGURATION
              Settings live in \(LinuxPaths.display(LinuxPaths.settingsFile));
              threads in \(LinuxPaths.display(LinuxPaths.threadsFile))
              (both honour the XDG variables).
              API keys go in your login keyring when one is available. They can also be
              supplied as VERVELLUM_MODEL_KEY and VERVELLUM_SEARCH_KEY, which is the
              right answer for a script or a container.
            """)
    }

    // MARK: Headless

    /// Runs one turn and prints it. Returns a shell-style exit code.
    private static func runHeadless(question: String, mode: ResearchRunner.Mode) -> Int32 {
        let environment = LinuxEnvironment()
        let settings = environment.preferences.providerSettings
        let problems = settings.problems(
            hasModelKey: environment.secrets.hasModelKey(for: settings),
            hasSearchKey: environment.secrets.hasSearchKey(for: settings),
            requiresSearch: mode.searches)
        guard problems.isEmpty else {
            FileHandle.standardError.write(Data(
                ("vervellum: not configured. " + problems.joined(separator: " ") + "\n").utf8))
            return 1
        }

        let runner = ResearchRunner(
            environment: .init(settings: settings, secrets: environment.secrets),
            trace: ResearchTrace(sink: StandardErrorLog()),
            // A question typed as an argument carries nothing: there is no composer to
            // paste into and no turn on disk to inherit from. Stated rather than
            // defaulted, so a later change that gives the command line attachments has
            // to come through here.
            attachmentBytes: { _ in nil })
        var draft = ResearchTurn(question: question)
        draft.model = environment.preferences.providerSettings.modelName
        draft.level = mode
        if mode == .direct { draft.notices = [.noEvidence] }
        // Immutable from here: the task's closure cannot capture a mutable variable.
        let turn = draft

        // A semaphore rather than an async `@main`: this process has no main loop to
        // give up, and the pipeline runs entirely on the cooperative pool.
        //
        // The results live in a class rather than in local `var`s because the task's
        // closure is concurrently-executing, and Swift does not allow such a closure to
        // mutate a captured variable — a captured *reference* it can.
        let output = Output()
        let finished = DispatchSemaphore(value: 0)

        Task {
            // No history: a one-shot command-line question is its own thread. Feeding
            // it the last GUI conversation would silently change the answer and cost
            // context the user did not ask to spend.
            output.turn = await runner.run(turn, mode: mode,
                                           history: []) { snapshot in
                // Progress goes to stderr so stdout stays a clean answer that can be
                // piped. Only stage *changes* are reported, or a streamed answer would
                // print a line per token.
                if snapshot.stage != output.lastStage {
                    output.lastStage = snapshot.stage
                    FileHandle.standardError.write(Data("… \(snapshot.stage.label)\n".utf8))
                }
            }
            finished.signal()
        }
        finished.wait()

        guard let result = output.turn else { return 1 }
        print(result.transcript)
        if let failure = result.failure {
            FileHandle.standardError.write(Data("vervellum: \(failure)\n".utf8))
            return 1
        }
        return 0
    }

    /// Somewhere for the headless run's task to put its results. See `runHeadless`.
    private final class Output {
        var turn: ResearchTurn?
        var lastStage: ResearchStage?
    }

    // MARK: Panel

    /// Quit is a remote command first: the ordinary shortcut-style invocation asks
    /// the primary instance to exit. With no primary instance there is nothing to
    /// stop, so a successful registration is enough and must not cold-start a panel.
    /// A plain GApplication, not GtkApplication: registering the latter initializes
    /// GTK and fails on a displayless host even though quitting needs no window.
    private static func runQuit() -> Int32 {
        let application = g_application_new(applicationID, vv_app_default_flags())!
        var error: UnsafeMutablePointer<GError>?
        guard g_application_register(application, nil, &error) != 0 else {
            let message = error.flatMap { $0.pointee.message.map { String(cString: $0) } }
                ?? "could not reach the session bus"
            FileHandle.standardError.write(Data("vervellum: \(message)\n".utf8))
            if let error { g_error_free(error) }
            g_object_unref(UnsafeMutableRawPointer(application))
            return 1
        }
        if g_application_get_is_remote(application) != 0 {
            // A synchronous remote call is deliberate: an older primary may not
            // export `quit`, and the asynchronous GActionGroup API cannot report
            // that failure (nor can flushing the connection prove delivery).
            guard vv_activate_remote_action(application, "quit", &error) != 0 else {
                let message = error.flatMap { $0.pointee.message.map { String(cString: $0) } }
                    ?? "could not reach the running application"
                FileHandle.standardError.write(
                    Data("vervellum: could not quit the running application: \(message)\n".utf8)
                )
                if let error { g_error_free(error) }
                g_object_unref(UnsafeMutableRawPointer(application))
                return 1
            }
        }
        g_object_unref(UnsafeMutableRawPointer(application))
        return 0
    }

    private static func runPanel(asService: Bool) -> Int32 {
        let application = gtk_application_new(applicationID, vv_app_default_flags())!
        let gapp = vv_gapp(application)

        if asService {
            // Started by the session bus rather than by a person. Without
            // `G_APPLICATION_IS_SERVICE`, GLib activates the application before entering
            // the main loop — so a cold shortcut press would show the panel *and then*
            // run the toggle action, hiding it again. The window should appear only when
            // something asks for it.
            g_application_set_flags(gapp, G_APPLICATION_IS_SERVICE)
        }

        // A stored reference: the panel must outlive the closure that creates it, and
        // GTK holds only a borrowed pointer to its window.
        var panel: LinuxPanel?
        func ensurePanel() -> LinuxPanel {
            if let panel { return panel }
            let created = LinuxPanel(application: application)
            panel = created
            return created
        }

        let toggle = g_simple_action_new("toggle", nil)!
        GTK.onActionActivated(UnsafeMutableRawPointer(toggle)) {
            // Builds the panel if it does not exist yet. When the session bus starts
            // Vervellum *because of* this action — which is what happens the first time
            // the shortcut is pressed after a reboot — GApplication invokes the action
            // without emitting "activate", so there is no window yet and a plain
            // `panel?.toggle()` would silently do nothing.
            ensurePanel().toggle()
        }
        g_action_map_add_action(vv_action_map(application), vv_action(toggle))

        let quit = g_simple_action_new("quit", nil)!
        GTK.onActionActivated(UnsafeMutableRawPointer(quit)) {
            panel?.flush()
            g_application_quit(gapp)
        }
        g_action_map_add_action(vv_action_map(application), vv_action(quit))

        // The desktop entry's "Set Up Keyboard Shortcut" action. For a D-Bus-activatable
        // application GNOME does not run a desktop action's `Exec` line: it calls
        // `org.freedesktop.Application.ActivateAction` with the action's identifier, and
        // GApplication looks that name up here. The identifier in the `.desktop` file and
        // the name below must therefore match exactly — the same is true of "toggle".
        let installShortcut = g_simple_action_new("install-shortcut", nil)!
        GTK.onActionActivated(UnsafeMutableRawPointer(installShortcut)) {
            guard !ShortcutInstaller.install() else { return }
            ensurePanel().explainShortcut()
        }
        g_action_map_add_action(vv_action_map(application), vv_action(installShortcut))

        // Register explicitly and early, so the remote branch can bail out without ever
        // entering the main loop. This is the point at which the process learns whether
        // it is the primary instance.
        var error: UnsafeMutablePointer<GError>?
        guard g_application_register(gapp, nil, &error) != 0 else {
            let message = error.flatMap { $0.pointee.message.map { String(cString: $0) } }
                ?? "could not reach the session bus"
            FileHandle.standardError.write(Data("vervellum: \(message)\n".utf8))
            if let error { g_error_free(error) }
            return 1
        }

        if g_application_get_is_remote(gapp) != 0 {
            // A second invocation — which is what the keyboard shortcut produces. Hand
            // the action to the running instance and exit; the action is always
            // dispatched in the primary instance.
            g_action_group_activate_action(vv_action_group(application), "toggle", nil)
            if let connection = g_application_get_dbus_connection(gapp) {
                g_dbus_connection_flush_sync(connection, nil, nil)
            }
            return 0
        }

        // Before any window exists, so the first one normally opens in the right style.
        if let connection = g_application_get_dbus_connection(gapp) {
            DesktopColourScheme.follow(over: connection)
        }

        GTK.onSignal(UnsafeMutableRawPointer(application), "activate") {
            ensurePanel().show()
        }
        GTK.onSignal(UnsafeMutableRawPointer(application), "shutdown") {
            // Also covers a quit that did not come through this window's action.
            panel?.flush()
        }

        // Without this a GApplication with no visible window exits, and a panel spends
        // most of its life with no window.
        g_application_hold(gapp)

        // The shortcut is installed on first run rather than from the package's
        // postinst: postinst runs as root with no user session bus and would write
        // root's dconf instead of the user's.
        ShortcutInstaller.installOnFirstRun(preferences: LinuxEnvironment.shared.preferences)

        return g_application_run(gapp, 0, nil)
    }
}
#endif
