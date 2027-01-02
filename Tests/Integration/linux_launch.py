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
    os.execvp("dbus-run-session", ["dbus-run-session", "--", sys.executable, *sys.argv])


BINARY = Path(sys.argv.pop(1)).resolve()
APP_ID = "ch.lkmc.Vervellum"
APPLICATION = os.environ.get("VERVELLUM_TEST_APPLICATION")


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

    def test_help_and_version_need_no_display(self):
        help_result = self.run_launch("--help", without_display=True)
        self.assertEqual(help_result.returncode, 0, help_result.stderr)
        self.assertIn("vervellum --quit", help_result.stdout)
        version_result = self.run_launch("--version", without_display=True)
        self.assertEqual(version_result.returncode, 0, version_result.stderr)
        self.assertTrue(version_result.stdout.startswith("vervellum "))

    def test_usage_errors_do_not_start_a_panel(self):
        for arguments, message in [
            (("--unknown",), "unknown option --unknown"),
            (("--ask", " \n\t "), "usage: vervellum --ask"),
        ]:
            with self.subTest(arguments=arguments):
                result = self.run_launch(*arguments)
                self.assertEqual(result.returncode, 2, result.stderr)
                if arguments == ("--unknown",):
                    self.assertIn("USAGE", result.stdout)
                else:
                    self.assertEqual(result.stdout, "")
                self.assertIn(message, result.stderr)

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
        self.assertIn("Unknown action ‘quit’", result.stderr)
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
