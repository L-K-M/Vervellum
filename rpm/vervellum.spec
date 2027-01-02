# The .rpm carries the files of the .deb. scripts/build-rpm.sh passes their
# directory as payload and the version as deb_version; rpmbuild adds the
# libraries the program links.
Name:           vervellum
Version:        %{deb_version}
Release:        1
Summary:        Hotkey-summoned research panel
License:        Unlicense AND (Apache-2.0 WITH Swift-exception) AND Unicode-3.0
URL:            https://github.com/L-K-M/Vervellum
# Binds the desktop keyboard shortcut.
Requires:       /usr/bin/gsettings
# Keeps API keys in the login keyring.
Recommends:     /usr/bin/secret-tool

%description
Vervellum plans web searches, runs them, and writes an answer that can cite only
the sources it actually retrieved. It then grades its own claims against that
evidence and shows every verdict, including the ones the evidence could not settle.

The panel is summoned by a desktop keyboard shortcut. Closing its window hides it;
"vervellum --quit" stops it. Vervellum can also answer on the command line with
"vervellum --ask", which needs no display. See vervellum(1) for the other options.

Install secret-tool to keep API keys in your login keyring; without it they are
read from VERVELLUM_MODEL_KEY and VERVELLUM_SEARCH_KEY, or from a mode-0600 file.

%install
mkdir -p %{buildroot}
cp -a %{payload}/. %{buildroot}/

%files
%{_bindir}/vervellum
%{_datadir}/applications/ch.lkmc.Vervellum.desktop
%{_datadir}/dbus-1/services/ch.lkmc.Vervellum.service
%{_datadir}/icons/hicolor/*/apps/ch.lkmc.Vervellum.png
%dir %{_datadir}/doc/vervellum
%license %{_datadir}/doc/vervellum/copyright
%license %{_datadir}/doc/vervellum/Third-Party-Notices.txt
%{_mandir}/man1/vervellum.1*
