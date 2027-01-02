# CI/CD

Vervellum uses GitHub Actions for builds, releases, and optional review. CI runs on every pull request and on
pushes to `main`; releases are produced by pushing a version tag. Everything works with
**no secrets configured** — the only optional secret is the automated reviewer's key.

**Mac jobs.** GitHub has few Mac machines, so the Mac jobs run only for releases and
when started by hand (`gh workflow run ci.yml --ref <branch>`). On pull requests and
pushes to `main` they are skipped.

| Workflow | Trigger | Purpose |
| --- | --- | --- |
| `.github/workflows/ci.yml` | Manual dispatch; skipped on PRs and pushes to `main` | Test and upload a universal macOS ZIP. |
| `.github/workflows/linux.yml` | PRs, pushes to `main`, manual dispatch | Build, test and package on Ubuntu. |
| `.github/workflows/release.yml` | Pushing a `v*` tag | Build both platforms, publish a GitHub Release with a `.dmg`, a `.zip`, a `.deb`, an `.rpm` and a Flatpak, and verify what was published. |
| `.github/workflows/glm-review.yml` | PRs from this repository | Starts automated review. |
| `.github/workflows/zai-code-review.yml` | Reusable workflow | Implements automated review. |

Every third-party action is pinned to an **immutable commit SHA**, with the version in
a trailing comment. A mutable tag like `@v4` can be repointed at tampered code after
the fact; a commit SHA cannot. `release.yml` holds `contents: write` and produces the
exact bytes the in-app updater offers to every user, so it gets the same discipline.

## Continuous integration (`ci.yml`)

One job on `macos-26` with Xcode pinned to `26.0`:

```bash
xcodebuild -project Vervellum.xcodeproj -scheme Vervellum \
  -destination 'platform=macOS' -resultBundlePath TestResults.xcresult \
  -test-timeouts-enabled YES -maximum-test-execution-time-allowance 60 \
  CODE_SIGNING_ALLOWED=NO clean test | xcbeautify
```

Notes on the shape of this job, each of which is there for a reason:

- **`workflow_dispatch` is enabled.** GitHub has throttled webhook delivery during
  Actions incidents, and `pull_request` events stopped starting workflows at all;
  dispatch goes through the API instead. It is also how CI is re-run without an empty
  commit.
- **`permissions: contents: read`.** The job only needs to read the repo; uploading test
  results uses the artifact API, which needs no extra scope.
- **`persist-credentials: false`.** Nothing runs `git` after checkout, so no token is
  left in `.git/config` for the duration of the build.
- **A 30-minute timeout.** A wedged `xcodebuild` is a documented failure mode, and macOS
  runners bill at 10×; without this it would burn six hours.
- **Individual tests time out after 60 seconds.** The hosted transcript test exercises
  scrolling on the main loop; a layout freeze can prevent XCTest's own waits from
  returning, so the external test runner must be able to stop the stuck host.
- **Concurrency cancels PR runs only.** Cancelling a push to `main` would leave that
  commit permanently marked "cancelled", masking breakage and putting holes in
  CI-status bisection.
- **Xcode is pinned**, so a runner-image bump cannot silently change the toolchain.
  Liquid Glass needs Xcode 26.

After tests pass, `scripts/package-macos.sh` builds the Release configuration,
checks for Apple Silicon and Intel code, and ad-hoc signs the app. Download
`Vervellum-macos-universal.zip` from the run's **Artifacts** section. On test
failure the job uploads the `.xcresult` bundle instead.

## Linux (`linux.yml`)

One job in the **official Swift container for the target Ubuntu release**, not
`swift-actions/setup-swift` on a bare runner. A `.deb` links against the library
versions present at build time, so the container is what guarantees the package
targets 24.04. Linux CI and tagged releases use the same digest of
`swift:6.1-noble`. They pull from `mirror.gcr.io` first because Docker Hub can
rate-limit shared runners. A first retry checks Docker Hub in case of a mirror
miss. Subsequent retries return to the mirror. APT has two Ubuntu sources for
`noble-security` so a mirror still syncing package files need not block a build.

The job builds the executable, runs shared tests and loopback provider fixtures,
checks native-close/reopen under Xvfb, validates the desktop entry, and packages
and installs the `.deb`. Loopback tests use Python's standard library, temporary
XDG directories, and fake keys; no external provider or user state is used.

`swift test` here runs the *same files* as the macOS suite, from
`Tests/VervellumKitTests/`. That is the mechanism that stops the two platforms drifting:
a change that breaks one platform's copy of a shared rule fails the other's build.
It is also what enforces the portability rule in `AGENTS.md` — a stray `import AppKit`
in the shared core compiles fine on a Mac and fails here immediately.

## Releases (`release.yml`)

Pushing a `v*` tag builds the Linux executable and runs the shared tests, provider
fixtures, launch and quit checks, GTK lifecycle tests, and desktop action checks.
It then builds the Debian package, verifies its contents and dependencies, installs
it, and tests the Flatpak and RPM made from that package. The macOS job downloads the three Linux artifacts before
publishing all five files together.

Run `ruby Tests/Integration/release_versions.rb` on macOS to check both version
steps without publishing. This also runs in Mac CI. Both steps use `sed` to
replace the first prerelease hyphen with a Debian tilde because the Linux
container uses `sh` and Bash versions differ in how they escape tildes.

