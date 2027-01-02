#!/usr/bin/env python3
"""Exercise Linux launch, usage errors, and quit under an isolated session."""

import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


if __name__ == "__main__" and not os.environ.get("VERVELLUM_LINUX_LAUNCH_DBUS_ISOLATED"):
    # Never inherit a desktop session: --quit would terminate a real primary,
    # and the primary-instance test could pass against that instead of its child.
    os.environ["VERVELLUM_LINUX_LAUNCH_DBUS_ISOLATED"] = "1"
    os.environ.pop("DBUS_SESSION_BUS_ADDRESS", None)
    os.execvp("dbus-run-session", ["dbus-run-session", "--", sys.executable, *sys.argv])


BINARY = Path(sys.argv.pop(1)).resolve()
APP_ID = "ch.lkmc.Vervellum"
APPLICATION = os.environ.get("VERVELLUM_TEST_APPLICATION")
# Each of these takes no argument. A word after one is refused before the option runs.
STANDALONE_OPTIONS = ["--help", "-h", "--version", "--quit", "--install-shortcut",
                      "--gapplication-service"]


class LinuxLaunchTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory(prefix="vervellum-launch-")
        root = Path(self.directory.name)
        self.environment = dict(
            os.environ,
            XDG_CONFIG_HOME=str(root / "config"),
            XDG_DATA_HOME=str(root / "data"),
            GSETTINGS_BACKEND="memory",
            GTK_A11Y="none",
            GSK_RENDERER="cairo",
            LC_ALL="C",
            G_DEBUG="fatal-warnings",
        )

    def tearDown(self):
        self.directory.cleanup()

    def run_launch(self, *arguments, without_display=False):
        environment = self.environment
        if without_display:
            environment = dict(environment)
            environment.pop("DISPLAY", None)
            environment.pop("WAYLAND_DISPLAY", None)
        return subprocess.run(
            [str(BINARY), *arguments], env=environment,
            capture_output=True, text=True, timeout=10, check=False,
        )

    def assert_no_primary_instance(self):
        # A second invocation would otherwise hand its command to that instance.
        owned = subprocess.run(
            ["gdbus", "call", "--session", "--dest", "org.freedesktop.DBus",
             "--object-path", "/org/freedesktop/DBus",
             "--method", "org.freedesktop.DBus.NameHasOwner", APP_ID],
            env=self.environment, capture_output=True, text=True, timeout=10, check=False,
        )
        self.assertEqual(owned.returncode, 0, owned.stderr)
        self.assertEqual(owned.stdout.strip(), "(false,)",
                         "a command that starts nothing left the application running")

    def test_help_and_version_need_no_display(self):
        help_result = self.run_launch("--help", without_display=True)
        self.assertEqual(help_result.returncode, 0, help_result.stderr)
        self.assertEqual(help_result.stderr, "")
        self.assertIn("USAGE", help_result.stdout)
        self.assertIn("vervellum --quit", help_result.stdout)
        version_result = self.run_launch("--version", without_display=True)
        self.assertEqual(version_result.returncode, 0, version_result.stderr)
        self.assertTrue(version_result.stdout.startswith("vervellum "))

    def test_usage_errors_stay_on_stderr_and_start_no_panel(self):
        question = "what is a velvet ant"
        for arguments, diagnostic in [
            (("--unknown",), "vervellum: unknown option --unknown\n"),
            (("--ask", " \n\t "), 'usage: vervellum --ask "your question"\n'),
            ((question,), f'vervellum: unexpected argument "{question}". '
                          f'To ask a question, use: vervellum --ask "{question}"\n'),
            (("--quit", "now"), 'vervellum: unexpected argument "now" after --quit\n'),
        ]:
            with self.subTest(arguments=arguments):
                result = self.run_launch(*arguments)
                self.assertEqual(result.returncode, 2, result.stderr)
                self.assertEqual(result.stdout, "")
                self.assertTrue(result.stderr.startswith(diagnostic), result.stderr)
                # Only the unknown option needs the list of the known ones after it.
                self.assertEqual("USAGE" in result.stderr, arguments == ("--unknown",),
                                 result.stderr)
        self.assert_no_primary_instance()

    def test_a_word_after_a_standalone_option_runs_nothing(self):
        # Left alone, `--help` would print its text, `--install-shortcut` would speak to
        # gsettings, and `--gapplication-service` would stay running on the bus.
        for option in STANDALONE_OPTIONS:
            with self.subTest(option=option):
                result = self.run_launch(option, "unexpected")
                self.assertEqual(result.returncode, 2, result.stderr)
                self.assertEqual(result.stdout, "")
                self.assertEqual(
                    result.stderr,
                    f'vervellum: unexpected argument "unexpected" after {option}\n')
        self.assert_no_primary_instance()

    def test_install_shortcut_reports_on_the_stream_its_outcome_belongs_to(self):
        # Whether this machine has gsettings and GNOME's schema decides the outcome.
        # The streams do not: success is output, a refusal is a diagnostic, and GTK's
        # spelling of the keys never reaches the reader.
        result = self.run_launch("--install-shortcut")
        self.assertNotIn("<", result.stdout + result.stderr)
        if result.returncode == 0:
            self.assertEqual(result.stdout, "Bound Ctrl+Alt+Super+Space to Vervellum.\n")
            self.assertEqual(result.stderr, "")
        else:
            self.assertEqual(result.returncode, 1, result.stderr)
            self.assertEqual(result.stdout, "")
            self.assertTrue(result.stderr.startswith("vervellum: "), result.stderr)

    def test_quit_without_a_primary_instance_is_a_successful_noop(self):
        result = self.run_launch("--quit", without_display=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, "")

    def start_synthetic_primary(self, quit_action=False):
        environment = dict(self.environment)
        environment["VERVELLUM_TEST_QUIT_ACTION"] = "1" if quit_action else "0"
        process = subprocess.Popen(
            [APPLICATION], env=environment,
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
        )
        self.addCleanup(self.stop_process, process)
        ready = subprocess.run(
            ["gdbus", "wait", "--session", APP_ID],
            env=self.environment, capture_output=True, text=True,
            timeout=15, check=False,
        )
        self.assertEqual(ready.returncode, 0, ready.stderr)
        return process

    def stop_process(self, process):
        if process.poll() is None:
            process.kill()
        process.communicate(timeout=5)

    @unittest.skipUnless(APPLICATION, "Requires the synthetic application fixture")
    def test_missing_remote_quit_action_is_an_error(self):
        process = self.start_synthetic_primary()
        result = self.run_launch("--quit", without_display=True)
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertEqual(result.stdout, "")
        self.assertIn("could not quit the running application", result.stderr)
        self.assertIsNone(process.poll())

    @unittest.skipUnless(APPLICATION, "Requires the synthetic application fixture")
    def test_quit_reaches_a_synthetic_compatible_primary(self):
        process = self.start_synthetic_primary(quit_action=True)
        result = self.run_launch("--quit", without_display=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        _, stderr = process.communicate(timeout=15)
        self.assertEqual(process.returncode, 0, stderr)

    @unittest.skipUnless(APPLICATION, "Requires the synthetic application fixture")
    def test_direct_invocation_cannot_quit_an_inherited_session(self):
        # This fixture can really quit, so contacting our private bus would make
        # the test fail. A direct invocation must re-exec into another bus.
        process = self.start_synthetic_primary(quit_action=True)
        environment = dict(self.environment)
        environment.pop("VERVELLUM_LINUX_LAUNCH_DBUS_ISOLATED", None)
        result = subprocess.run(
            [sys.executable, str(Path(__file__).resolve()), str(BINARY),
             "LinuxLaunchTests.test_quit_without_a_primary_instance_is_a_successful_noop"],
            env=environment, capture_output=True, text=True,
            timeout=30, check=False,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIsNone(process.poll())

    def test_desktop_quit_uses_the_no_cold_start_command(self):
        desktop = Path(__file__).resolve().parents[2] / (
            "packaging/debian/ch.lkmc.Vervellum.desktop"
        )
        self.assertIn(
            "Exec=/usr/bin/vervellum --quit\n",
            desktop.read_text().split("[Desktop Action quit]\n", 1)[1],
        )

    @unittest.skipUnless(os.environ.get("DISPLAY"), "Requires the Xvfb wrapper")
    def test_quit_reaches_a_running_primary_instance(self):
        process = subprocess.Popen(
            [str(BINARY)], env=self.environment,
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
        )
        try:
            ready = subprocess.run(
                ["gdbus", "wait", "--session", APP_ID],
                env=self.environment, capture_output=True, text=True,
                timeout=15, check=False,
            )
            self.assertEqual(ready.returncode, 0, ready.stderr)
            result = self.run_launch("--quit")
            self.assertEqual(result.returncode, 0, result.stderr)
            _, stderr = process.communicate(timeout=15)
            self.assertEqual(process.returncode, 0, stderr)
        finally:
            if process.poll() is None:
                process.kill()
                process.communicate()


if __name__ == "__main__":
    unittest.main()
