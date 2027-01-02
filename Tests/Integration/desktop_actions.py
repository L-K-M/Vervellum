#!/usr/bin/env python3
"""The desktop entry's action identifiers are GApplication action names.

D-Bus activation looks the identifier up by name and a mismatch does nothing
silently, so this checks the one contract desktop-file-validate cannot see.
"""

from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[2]
APP_ID = "ch.lkmc.Vervellum"


def fail(message: str) -> None:
    print(f"desktop action contract: {message}", file=sys.stderr)
    raise SystemExit(1)


desktop = (ROOT / "packaging/debian" / f"{APP_ID}.desktop").read_text()
app = (ROOT / "Sources/VervellumKit/Linux/LinuxApp.swift").read_text()
match = re.search(r"^Actions=(.*)$", desktop, re.MULTILINE)
if not match:
    fail("the desktop entry declares no Actions key")

actions = [action for action in match.group(1).split(";") if action]
if not actions:
    fail("the Actions key is empty")

for action in actions:
    if not re.search(rf"^\[Desktop Action {re.escape(action)}\]$", desktop, re.MULTILINE):
        fail(f"{action!r} is listed but has no desktop action section")
    if not re.search(rf'g_simple_action_new\("{re.escape(action)}"', app):
        fail(f"{action!r} has no matching GApplication action")
    exec_line = f"Exec=gapplication action {APP_ID} {action}"
    if exec_line not in desktop:
        fail(f"{action!r} has no matching fallback Exec line")

print(f"desktop action contract: {len(actions)} actions match")
