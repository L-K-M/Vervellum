#!/usr/bin/env python3
"""The desktop entry's action identifiers are GApplication action names.

D-Bus activation looks the identifier up by name and a mismatch does nothing
silently, so this checks the one contract desktop-file-validate cannot see. It
also checks each action's fallback Exec line, for a launcher that does not speak
D-Bus activation.

Usage: desktop_actions.py [desktop-file]

Without an argument it reads the entry in the repository; with one, an installed
copy.
"""

from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[2]
APP_ID = "ch.lkmc.Vervellum"
# How a launcher that does not speak D-Bus activation runs each action. Quit is the
# exception: `gapplication action` starts an application that is not running, so a quit
# would wake the panel merely to stop it. The binary's own command asks the running
# instance and cold-starts nothing.
FALLBACK_EXEC = {
    "toggle": f"Exec=gapplication action {APP_ID} toggle",
    "install-shortcut": f"Exec=gapplication action {APP_ID} install-shortcut",
    "quit": "Exec=/usr/bin/vervellum --quit",
}


def fail(message: str) -> None:
    print(f"desktop action contract: {message}", file=sys.stderr)
    raise SystemExit(1)


def groups(text: str) -> dict[str, list[str]]:
    """The lines of each `[group]` of an ini-style file, in order."""
    found: dict[str, list[str]] = {}
    current = None
    for line in text.splitlines():
        if line.startswith("[") and line.endswith("]"):
            current = line[1:-1]
            found[current] = []
        elif current is not None:
            found[current].append(line)
    return found


desktop_path = Path(sys.argv[1]) if len(sys.argv) > 1 else (
    ROOT / "packaging" / "debian" / f"{APP_ID}.desktop"
)
desktop = desktop_path.read_text()
app = (ROOT / "Sources/VervellumKit/Linux/LinuxApp.swift").read_text()
match = re.search(r"^Actions=(.*)$", desktop, re.MULTILINE)
if not match:
    fail("the desktop entry declares no Actions key")

actions = [action for action in match.group(1).split(";") if action]
if not actions:
    fail("the Actions key is empty")

sections = groups(desktop)
# The desktop entry spec wants both directions: an action that is listed and missing
# shows nothing, and one that is defined and unlisted is never offered.
for name in sections:
    if name.startswith("Desktop Action ") and name[len("Desktop Action "):] not in actions:
        fail(f"{name[len('Desktop Action '):]!r} has a section but is not in Actions")

for action in actions:
    section = sections.get(f"Desktop Action {action}")
    if section is None:
        fail(f"{action!r} is listed but has no desktop action section")
    if not re.search(rf'g_simple_action_new\("{re.escape(action)}"', app):
        fail(f"{action!r} has no matching GApplication action")
    if action not in FALLBACK_EXEC:
        fail(f"{action!r} has no fallback Exec line to check against")
    # Looked for in the action's own section: the entry lists several Exec lines.
    if FALLBACK_EXEC[action] not in section:
        fail(f"{action!r} does not fall back to: {FALLBACK_EXEC[action]}")

# The quit line names an absolute path, so it only runs where the package puts the
# binary. `toggle` and `install-shortcut` go through gapplication instead and do not
# depend on it.
installed = FALLBACK_EXEC["quit"].split()[0].removeprefix("Exec=")
if f'"$STAGE{installed}"' not in (ROOT / "packaging/build-deb.sh").read_text():
    fail(f"the package does not install the binary at {installed}, which Quit Vervellum runs")

print(f"desktop action contract: {len(actions)} actions match")
