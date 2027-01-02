# Changelog

## 0.6.0

- On Linux, search History by question, answer or source. Open a source
  directly from its citation number and expand the research details to
  inspect the plan and searches.
- Use slash commands and keyboard shortcuts in the Linux panel. Closing
  the window keeps research running. Use `vervellum --quit` to stop it.
  The new manual page lists the command-line options.
- The Linux panel reloads provider settings before the next question.
  An invalid edit leaves the last valid settings in effect.
- Ordinary text pastes on Linux now redact likely credentials by default.
  Review the text before sending it. Middle-click pastes and dropped text
  can bypass the check.
- The Agent loop can use attached images on each of up to 16 steps.
  Each step can incur charges. Turn off **Send attached images** for a
  provider to withhold images.
- Improved draft recovery and attachment cleanup. Linux now asks for
  confirmation before deleting saved threads.

## 0.5.0

- Releases include an `.rpm` for Fedora and openSUSE. It installs the same files
  as the `.deb`.
- The Flatpak carries its description and version, so software centers and
  `flatpak list` show them.
- The Flatpak names the settings file it reads,
  `~/.var/app/ch.lkmc.Vervellum/config/vervellum/settings.json`. It used to send
  you to `~/.config/vervellum`, which it never opens.
- "Set Up Keyboard Shortcut" says how to add the shortcut by hand where Vervellum
  cannot set it: in the Flatpak, and on desktops other than GNOME. It did nothing
  there. The Flatpak no longer asks for access to the desktop's settings.

## 0.4.0

- The release includes a universal Mac disk image and ZIP, a Debian
  package for Ubuntu 24.04 or later, and a Flatpak for Linux.

- The macOS app's update checks now use the shared Updraft package, like the
  sibling apps. Downloads are verified (HTTPS GitHub hosts including
  redirects, exact size, SHA-256 when the release publishes one) and carry the
  quarantine attribute so Gatekeeper checks them; assets for another OS or of
  an unknown type are no longer offered. A failed download shows an alert
  offering the release page instead of opening it silently. Check for Updates
  during a background check is reported instead of dropped, Skip This Version
  survives a re-tag, the release page opened is always Vervellum's GitHub
  page, and the daily check runs at 90% of the interval so a punctual timer no
  longer skips a day.
- Global shortcuts now use the shared Keycap package. The recorder refuses
  shortcuts macOS reserves (⌘Q, ⌘W, ⌘H, ⌘M, ⌘Space, ⌘Tab, their ⇧ variants and
  ⇧⌘3 to ⇧⌘6) and accepts a bare function key; a refused shortcut saved
  earlier is not registered, and Settings ▸ Shortcuts says so. Escape cancels
  recording even with modifiers held, Space or Return starts recording when
  the recorder has focus, held modifiers show while recording, and the
  recorder shows keypad Enter, function, Help and keypad Clear keys by their
  standard names, and the panel's hint shows the same name, so a shortcut saved
  earlier matches the recorder without being recorded again. The stored label is
  preserved for older builds. The Linux build is unchanged.
- Earlier history lives in the commit log and the GitHub releases.