`scripts/release.sh` does the bump, commit, tag and (with `--push`) the push:

```bash
scripts/release.sh 1.3.0 --push
```

**The tag is the source of truth** for the released version — CI derives
`MARKETING_VERSION` from `${GITHUB_REF_NAME#v}`. The script only keeps the committed
`MARKETING_VERSION` and the README's version marker in step, so local builds and the
in-app updater report the same number.

The job then:

1. **Runs the tests.** With no signing or notarization downstream, the suite is the only
   automated quality gate; a tag on a broken commit must not publish a release the
   updater immediately offers to everyone.
2. **Builds Release** with `CODE_SIGNING_ALLOWED=NO`.
3. **Ad-hoc signs** (`codesign --sign -`). This is not a Developer ID signature and the
   app is not notarized — it is the minimum required for the app to launch on Apple
   Silicon at all. Gatekeeper still warns. See SECURITY.md for what this costs.
4. **Packages** a `.zip` (via `ditto`) and a `.dmg` (via `create-dmg`). `create-dmg`
   exits non-zero on a headless runner even on success, so the file's existence is
   checked and `hdiutil verify` runs against it — a truncated or corrupt image must not
   ship as the release's preferred asset.
5. **Publishes** the release. A pre-release tag (one containing a hyphen, e.g.
   `v1.1.0-beta.1`) is marked as a prerelease and is *not* made "latest", or the
   updater's `releases/latest` fetch would offer the beta to every stable user and
   silently defeat its own prerelease gate.
6. **Verifies what was published.** All five assets are downloaded back from GitHub and
   byte-compared against what was built. A mismatched asset is deleted from the release
   before the job fails, so the updater cannot keep serving corrupt bytes while someone
   investigates.

### The Debian package

`packaging/build-deb.sh` builds with `--static-swift-stdlib`, which links Swift's runtime
and Foundation into the binary; glibc, GTK and libcurl stay dynamic. The musl Static
Linux SDK is not an option — it forbids `dlopen` entirely, and GTK needs it for GIO
modules, input methods and pixbuf loaders.

Three details that are easy to get wrong and are handled in the script:

- `Depends:` is generated by **`dpkg-shlibdeps` from the built ELF**, never hand-written.
  Ubuntu 24.04's 64-bit `time_t` transition renamed `libglib2.0-0` to `libglib2.0-0t64`
  and `libcurl4` to `libcurl4t64`, so a line copied from a 22.04 example produces an
  uninstallable package with no build-time error.
- `dpkg-deb --root-owner-group`, or every file is owned by the building user's uid.
- A version with no Debian revision makes this a *native* package, which requires
  `changelog.gz` rather than `changelog.Debian.gz`.

The statically linked runtime includes ICU, whose license must ship with the binary. The
script writes `copyright` and `Third-Party-Notices.txt` into `/usr/share/doc/vervellum/`
from `packaging/licenses/components.json`, and fails if the binary links a runtime or
ICU version those notices do not name. Both workflows check the files inside the built
`.deb`, and again under `/app/share/doc/vervellum/` in the Flatpak smoke step.

### The RPM package

`scripts/build-rpm.sh` unpacks the `.deb` and builds the `.rpm` from the same files, so
there is one Linux build to test. `rpm/vervellum.spec` holds what the `.deb` cannot
supply: the license tag, the dependencies under their rpm names and the file list. A
file added to the `.deb` fails the rpm build until the spec lists it.

`rpmbuild` reads the library dependencies from the binary. One is removed: Ubuntu's
libcurl versions its symbols (`CURL_OPENSSL_4`) and Fedora's does not, so a package that
asked for them could not be installed on Fedora. The program runs with either library.

`scripts/test-rpm.sh` installs the package in clean Fedora and openSUSE Tumbleweed
containers without recommended packages, checks that every linked library exists there,
and runs `vervellum --version`. The binary needs glibc 2.38, so distributions older than
Fedora 39 or openSUSE Leap 16 are refused at installation.

`scripts/test-flatpak.sh` installs the Flatpak and starts it: the app must open a window
and stay up.

## Automated review (`zai-code-review.yml`)

Runs on `pull_request_target`, which exposes repository secrets and a write-capable
token. That is why the job is gated on
`github.event.pull_request.head.repo.full_name == github.repository`: **it must never
run for a branch from an untrusted fork.** That condition is a security control, not
boilerplate. Without `ZAI_API_KEY`, the workflow reports success but performs no
review. That is reviewer unavailability, not approval.

`CLAUDE.md` describes how to work with the review rounds this produces, including when
to declare steady state and stop.

## Running the checks locally

```bash
# macOS
xcodebuild -project Vervellum.xcodeproj -scheme Vervellum \
  -destination 'platform=macOS' clean test

# Linux
swift build -c release --product vervellum
swift test --parallel
python3 Tests/Integration/provider_fixtures.py .build/release/vervellum
xvfb-run --auto-servernum swift test --skip-build --filter LinuxPanelLifecycleTests
packaging/build-deb.sh 0.1.0
```

`scripts/build.sh` and `scripts/release.sh` are thin stubs over the shared `lkm-build`
and `lkm-release` engines from
[`release-tool`](https://github.com/L-K-M/release-tool). They only export
`BUILD_*` / `RELEASE_*` configuration; no release logic belongs in them.
