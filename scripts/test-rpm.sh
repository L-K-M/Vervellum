#!/usr/bin/env bash
set -euo pipefail
# Install an .rpm in clean Fedora and openSUSE containers and check it there.
# Usage:
#   scripts/test-rpm.sh app.rpm [command [argument...]]
#
# The command, for example `app --version`, runs after the installation.
# OPTIONAL_LIBRARIES names libraries that may be missing because the app
# loads them only on demand. RPM_TEST_IMAGES replaces the images. Needs Docker.

# The distributions' own registries: Docker Hub rate-limits shared runners.
IMAGES="${RPM_TEST_IMAGES:-quay.io/fedora/fedora:45 registry.opensuse.org/opensuse/tumbleweed}"

(($# >= 1)) || { echo "usage: scripts/test-rpm.sh app.rpm [command...]" >&2; exit 2; }
RPM="$1"
shift

for image in $IMAGES; do
  echo "== $image: $(basename "$RPM")"
  docker run --rm -i -e OPTIONAL_LIBRARIES "$image" bash -euo pipefail -c '
    cat > /tmp/app.rpm
    # Without recommended packages: the hard dependencies have to suffice.
    if command -v dnf >/dev/null; then
      dnf -y -q --setopt=install_weak_deps=False --setopt=tsflags= install /tmp/app.rpm
    else
      zypper --non-interactive --quiet install --no-recommends --allow-unsigned-rpm /tmp/app.rpm
    fi >/tmp/install.log 2>&1 || { tail -n 40 /tmp/install.log >&2; exit 1; }

    name=$(rpm -qp --qf "%{NAME}" /tmp/app.rpm)
    rpm -V "$name"

    files=$(rpm -ql "$name")
    export LD_LIBRARY_PATH=$(grep "[.]so" <<<"$files" | xargs -r -d "\n" dirname | sort -u | paste -sd :)
    missing=$(while IFS= read -r file; do
      [ -f "$file" ] && ldd "$file" 2>/dev/null | sed -n "s|^[[:space:]]*\(.*\) => not found.*|\1 ($file)|p" || true
    done <<<"$files")
    for library in ${OPTIONAL_LIBRARIES:-}; do
      missing=$(grep -v "^$library " <<<"$missing" || true)
    done
    if [ -n "$missing" ]; then
      printf "missing libraries:\n%s\n" "$missing" >&2
      exit 1
    fi

    if (($#)); then "$@"; fi
    echo "installed and checked $(rpm -q "$name")"
  ' bash "$@" < "$RPM"
done
