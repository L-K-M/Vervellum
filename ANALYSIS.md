# Vervellum research backlog

Linux-only pass 2027-01-02 (swe-2-1): reviewed `origin/main` at `e38090a` with the
ux-design GNOME/GTK/Wayland guidance, using source, tests, packaging and the macOS
front end as the intended-parity reference. Unlike the rendered passes below, this
host had no Linux GUI or working container, so the review is static and Linux CI is
the real validation. Ten focused PRs are open: #369 (show attachment records in
Linux turns), #371 (`--quit`, a desktop Quit action, Hide wording and scoped Linux
documentation), #374 (Linux paste redaction), #375 (accessible names for icon-only
remove/delete buttons), #376 (sweep attachments after durable thread deletion), #377
(honest queued-question truncation), #378 (refresh visible History when detached
runs save), #379 (run the full Linux verification gate in the tag release workflow),
#380 (move credential reads off the asking thread and deduplicate them) and #381
(native deletion confirmation plus Delete all history). Several overlap open PRs
from the passes below; compare before merging. At handoff almost every check and
GoodPrompt run was still queued, and #369's reviewer run failed before producing
findings, so none of these should be treated as verified merely because it is open.
Real GNOME/KDE Wayland, Orca/AT-SPI, IME, a live keyring, Flatpak installation and
rendered layout were not available. The durable remainder is consolidated in the
SWE 2.1 section at the end; existing items are cross-referenced rather than
duplicated.

Linux-only pass 2027-01-02 (glm-5-4): reviewed `origin/main` at `e38090a` with the
ux-design GNOME/GTK guidance. Built the GTK front end in an Ubuntu 24.04 arm64 container
(GTK 4.14.5, Swift 6.1.3, the CI image family), drove the real window under Xvfb with a
synthetic loopback provider, and measured contrast from the rendered pixels. Sixteen focused
PRs are open: #352 (skip the GTK lifecycle tests without a display, F10), #356 (scheme-aware
thread colours and markup polish, the Linux half of A27), #357 (themed icons instead of emoji),
#359 (focus after rebuilds), #360 (a stopped turn shows its trail, A75a on Linux), #361
(level selector as linked toggle groups, G01 and G04), #362 (reload the settings file before
each question, part of A18c), #363 (CLI positional arguments, settings path in the error,
shortcut feedback), #364 (remove a deleted thread's bytes by name, a Linux instance of
L09), #365 (Core copy names the settings file on Linux), #366 (an actionable unconfigured
state with the shortcut hint), #367 (header bar as the title bar), #368 (composer focus
ring, suggested Ask), #370 (Ctrl+N, Ctrl+H, Ctrl+., Ctrl+W, part of A24), #372 (drops
anywhere, hairline between turns) and #373 (manual page, AppStream copy). The section at the
end lists what remains and which of these overlap other open Linux PRs.

Linux-only pass 2027-01-02 (deepseek-4-1-flash-1): reviewed `origin/main` at `e38090a`
with the ux-design GNOME/GTK/Wayland guidance. Built and ran the GTK front end in an
Ubuntu 24.04 arm64 container with Swift 6.4 and GTK 4.14.5, drove it under Xvfb with
synthetic settings and threads, and inspected Adwaita light/dark, narrow and 140% views
plus History, paste, follow-up, completion, deletion and markup-rendering states. Eight
focused PRs are open: #323 (History scroll restore, window Escape and focus), #330
(accessible names, non-selectable chrome and labelled row actions), #332 (preserve a
typed draft on follow-up), #338 (Linux Ctrl-V redaction), #344 (theme-foreground
contrast and sentence-case evidence headings), #351 (durable History deletion and
attachment cleanup), #355 (Pango delimiter-run parsing) and #358 (slash completion
palette). Several overlap Linux PRs from the concurrent passes above; compare before
merging. Real GNOME/KDE Wayland, Orca, IME, a live keyring, Flatpak and real-device
installation remain unverified. Remaining work from this pass is DSF01 to DSF04 at the
end; related items are cross-referenced rather than duplicated.

Linux-only pass 2027-01-02 (deepseek-4-1-flash-3): reviewed `origin/main` at `e38090a`
with the `ux-design` GNOME/GTK/Wayland guidance. The Linux release build and the
1,061-test suite ran in the Swift 6.1 Ubuntu 24.04 container, followed by rendered
Xvfb checks with synthetic threads in Adwaita light and dark, at default and minimum
width and 140% thread scale. Seven focused PRs are open: #328 (keyboard focus and
window Escape), #337 (searchable, safe Linux History), #339 (readiness cache across
summons), #345 (measured light and dark semantic contrast), #349 (native GTK header and
shell polish), #353 (truthful Linux copy, shortcut feedback and CLI streams) and #354
(Pango bold-italic delimiter runs). Several overlap PRs and backlog entries from the
other Linux passes above; compare before merging. Real GNOME/KDE Wayland, Orca, a live
keyring, streaming provider and Flatpak install were not available. Remaining work from
this pass is DFL01 to DFL03 at the end; existing related items are cross-referenced
rather than duplicated.

Linux-only pass 2027-01-02 (opus-5-6): reviewed `origin/main` at `e38090a`, and unlike
the other Linux passes of that day ran the GTK build: Ubuntu 24.04 arm64 container, GTK
4.14.5, Xvfb with openbox, synthetic threads and a loopback streaming provider. Ten PRs
are open: #310 (follow a streaming answer; open saved threads at the latest question),
#316 (leave keys to the input method while composing), #320 (window keys, Tab leaves the
composer, focus returns to it), #326 (colours per light and dark theme, desktop colour
scheme through the portal), #331 (history search, delete confirmation, clicks lost to
rebuilds), #333 (header bar, level toggles, no focusable chrome text), #340 (one widget
per answer block, Copy button; contains #310), #342 (cited sources first, verdict links),
#347 (slash suggestions; contains #316) and #348 (`--quit` and a launcher action). All ten
merge together without conflicts, and the merged tree was run and looked at. Several
cover the same ground as PRs listed by the passes below, so compare before merging.
Not seen: GNOME or KDE on Wayland, IBus or Fcitx, Orca, a real portal or keyring, the
Flatpak. Notes are in place below and new items are OP01 to OP06 at the end.

Linux-only review pass 2027-01-02 (deepseek-4-1-flash-2): reviewed `origin/main`
at `e38090a` with the ux-design GNOME/GTK/Wayland guidance. Ten focused PRs
remain open: #306 preserves literal private-use characters in Pango citation
masking; #308 keeps local `/help`, `/copy` and `/model` notices from re-aging or
reordering saved history; #311 clears armed attachments for non-ask Linux
commands and restores History after a refused queue-full ask; #313 adds visible
page-read/search-summary provenance and links valid finding citations in GTK;
#314 names icon-only removal actions and tracks the retry control's running
state; #318 avoids rebuilding Linux History rows on every streamed snapshot;
#319 replaces the custom Linux header with a native GTK header bar; #322 routes
Escape and Ctrl-W at the window level; #325 keeps CLI diagnostics and synthetic
progress on stderr with the right TTY behavior; and #327 adds an inline
slash-command completion strip. Linux CI and GoodPrompt findings were addressed
through follow-up commits where required; any checks still queued at handoff
remain visibly unfinished. This host had no Linux desktop, Wayland compositor,
Orca session or real keyring, so rendered appearance, focus order, IME and
measured latency remain unverified. No other agent's branch or PR was inspected.

Linux-only Codex pass 2027-01-02 (step-5-3): reviewed `origin/main` at `e38090a`.
Four focused PRs are open: #289 (CLI argument errors and non-TTY progress), #292
(visible page-read/search-summary status in GTK source rows), #299 (reload externally
edited Linux settings before the next question and retain the empty-state cache), and
#303 (native GTK history-deletion confirmation and an accessible delete label). The
shared settings tests pass locally; Linux CI is the rendered/package check. No Linux
desktop, Wayland compositor, Orca session, real keyring, or user device was available,
so appearance, focus behavior, shortcut activation, and measured latency remain
unverified. No other agent's branch or PR was inspected. Remaining Linux work is
annotated in A17, A18c, A20, A28, A30, A36i, A60h, A83a, G01 and LR05 below.

Mistral Vibe pass 2026-11-21: reviewed against `origin/main` at `1ed52ba`; a full
read of the shared core, the store/text layer, the macOS views/settings and the
composer-command layer, plus three parallel helper deep-reads (full write-up in
`tmp.md`). Eight PRs were open at review time: #230 (header-button hit areas; also
the target-size half of C06), #239 (thread scroll shortcuts; a slice of A65), #241
(URL-scheme redaction; adjacent to A63), #244 (shared composer whitespace),
#246 (About version string), #250 (unbounded citation digits), #251 (hostile source
fields) and #253 (theme restyle of the open thread). #230, #239, #241, #244, #251
and #253 merged; #250's work landed in #245; #246 closed refuted (the pinned updater
returns a non-optional String, so the About pane never showed "Optional") and its
finding is retired. Slices are annotated in place below.
New findings from this pass are A87–A99, N15–N24 and the D01–D09 delight ideas,
appended at the end. Concurrent branches and other agents' PRs were not inspected
during this review.

Codex (little-platypus) pass 2026-11-21: reviewed against `origin/main` at
`b3a5bf1`. Three PRs were open at review time: #231 (protected editing chords;
A18's policy slice), #242 (storage failure reporting and retry; A13's retry slice
and A14's reporting slice) and #247 (single-domain evidence cue; N01). All three
merged; their slices are annotated in place below. New findings from the pass are
A84 and A85, plus A86 (implemented in #255) and additions to A83, C01 and S08.

Codex pass 2026-11-21: reviewed against `origin/main` at `e90efc3`. Four small
fixes from this pass were carried by PRs #233 (range citations, A62), #234
(image-retry state, S33), #236 (negative attachment size, A80) and #240 (notice
tones, R03). #234 and #240 merged; #233 closed without merging and its work
landed in #245, and #236 in #235. Their implemented slices are annotated in place
and are not repeated here. New findings C01–C07 appear below, with C05 folded into
A22. Concurrent branches and other agents' PRs were not inspected during this
review.

Codex pass 2026-11-21 (little-platypus worktree): reviewed against `origin/main` at
`d4c9c1c`, which is the code `e90efc3` still carries. Four fixes from this pass
were carried by PRs #254 (delete a committed `.orig` test artifact), #255 (one
openable-URL predicate for every click path, and userinfo rejected at click time as
well as at harvest time), #256 (redact pasted text; the macOS slice of A63) and
#257 (end the recall walk when the recalled draft is edited; the recall slice of
A23). #255, #256 and #257 merged; #254 closed without merging and its work landed
in #199. Their implemented slices are annotated in place. New findings L01-L05 are
appended at the end. Concurrent branches and other agents' PRs were not inspected
during this review.

Codex pass 2026-11-21 (second): reviewed against `origin/main` at `9c3e3d7`. Three
fixes were carried by PRs #232 (declared page encodings, A81), #237 (assessment stage
timing, A82) and #248 (fence marker/length matching and the info string, A29).
All three merged; #237 landed the monotonic stage clock only, so V02's
fixture-clock testability criterion remains open. PRs #235 and #245 additionally
cover A80 and A62, which the pass above records as #236 and #233; #236 and #233
closed without merging and their work landed in #235 and #245. New findings
V01–V02 are appended at the end. Concurrent branches and other agents' PRs were not
inspected during this review.

Panel-UX pass 2026-11-21 (Devin): fourteen focused PRs were open: #204
(Reduce-Motion caret), #207 and #202 (submit-key hint; S07 implemented slice),
#211 (history delete confirmation; A28's confirmation slice), #215 (summon
promotes a Settings preview; the visible-panel half of S08), #216 (per-turn
askedAt timestamp), #217 (status menu names the running question), #218 (Latest
jump in finished threads), #222 (edit & re-ask), #223 (attachment preview
popover), #225 (history search-field focus on open; A28's focus slice), #226
(empty-state attachment hint), #227 (status-item elapsed time), #228 (first-frame
provider readiness). All but #204 and #207 merged; #204's work landed in #214 and
#207's in #202. Their implemented slices are omitted below.

Two further November 21 reviews used `d4c9c1c`. The first reconciled A09, A11a,
A12, A17, A18a, A23, A28, A64, A77e, R03, N01, N03, N06, N10 and N13.
It recorded #200 for source URL userinfo and #205 for panel-header hit targets
as open at review time; #200 merged and completed the userinfo-rejection item,
while #205 closed without merging and its work landed in #230. Verify the header
at the 360-point minimum width and largest text scale in a GUI session. Each
review examined its own PRs.

The second review followed the research evidence through export, history search
and the native panel. The implementation PRs cover
[transcript sources](https://github.com/L-K-M/Vervellum/pull/203),
[history scans](https://github.com/L-K-M/Vervellum/pull/213),
[Reduce Motion](https://github.com/L-K-M/Vervellum/pull/214),
[citation layout](https://github.com/L-K-M/Vervellum/pull/219) and
[deep-round evidence budgeting](https://github.com/L-K-M/Vervellum/pull/221).
#203 and #214 merged; #213, #219 and #221 closed without merging and their useful
parts landed in #198, #220 and #209. A18a is covered by staged credential edits
and cleanup-failure reporting. Keycap now owns Escape in the recorder, which
retires A75c.

The new checks used main at `d4c9c1c`, the repository screenshot, the macOS views and the shared runner, store and tests. A rendered 360-point fixture at 140% text confirmed that 24 citation chips lost their numbers and displaced the heading. The wrapping patch displayed every number across five lines.

The following slices have implementation PRs. [History search evaluation
(#201)](https://github.com/L-K-M/Vervellum/pull/201) closed without merging and
its task landed in #198; [composer shortcut hints
(#202)](https://github.com/L-K-M/Vervellum/pull/202), [source publication
metadata limits (#206)](https://github.com/L-K-M/Vervellum/pull/206), [model
discovery credential ownership (#210)](https://github.com/L-K-M/Vervellum/pull/210),
[wrapping finding citations (#220)](https://github.com/L-K-M/Vervellum/pull/220)
and [stable source details (#224)](https://github.com/L-K-M/Vervellum/pull/224)
merged.

The November 4 review was based on `1924f01` and covered changes through #191.
It verified Sol3 heads independently, excluded uninspected parallel work and
flagged #138's proposed code-URL exemption as incompatible with the citation
contract. Earlier context remains in [PR-REVIEW.md](PR-REVIEW.md),
[fable.md](fable.md) and the
[historical analysis](https://github.com/L-K-M/Vervellum/blob/0311b35/ANALYSIS.md).

The nine earlier Sol2 patches passed together: 903 macOS tests with Xcode 26.0.1 on
macOS 15 Intel; the 839-case Linux suite with the display-dependent GTK test
skipped; a release build; eleven loopback provider fixtures; three dependency
discovery tests. Local Xvfb could not initialize XKB. Real VoiceOver, Wayland,
macOS 26 glass/placement and frame-time QA remain unverified.

Answers must not write URLs, bare domains or Markdown links, including in code.
Keep numeric-only citations, sourced evidential verdicts, explicit uncertainty,
answer-before-assessment ordering and visible context trimming. Core stays
Foundation/Dispatch-only without main-actor hops. Keep credentials in the existing
secret stores, foreign errors sanitized, and provider redirects refused.
Decode persisted additions tolerantly and test old archives and lossless round
trips. Fix bugs test-first; profile performance claims before redesigning.

The earlier review treated literal setext headings and paced, non-per-token saves
as deliberate contracts, not defects. Do not change those without an explicit
design decision and the ambiguous table-delimiter regression tests.

Historical scores are mean · user/engineer/designer · effort, not new measurements.
S means local work, M several components, L design work. Estimates are rough.

The 21 November panel and research review produced PRs #198 (history search), #199
(test backup), #208 (draft labels), #209 (regather evidence), and #212 (citation
wrapping). #198, #199, #208 and #209 merged; #212 closed without merging and its
work landed in #220. Their implemented slices are omitted below.

## Important

### A09 · Describe only the searches that actually ran

Bugs — important

Completed-count ticks, `failedQueries`/`searchFailures` state and an elapsed clock
exist, but per-query outcome is not persisted or shown in detail, and `searches_run`
in the answer context still lists every planned query including failed ones; the
model is told searches ran that did not.

Suggested fix: persist per-query pending/running/succeeded/failed state with safe
(errors-sanitized) messages, per-query elapsed time and contribution; show labeled
success/failure glyphs beside planned queries in the trail; summarize partial
failure as "2/4 succeeded" with an incomplete-evidence notice; pass only successful
searches to the model as run.

Accept: cancellation and archive-migration tests; preserve the current tested
concurrent fan-out and deterministic source numbering. No failed search is described
as successful. Publish stable intermediate evidence and show a compact
Plan → Search → Answer → Assess timeline.

Historical progress options: 8.3 · 9/7/9 · M; live query counts 8.0 · 8/8/8 · S; stage timeline 5.7 · 5/5/7 · S.

Earlier effort: M.

Exercise both the initial answer payload and the post-assessment regather payload. Track each planned query through all attempted engines. A successful empty response and a query that failed on every engine need distinct outcomes. Cover a query that succeeds on one engine and fails on another before choosing the persisted representation.

Earlier effort: M.

### A11a · Keep neighboring search snippets separate

Bugs — important

EvidenceExtractor can assign overlapping context to adjacent prose result links, making one result appear to support another.

Suggested fix: Partition dense prose into non-overlapping result items; keep each snippet with its own URL.

The partition is still closed at both ends. For link lines at 0 and 2, both results
include line 1: the earlier item ends at `linkLines[position + 1] - 1` and the later
one starts at `linkLines[position - 1] + 1`, which are the same line. Assign the line
between two links to one of them (starting each item at its own link line is the
simplest form) and pin it with the no-blank-line fixture.

Accept: Results without blank lines, multiple links, distinct pages and permissive extraction must not fabricate source context.

Where: Sources/VervellumKit/Core/Research/EvidenceExtractor.swift, hits(inParagraph:). Earlier effort: M.

### A12 · Protect unknown history values and explain read-only mode

Bugs — important

Future-version primary and backup guards exist. Unknown Verdict or ResearchStage values within the same version still need loss-preserving handling. History does not visibly explain that a newer archive is read-only.

Suggested fix: Preserve unknown values or refuse writes with a sanitized explanation. Show ThreadStore.isReadOnly in History; do not imply changes will persist.

Accept: Unknown same-version enums cannot silently destroy data. Keep future-version protection with an older backup or history disabled. TurnNotice.unknown is already supported and must not become a decoding failure.

Where: Sources/VervellumKit/Core/Store/ThreadArchive.swift; Vervellum/Views/HistoryView.swift. Earlier effort: M.

### A13 · Finish truthful erasure

Bugs — important

`eraseFailure` is recorded and shown, tombstones prevent resurrection, launch-time
erase runs when history is off, and deleting a thread discards its session.

#242 merged the retry clause: the Settings warning carries a **Try Again** button
that re-runs the erase (and any failed write) with sanitized, application-authored
errors, finishes a failed erase on retry, and saves threads started during that
failure. Remaining: Linux open-session behavior after `deleteAll` still needs an
integration test and an explicit stored-history-versus-active-session retention
policy.

Suggested fix: make the open-thread behavior after `deleteAll` match that explicit
retention policy, including late callbacks.

Accept: denied deletion, queued writes, completion after Delete All, and relaunch
with history disabled all end with primary and backup gone or a visible error saying
they are not; a deleted thread never silently resurrects on either platform.

Earlier effort: M.

### A14 · Surface backup failures and verify concurrent archive operations

Bugs — important

Validated backup rotation exists; the private-directory fence landed in #125.
#242 merged and reports backup removal/copy and 0600-permission failures in
application-authored terms, rotates through a staging copy so a failed copy
preserves the previous `.bak`, keeps a failed write's snapshot pending for a real
retry, and adds a Settings retry action. Remaining: concurrent erase/flush
behavior needs regression proof.

The rotation is remove-then-move, not `replaceItemAt`: a crash in that window
leaves the staging copy but no `.bak`, and the next launch does not finish the
rotation. `replaceItemAt` would close the window but cannot be overridden in the
shared Linux test target (corelibs has no `AutoreleasingUnsafeMutablePointer`),
so the atomic swap was reverted for portability. A future cross-platform test
seam for the rotation would allow it.

Suggested fix: test failure during recovery, backup rotation and concurrent
erase/flush before changing synchronization.

Accept: Recovery followed by a failed write must preserve a usable backup. Read-only archives remain untouched. Keep permission-before-content proof. Current writes use queued immutable snapshots; do not reintroduce the obsolete claim that writeNow reads mutable isHistoryEnabled.

Where: Sources/VervellumKit/Core/Store/ThreadArchive.swift:303–337. Earlier effort: M.

Exercise recovery with attachments. ThreadArchive rotates the previous JSON into its backup, while ThreadStore and LinuxEnvironment collect old blobs using the live library. Age a fixture attachment past the collection grace period, prune its thread, flush, damage the primary, and reopen from backup. Decide whether prune promises a recoverable attachment or an explicit missing-file state. Test user-requested deletion and Erase All separately before extending retention.

### A17 · Make credential acquisition nonblocking and erasure truthful

Performance problems, stuttering, and jank — important

Desktop subprocesses now have time bounds, but each synchronous lookup can still stall GTK. Locked-keyring UX, failed keyring deletion and actual read-backend reporting remain unresolved.

Suggested fix: Acquire credentials asynchronously through the secret service while retaining process bounds. Report deletion failures and read-only environment overrides. Record which backend answered each account; document the existing JSON file backend and which entry points write it.

Accept: Hung/missing/failing secret-tool, locked keyrings, environment overrides and deletion tests must leave GTK responsive. Keys stay off argv and out of errors/logs. Do not remove an existing file tier without a compatibility decision for its users.

Where: Sources/VervellumKit/Linux/LinuxSecretStore.swift; LinuxPanel.swift. Earlier effort: M.

Step-5-3 update: #299 removes the avoidable empty-state readiness probe from every
summon by retaining cached markup. Asking a question still performs synchronous
readiness checks, so the responsive-GTK acceptance test above remains necessary.

### A18 · Protect editing shortcuts from global registration

General issues — important

Keycap rejects Shift-only bindings and several system-owned shortcuts. The
editing-chord and Option-only policy now lives in Vervellum's `HotkeyBinding`
rather than waiting for a Keycap release.

#231 merged and implements the policy in `HotkeyBinding` rather than waiting for
a Keycap release: standard editing chords (Command/Shift-Command on A/C/V/X/Z)
and otherwise unregistrable bindings are refused at the registration boundary,
with tests for stored bindings and the modifier combinations that stay allowed.
By the owner's decision Option-only shortcuts stay valid (Option-Space included),
so Option/Option-Shift on a non-function key is not refused. The recorder itself
is still Keycap's and accepts a protected combo; the Shortcuts pane's warning
names the reason, which is the honest half-measure until Keycap grows a
validation hook.

Suggested fix: keep the protected-chord rule and the owner's Option-only allowance
documented, and test recorder, stored preferences, duplicate handling, and Carbon
registration together.

### A22 · Absolute provider deadlines and the fixture matrix

Performance problems, stuttering, and jank — important

Non-streaming calls carry a 600 s `timeoutInterval` (deliberately generous: a
non-streaming call is silent until the model finishes, and a local model on a large
evidence block legitimately takes minutes), body reads have a wall-clock check, and
#131 gives credential-free page fetches a true short deadline across redirects. The
remainder is provider-side: streaming exchanges have no exchange-wide absolute
deadline through the response head; the ten-minute check runs only on arriving
chunks and starts after the head, so a stalled or trickling provider exchange can
hold a call far longer than intended. Cheap SearXNG JSON requests now use the
existing cheap-request budget (#270). The deadline fixture matrix is still open.

Suggested fix: enforce an independent monotonic per-exchange deadline for provider
JSON and streaming calls that cancels the URL task, running from request start
through the response head and body, while preserving the legitimate
slow-local-model behavior the 600 s interval protects.

The SearXNG half is implemented in #270 (`vibe-0jlhruyq/searxng-cheap-budget`),
which merged: `SearXNGClient.search` uses `sendCheapJSON` with a 30 s budget on
both clocks, pinned by a `SearXNGClientTests` case.

Accept: no headers, idle body, trickle-versus-keepalive, cancellation before
registration, early matching MCP response, refused redirects, and producer-cap
fixtures; inject clocks/transport at the service boundary or use loopback fixtures,
never live providers.

Cheap-call location: Sources/VervellumKit/Core/Research/SearXNGClient.swift:123–128. Cheap-budget effort: 2 hours (S31).

Earlier effort: M.

C05 adds the buffered JSON path to this fixture. In `HTTPTransport.swift`, `fetch` races the open-and-collect pair against a timer, while `sendJSON` awaits the head before starting its body clock. MCP and cheap JSON use that path. Cover a delayed head within a longer idle allowance (120 seconds in the original example), a slow body and cancellation. Preserve the existing credential-free fetch behavior.

### A23 · Preserve edited drafts during recall and suggestions

Bugs — important

Clicking a follow-up replaces a nonempty draft, while programmatic
NSTextView.string assignment does not provide the undo the comment promises.

Suggested fix: Make suggestion replacement reversible or explicitly confirm it,
and use undo-cooperative shouldChangeText/didChangeText updates.

#257 merged the recall slice: the walk records the text it put on screen and a
draft that no longer equals it ends the walk, so an edited recalled question is
not replaced by the next arrow press. The suggestion-replacement and undo halves
remain.

Accept: Cover multiline drafts, edited recalled text, suggestions during runs, undo, keypad/modified Return and CJK composition. Verify hasMarkedText routing before consuming composition-confirming Return. No unintended send or draft/attachment loss.

Where: Vervellum/Views/PanelRootView.swift:1108–1129,1370–1397; ComposerView.swift:133. Earlier effort: M.

Linux extension to A23 (source inspection, e38090a). LinuxPanel.askFollowup
overwrites typed text and tells attachment users Return sends even when
submitOnReturn is off. Prototype Insert and Dismiss beside the suggestion
when a draft exists. Preserve text and files until explicit insertion, then
restore composer focus. Test multiline drafts, both Return settings and
keyboard activation during a run.

### A28 · History keyboard model beyond the Delete control

Usability: speed, convenience, clarity — important

History rows now have separate Open and Delete buttons. Verify their spoken order
and labels. Move focus to the search field on entry and back to the composer on
exit. Add arrow-key navigation, Return to open and keyboard deletion with undo or
confirmation.

Suggested fix: add an undo/confirmation step to history deletion (coordinate with
archive coordination from A13/A15-era work already shipped); manage focus on
History open/close; implement list-key handling in `HistoryView` with ↑/↓/Return
and keyboard Delete.

Accept: VoiceOver/Orca reading order, focus, source actions, errors, and no-results
states; keyboard deletion without hover and with undo; controls reachable at larger
text scale.

Linux pass 2027-01-02: #294 replaces the bare one-click GTK delete with a native
confirmation naming the thread and stating when deletion stops active research;
Cancel is the default and the icon button has a thread-specific accessible
label. Verify the dialog with keyboard and the GTK accessibility backend. #296
keeps queued-question rows alive when membership changes and moves focus to the
next Remove button, then the previous one, or the composer. Verify first,
middle, last and only-item removal while a detached run streams.

Step-5-2's independent #287 is an alternate implementation of the same deletion
confirmation. It remains open and was not compared with #294's code; choose one
approach rather than merging both without a behavior and accessibility review.

Historical navigation score: 8.0 · 8/8/8 · M.

Earlier effort: M.

Escape refinement: while the history query is nonempty, first clear it; only the next Escape closes History. The panel monitor currently intercepts Escape before the responder chain, and backOut cannot see the view-local query. Locations: PanelController.swift:312–324; PanelRootView.swift:1043–1075.

Step-5-3 Linux update: #303 adds a native modal confirmation to the GTK history row,
with Cancel as the default, the thread title and turn/attachment scope in the message,
and an accessible `Delete thread <title>` label. Orca reading order, focus restoration,
large-text layout and the confirm/cancel paths still need a Linux desktop check.

Linux pass 2027-01-02: #322 adds a local window-level Escape route (leave History
first, otherwise hide) and a capture-phase Ctrl-W route matched through GDK, while
the composer keeps its clear-then-close order. #314 gives History, queue and
attachment removal controls target-specific accessible names and tooltips and
disables Try again during an active run. Reconcile these with #287/#294/#296/#303
before merging overlapping controls, and verify the final labels and focus order
with Orca.

### A35 · Close the page-reader DNS boundary

Bugs — important

Literal private addresses are checked, but a public-looking hostname can resolve into private space. SECURITY.md already records this limitation; bounded page fetching alone does not satisfy the earlier hostile/private-destination acceptance requirement.

Suggested fix: Design a credential-free connection policy that validates resolved destinations and pins the validated address while preserving Host and TLS identity. Revalidate every redirect; a one-time lookup followed by an unpinned URLSession request does not prevent rebinding.

Accept: Preserve the explicit-user-pasted-private-URL policy, byte/time/MIME limits, no script execution and the untrusted-evidence boundary. No broader SSRF guarantee before those tests exist.

Where: Sources/VervellumKit/Core/Research/PageReader.swift; SECURITY.md:98–104. Earlier effort: L.

### A38 · Authenticate distribution and bound update downloads

General issues — important

Releases use ad-hoc signing. Updraft checks GitHub redirect hosts, the completed file's size and an API-supplied SHA-256 digest when available. Its default session has idle and resource timeouts. A transfer can still exceed its expected size before the file is checked. Developer ID signing requires maintainer-owned credentials.

Suggested fix: adopt Developer ID and notarization, verify signature/Team ID before offering an update, and enforce a byte cap during download in Updraft. Preserve its credential-free redirect checks and timeouts.

Accept: never present an unauthenticated artifact as verified. Keep unsigned-release and reset-Accessibility-grant limitations explicit. A future apt channel needs signed repository metadata. Denied-Keychain diagnosis is S23.

Where: release workflows, the pinned Updraft package and Vervellum/App/AppDelegate.swift. Earlier effort: L.

### A63 · Redact pasted text

Bugs — important

On macOS, ⌘V now goes through `SecretRedactor` under the existing preference
(#256); the Linux Ctrl-V path still sends paste straight to the composer, and a
`.env` line pasted in a hurry is exactly the case `SecretRedactor` exists for.

Suggested fix: route the Linux paste through the same redaction and the same
banner as the selection path, building on A07 (redact before truncation, before
display); keep plain prose untouched.

#256 merged and carries the macOS slice: `ComposerView.route` sends a text paste
through `SecretRedactor` under the existing preference, inserts the redacted text
undoably and raises the same banner; it also corrected README, SECURITY and
PRIVACY. The Linux Ctrl-V slice remains; it needs a GTK clipboard-text read, which
the shim does not expose yet.

Accept: a pasted key is replaced and the banner names the count; redaction is
visible before Return, never applied silently on send; no false positives beyond
`SecretRedactor`'s documented conservative bias.

Redactor slice implemented in #241 (Mistral Vibe pass, merged): the URL-userinfo
pattern is now case-insensitive, so `HTTPS://user:pass@host` is redacted too.

Earlier effort: S.

### A77 · Return activation after alerts

Bugs — important

Update and Accessibility alerts activate the agent and do not reliably hand activation back. The update alert defaults to Download.

Suggested fix: Keep background update discovery nonmodal; use modal interaction only for explicit Check now and yield activation afterward.

Accept: An alert must never leave Vervellum frontmost without a window.

Where: Vervellum/Updates/UpdateChecker.swift; Vervellum/App/AppDelegate.swift. Earlier effort: M.

### A77b · Refresh the remembered foreground application

Bugs — important

The restore target is captured only on the first show. Clicking through another app while the panel stays open leaves it stale.

Suggested fix: Refresh the target when the panel yields key status to another application.

Accept: Escape returns focus to the app actually left, without unrelated activation changes.

Where: Vervellum/Panel/PanelController.swift:104–109,338–360. Earlier effort: S.

### A77e · Keep selection lookup off the summon path

Performance problems, stuttering, and jank — important

AX selection reads can block the main thread through multiple messaging timeouts before the panel appears.

Suggested fix: Set a short AX messaging timeout, show the panel first and deliver the selection later through the existing platform callback.

Accept: A hung foreground app delays the selection, not panel interaction. Preserve opt-in capture, redaction-before-display and no automatic submission.

Where: Vervellum/Selection/SelectedTextReader.swift; Vervellum/App/AppDelegate.swift. Earlier effort: M.

## Nice-to-have

### A06 · Reserve model output in stage budgets

Bugs — nice-to-have

Input budgeting now charges attachments and rejects an impossible combined answer
context before planning, but stage prompt assembly can still consume the model's
whole context allowance without reserving measured space for the generation itself.
A provider may therefore truncate or reject an otherwise valid planning, answering,
assessment, or revision request.

Suggested fix: define a measured output reserve for each generation stage, subtract
it from the stage's available input budget in `ResearchContext`, and cover exact
boundaries, Unicode, long history, and zero-history cases without silently cropping
current input.

### A07 · Carry capture redaction and truncation metadata

Bugs — nice-to-have

`SelectedTextReader.trim` reduces selection capture to a bare `String`, so the
composer cannot distinguish ordinary input from an Accessibility value that was
length-capped or changed by `SecretRedactor`, and redaction still sees only the
already-trimmed text. The user therefore cannot tell which safety transformation
occurred, while future redaction rules must reason about shortened input.

Suggested fix: return a capture result that carries truncation and redaction
metadata, redact the bounded captured value before display truncation, and show a
concise composer notice without changing the opt-in, never-auto-submit, never-log
behavior.

### A10 · Provider and MCP capability remainder

General issues — nice-to-have

Known-operation MCP tool resolution, schema-backed SearXNG/Kagi and the remembered
optional-parameter retry exist. Remaining: bounded `tools/list` pagination
(`nextCursor`); argument validation checks names only; type and enum checking
against the advertised schema is still missing; explicit user-selected/recognized operation support; never infer safe operations
from descriptions or a query-shaped schema. Provider presets belong to A34,
search-count settings to A33, image fallback to S33.

Suggested fix: paginate tool discovery with a bound; validate argument types/enums
against the fetched schema in `SearchBackend.validate`; require explicit operation selection before supporting an unknown MCP tool.

Accept: real-shaped fixtures for tool pages, schema, types/enums, temperature and
vision capabilities without live keys; product claims broaden only after support
exists.

Historical explicit-adapter score: 8.3 · 9/9/7 · S.

Earlier effort: M.

### A18b · Preserve unsaved provider-pane edits

Usability: speed, convenience, clarity — nice-to-have

ProvidersView.load runs on every onAppear and clears pending key entries, deletions and catalogues. Tab-switch loss remains a GUI hypothesis until reproduced.

Suggested fix: Load once per presentation, or preserve and explicitly resolve dirty edits before reloading.

Accept: Type an endpoint/key, switch panes and return; verify retention and cancellation without touching real secrets.

Where: Vervellum/Settings/ProvidersView.swift:204,536–549. Earlier effort: S.

### A18c · Reload Linux settings and expose persistence failures

General issues — nice-to-have

The settings store preserves sequential external edits, but cached reads do not live-reload. A damaged or unwritable settings file is reported only on stderr; unsaved in-session changes are not a successful disk save.

Suggested fix: Expose reload/validation and persistence-error state through the settings service, for example on window focus. Apply valid settings without requiring A30's form first; keep externally repaired JSON authoritative and preserve unreadable bytes.

Accept: Read-only files and external edits must not produce false saved-state claims. No second settings file. Environment-key overrides remain explicit.

Where: Sources/VervellumKit/Core/Platform/SettingsStore.swift; Sources/VervellumKit/Linux/LinuxEnvironment.swift:141. Earlier effort: M.

Step-5-3 update: #299 reloads valid JSON before a question, retry or follow-up,
invalidates the provider memo, applies the explicit history toggle, and preserves the
last valid snapshot after malformed edits. A hand-edited `keptThreads` limit deliberately
stays on the recoverable load-time path until restart, so reload cannot prune history.
It also stops clearing the empty-state markup on every summon, removing a redundant
synchronous keyring probe. Persistence failures are still only logged to stderr, and
`textScale` still requires a restart; those parts remain.

Linux pass 2027-01-02 (`e38090a`): #291 adds a persistent panel warning for
archive read-only, read, erase, save and backup failures with retry where it
can help. Keep warnings outside transcript/model history and verify recovery
with synthetic storage failures. #298 corrects `/settings` to say that edits
require quit and reopen; live reload remains this item's work. The settings
form is A30, and open #366 covers the first-run empty state.
GLM 5.4 Linux pass 2027-01-02: #362 (open) reloads the file before each question,
retry and follow-up, which makes the `/settings` notice true; reload on window
focus, the persistence-error state and `textScale` without a relaunch remain.

### A20 · Streaming render reuse remainder

Performance problems, stuttering, and jank — nice-to-have

Coalescing, Equatable turn views and SelectableText exist. The Linux renderer preserves
GTK widgets during answer-only growth; stage, source and notice changes still
rebuild the thread. Native MarkdownBody still parses the growing answer per
evaluation, and composer measurement repeats when its inputs have not changed.
`MarkdownBody` equality caching was attempted in #265
(`vibe-0jlhruyq/markdown-body-equatable`) and closed without landing: it measured
no gain (2 body evaluations in 11 updates with and without it), so `MarkdownBody`
is not Equatable and unchanged notice/draft blocks are still re-parsed at the
snapshot rate. This slice of A20 remains open.

Profile a stream containing tables, code and grouped citations with older turns visible. Record main-thread time and snapshot count. Preserve code masking when reusing completed blocks.

Suggested fix: Profile block-level parsing reuse, terminal GTK row identity and
measurement memoization. Measure queue depth before pre-enqueue coalescing, and
repeated Source.domain parsing before caching with correct URL invalidation.

Accept: 50-turn threads, variable-height AppKit rows, long pastes and bursty
streams retain responsive Stop, stable selection, exact final text and bounded
queues. Dispatch stays in front ends, never MainActor in Core.

Linux pass 2027-01-02: benchmark 1, 10, 50 and 200 turns at 140% text with long
answers, many sources and a constrained CPU before changing the renderer. The
answer-only fast path compares every earlier turn and reparses the complete
growing answer; every other snapshot change rebuilds all labels. Record
main-loop frame gaps, redraw counts and memory, not just wall-clock test time.
Also select text in an older answer and trigger a source landing or queued run:
full rebuilds currently destroy the selection and do not preserve an exact
non-bottom reading position. Any widget reuse must retain selection, expanded
drafts, focus and follow-at-bottom behavior.

Where: Vervellum/Views/ComposerView.swift:161–173; PanelRootView.swift:428;
Sources/VervellumKit/Linux/LinuxPanel.swift:547–561,628–630. GTK follow-up: 1 day
(S13); measurement: 2–3 hours (S14). Historical cache/tail-renderer options:
6.0 · 7/5/6 · S; 4.7 · 5/4/5 · M; GTK reuse 5.0 · 5/5/5 · M;
measurement 4.3 · 4/5/4 · S. Earlier effort: M.

Opus pass 2027-01-02 (#340): with one widget per block and only changed blocks touched,
streaming 200 paragraphs used 60 to 74% of a core instead of 111 to 121% (release build,
software rendering, two alternating runs each). Still open: every other kind of change
rebuilds the whole thread and drops a selection, and `render` compares all earlier turns,
page text included, at every snapshot. A revision counter on the session would replace
that comparison.

### A23a · Complete commands with Tab and broaden recall

Usability: speed, convenience, clarity — nice-to-have

Arrow completions exist. Tab acceptance and shell-style recall across saved threads remain proposed.

Suggested fix: Accept a visible slash completion on Tab. Offer newest-first, deduplicated cross-thread recall with the draft restored on exit; recall seeds, never sends.

Accept: Do not conflict with IME or A65's Tab-to-actions traversal. Preserve edited text and attachments.

Linux pass 2027-01-02: #327 adds a compact completion strip above the GTK
composer, driven by `ComposerCommand.completions`, `offeredRowIndex` and the
half-typed-command rule. Tab or submitting Return accepts the offered command;
complete commands and ordinary prose keep their previous behavior. Arrow cycling
through multiple matches and shell-style cross-thread recall remain open.

Historical completion score: 6.0 · 6/6/6 · S.

### A23b · Restore the draft and open thread after relaunch

Missing features — nice-to-have

A dismissal preserves the draft, but quit/crash/relaunch does not restore the draft and selected thread.

Suggested fix: Persist draft plus open-thread identity through existing preferences/archive metadata, with a clear history-off privacy policy.

Accept: Never resurrect deleted threads or silently send restored drafts. Preserve attachments only under their existing retention policy.

Historical score: 6.3 · 7/6/6 · S.

### A24 · Linux IME routing and a Stop shortcut

Usability: speed, convenience, clarity — nice-to-have

Return-never-cancels, stopped/retry feedback and preference-sensitive submit hints
exist. Clipboard, follow-up links and waiting questions are covered by #151–#153;
platform help by #143. Remaining: route IME confirmation before consuming Return
and provide a dedicated local Stop shortcut.

Suggested fix: Verify gtk_text_view_im_context_filter_keypress routing and add the
local shortcut without an in-process global grab. Keep help accurate.

Accept: Real GTK IME confirmation, Shift-Return, keypad Enter, drafts and live runs;
no unintended send, cancellation or unrelated editing-key interception. Quit is A76.

Earlier effort: M.

Opus pass 2027-01-02: #316 covers the IME routing. Reproduced without an IME through
GTK's Ctrl-Shift-U composition: Return sent the question and left the composed text
behind. A Linux input method test should use the same route. #320 binds Ctrl-. to Stop
while a run is active; GTK's text view uses it for the emoji picker otherwise.
GLM 5.4 Linux pass 2027-01-02: the local Stop shortcut is Ctrl+. in #370 (open),
with Ctrl+N, Ctrl+H and Ctrl+W; IME routing is still unverified.

Keep one Ctrl+. handler. Use #320’s running-state check and omit the competing
Stop accelerator from #370 if combining the two. A window action that consumes
the key before checking the run state can block the composer’s emoji picker.
With focus in the composer, verify that Ctrl+. opens the picker when idle and
cancels exactly once during a run. Repeat the Stop test from a focused button.
Check composition and update `/help` to match the chosen bindings.

### A25 · Expose each member of a grouped citation

A grouped citation such as `[2, 5]` exposes only the first source from the answer. Give each number an individually accessible action that resolves through the turn's own source list. Retain the summary/page-read caveat, title, date and domain. Show the external-open affordance on keyboard focus. Verify each source with keyboard and VoiceOver, check invalid numbers and ensure a single action opens only the chosen page.

The stable source-list details work is tracked in the November 21 implementation. Test both entry points at 140% with a long snippet and the panel against either screen edge. After dismissing Details, keyboard focus should return to its button. Earlier group-chip estimate B86, source-row estimate S19 (half a day), historical score 7.7 · 7/7/9 · S.

D09 proposed an inline first-click preview and a second click to open the page (half-day estimate). Compare the explicit Details and Open controls in #224 with that alternative on a narrow panel before changing primary-click behavior. Verify both actions from the keyboard alongside D01.

Compare SourcePreview at its fixed 300-point width with a screen-bounded width at 100% and 140% text, with long titles and dates in both appearances. Try a neutral document accent for page availability. Verify that a read page with a contradicted claim remains visually distinct from a supported verdict and that the full title remains inspectable.

### A26 · Verify the remaining narrow-panel layouts

[Claim card wrapping](https://github.com/L-K-M/Vervellum/pull/219) covers the
verdict and citation buttons. Check the remaining label combinations on short
displays at minimum width and 140% type, including long model, domain and date
strings, RTL and CJK text. Capture the failing layout before changing it. Every
essential label and action should stay readable and reachable. Historical B87/S20
estimate for evidence wrapping was half a day.

The November 21 reviews include a second implementation and a rendered 24-source fixture. The hosted #212 fixture verified wrapping at 360 points, 140% text and both layout directions. Check keyboard traversal across line breaks, separate VoiceOver actions, and scrolling the complete final line into view.

### A27 · Measured contrast and live accessibility observation

Aesthetics and theming — nice-to-have

Themeable palettes, semantic text colors and some Reduce Motion routes exist. Remaining: current presets need fresh contrast measurements. Earlier estimates were about
2:1 for compounded tertiary text and 2.3:1 for #FF8A4C on a light ground, not fresh
measurements of every current theme. Verdict-colored sentences also need checking. Pango's fixed secondary #7a7a7a
(PangoMarkup.swift:25) may miss contrast on dark Adwaita; this is unmeasured.
Evaluate theme-derived foreground alpha, not another fixed compromise.

Linux pass 2027-01-02: measure every Pango verdict/warning color and the
secondary text compounded by `.status { opacity: 0.7; }` or `alpha="60%"`
against actual Adwaita light, dark and high-contrast surfaces. Body and
essential secondary text need 4.5:1; large text and essential boundaries need
3:1. Keep glyphs and words as noncolor cues.

Verify an opaque Reduce Transparency fallback, not merely the absence of Liquid
Glass, and observe transparency changes live. [Panel Reduce Motion changes](https://github.com/L-K-M/Vervellum/pull/214)
cover the writing caret, source hover and Latest overlay. Verify the live setting
with a running answer and VoiceOver.

Suggested fix: measure presets in light/dark/high-contrast and correct failures
with semantic or scheme-aware colors; observe accessibility changes live and check each preset against rendered content.

Accept: measured contrast over bright/dark content and Adwaita themes in both
appearance schemes; live Reduce Transparency/Reduce Motion switches; meaning stays
readable without color; GUI QA before claiming any aesthetic improvement.

Where: Vervellum/Views/PanelTheme.swift:171–174; TurnView.swift:228–241,264,341; PanelRootView.swift:300,334. Effort: contrast 1 day (S24), motion half a day (S25). Historical contrast: 8.3 · 8/8/9 · S; motion: 8.0 · 7/9/8 · S; scheme tuning: 6.7 · 6/6/8 · S.

A November 21 hosted FindingsView sample at 360 points and 140% text gave a
maximum glyph-to-background contrast of 3.83:1 for the small “CLAIMS” heading,
6.88:1 for “MIXED”, 11.14:1 for the claim and 6.14:1 for its explanation.
These are sampled bitmap pixels converted to sRGB, including antialiasing, on one
opaque dark window background. Start with the heading when measuring the resolved
foreground and background colors across the actual panel presets.

Earlier palette notes: mixed about 2.1:1 and supported about 2.9:1 on light grounds; Linux used #c4630f, #217a4a and #9a6a10 as candidate light-safe hues. Also inspect dark card contrast, a light-mode scrim and an opaque reduced-transparency tint. These are historical estimates/design hypotheses, not fresh measurements.

Earlier effort: M.

For a repeatable contrast fixture, render the same completed turn over neutral light, neutral dark and high-chroma desktops at 360 points and 140% scale. Sample the composited domain label, verdict text and keyboard focus ring, including the Reduce Transparency rendering. Record wallpaper, theme and measurements before tuning the scrim.
GLM 5.4 Linux pass 2027-01-02: measured on GTK's Default theme (light ground
`#f6f5f4`, dark `#353535`): every verdict colour 1.95:1 to 3.00:1 on dark, accent
3.75:1 and secondary 3.94:1 on light. This baseline gives no light-theme
verdict range. Record each verdict in both themes when comparing the patches.
#356 (open) gives the GTK thread separate
light and dark sets that clear 4.5:1 and derives secondary text from the theme
foreground; #345 covers the same ground. Note that GTK 4.16+ ships no Adwaita theme
to a GTK-only app, so Default is what Fedora and openSUSE render.

### A29 · Match Markdown fences and complete code-block actions

Visual issues and layout problems — nice-to-have

Tables, ATX closing-sequence handling, literal citations in code and matched
fence markers/lengths exist (#248). Native code already scrolls horizontally;
Linux long-line handling and code-copy actions remain.

Suggested fix: Add code-copy actions and Linux long-line handling where absent,
preserving the native scroll view.

Accept: long lines render without breaking the native scroll view; copied code is
exact. Align render/parser and citation-code masks. No dependency or HTML
renderer. Pango nested emphasis is A29a; range citations are A62.

Earlier effort: M.

### A29a · Parse Pango bold-italic delimiter runs correctly

Bugs — nice-to-have

The Pango parser tries `**` before `*`, so `***bold italic***` can pair the wrong run, producing bold literal stars and a trailing asterisk. Native macOS inline Markdown is unaffected.

Step-5-2 implementation is open in #297. Linux CI confirmed the test-only
baseline produced `<b>*bold italic</b>*`; the fix considers `***` before `**`
and keeps incomplete runs literal. The Linux build, shared tests, provider
fixtures and GTK lifecycle job passed; Flatpak/RPM jobs and rendered GTK
inspection remain pending, so this item stays until the PR lands.

Suggested fix: Count delimiter runs or prefer the longest delimiter at a shared position. Verify other nested Linux emphasis, not merely emphasis across citations.

Accept: Keep untrusted text escaped and incomplete streaming constructs readable.

Where: Sources/VervellumKit/Linux/PangoMarkup.swift:252–290.

### A30 · Native Linux setup

Missing features — nice-to-have

Linux still needs a settings/setup window: presets, masked keys, explicit Save,
backend warnings, validation, optional connection checks with provider disclosure,
and a user-chosen summon accelerator through setup/CLI.

Suggested fix: Build over LinuxEnvironment, SettingsStore, SecretStore and
ThreadArchive. Reuse A17/A18; do not introduce another format or store.

Accept: Clean install without secret-tool, unavailable keyring, no search key,
/direct discovery and settings reload work. Backends identify themselves through
backendDescription. Preserve manually changed desktop bindings unless explicitly
replaced. Basic history is covered by #154; search is A30a and export A46.

Linux pass 2027-01-02: keep the form native and immediate-applying, with visible
labels, inline validation and no stored key displayed. Include endpoint, model,
search backend, readiness, key-storage tier, research level, history retention,
Return behavior, process trail and text scale. Until the form exists, the
unconfigured empty state should lead with the first blocking item and one Copy
setup command / Open settings file action instead of a paragraph about JSON and
`secret-tool`.

Historical Linux UI parity: 6.0 · 6/6/6 · M. Earlier effort: L.

Step-5-3 update: #299 removes the need to restart after provider or behavior edits, but
the JSON-only setup surface remains the largest first-run friction. A native GTK
preferences window should reuse the existing stores and keep keys out of JSON. The
window also needs a discoverable Quit command (A76).

Opus pass 2027-01-02: this stays the largest gap in first use. A first version can be
small: where the empty state says "Not configured yet", show a form with model endpoint,
model name, key and search key, and a Save button. Write through
`CorePreferences.persistProviderSettings` and `ProviderCredentialCommit`, name the
store with `secrets.backendDescription`, and put each problem from
`ProviderReadiness.problems` beside its field. `LinuxSecretStore` blocks for up to two
seconds per call, so save off the GTK main thread and return with `GTK.onMainLoop`.

### A30a · Search the Linux history list

Missing features — nice-to-have

The GTK panel can list, reopen and delete saved threads. Add a search field using the shared core matcher.

Suggested fix: Add GTK filtering over ThreadLibrary.search, preserving detached
session identity and the result completeness required by R06.

Accept: Empty, no-results, live/detached and read-only threads remain navigable.
No duplicate writers or second archive format; keep any README parity claims
scoped until this exists.

GTK History interaction checks for A30a (source inspection, e38090a).
LinuxPanel.render clears turnAnswerLabels in History, so streamed updates
miss the answer fast path and rebuild the list. Profile 2,000 synthetic
threads during a long answer. Count new widgets and measure frame times.
Retain unchanged rows by thread ID, preserving scroll and keyboard focus
while reflecting saves, deletions and final metadata.

The Escape hint appears in History but wireComposer observes keys on the
composer. Test after clicking History and tabbing to a row under Wayland,
including IME preedit. Try changing the existing History button to Back
while browsing. Verify return to the prior reading position and focus,
including at large text sizes in light, dark and high-contrast themes.

Linux pass 2027-01-02: do not rebuild every history row on each detached-run
snapshot. Diff by thread ID and update only changed metadata. Keep the query on
no results, offer Clear search, and show thread totals only when known. Shared
`ThreadLibrary.search` already covers questions, answers, limitations,
follow-ups, claims, reasoning and source titles/domains; reuse it rather than
adding a second matcher.

Linux pass 2027-01-02 (deepseek): #318 caches a History projection of thread
id, title, order, turn count and minute-relative age. Streaming answer growth no
longer clears and recreates every row; only entering History, a changed visible
projection or a minute boundary rebuilds them. Linux CI passed and the pure
projection tests pass. Profile 2,000 rows against a live run after merge and
preserve scroll/focus rather than treating the cache as full list virtualization.

Opus pass 2027-01-02: #331 adds the search field over `ThreadLibrary.search` and
rebuilds rows only when the list changes. Confirmed before the change: a 350 ms press on a
row during a streaming answer did nothing, because the row was replaced under it. Search
runs on the main thread after GTK's typing pause; measure it at 2,000 threads (R06).

### A31 · Retry only the failed claim check

Missing features — nice-to-have

The `assessmentUnavailable` failure path and deep auto-regather exist. Remaining:
an explicit "Retry claim check" action that retains the answer and evidence and
makes no search or answer calls; snapshot settings/model provenance and label stale
evidence; retry lineage so an old failed row does not keep offering duplicate
retries; distinguish a consumed retry from an intentional new research request; ⌘R
for the eligible failed turn, coordinated with the existing Ask Again action.

Suggested fix: a runner-level assessment-only retry entry point driven from the
failure card and turn row, with provenance and lineage recorded on the turn.

Accept: assessment retry makes no search/answer calls, never overwrites a newer
answer, and preserves failure context; old-row retry state stays correct after
append/reload.

Where: Sources/VervellumKit/Core/Research/ResearchSession.swift:190–231; Vervellum/Views/TurnView.swift:205–212. Effort: 1–2 days (S15).

Earlier effort: M.

### A32 · Evidence lens

Novel, delightful, or quirky ideas worth trying — nice-to-have

Click a claim to highlight its assessed sentence and sources; offer uncertain-only
filtering. Use structured sentence anchors, not fuzzy matching. Add the reverse
direction (S26): selecting a source reveals its citing sentences through a pure
index over existing numeric citations, without a model call or confidence score.
The distribution bar is A60b; counter-evidence follow-ups are A36d.

Suggested fix: Persist auditable sentence anchors at assessment time and build
the reverse citation index from validator output.

Accept: Contradictions stay visible; associations are auditable. Start from A25's
accessible source inspector.

Where: Sources/VervellumKit/Core/Research/CitationValidator.swift;
Vervellum/Views/SourcesView.swift. Reverse index: 1 day (S26). Historical
claim/prose linking: 6.7 · 7/4/9 · M. Earlier effort: M.

### A33 · Research depth remainder

Missing features — nice-to-have

Research/direct/deep/agent levels, search caps, the picker, cost lines and
level-honoring retry exist. Remaining: query inspection/editing for an opted-in
deep run; provider-reported usage; evaluate `stream_options: {include_usage:
true}` behind explicit provider capabilities (verify z.ai support; do not assume
every compatible gateway ignores unknown parameters); surfaced measured timings
beyond the trace; expose a bounded searches-per-question setting instead of only
the ResearchRunner.maxSearches constant.

Suggested fix: an editable plan step for deep runs gated on explicit opt-in;
usage-frame parsing behind a capability flag; timings summarized in the trail.

Accept: default asking stays one step; caps are enforced; extra calls require
explicit depth selection; unsupported/absent/malformed usage frames are tested and
missing counts are never estimated as measured; usage-only frames never alter
answer completion.

Historical presets/search-count option: 5.3 · 6/5/5 · M; usage meter: 5.0 · 6/4/5 · M.

Earlier effort: M.

### A34 · Provider presets and per-stage models

Missing features — nice-to-have

Model discovery via `/models`, the picker and the image capability flag exist.
Remaining: verified Ollama/llama.cpp compatibility, per-profile context/output
limits and temperature capabilities; endpoint presets for OpenAI, z.ai, OpenRouter,
Groq, Ollama, LM Studio and llama.cpp (plus bearer-auth gateways where tested);
separate planner and assessor models.

Suggested fix: preset list in ProviderSettings feeding the endpoint/model fields;
per-stage model selection plumbed through the runner's client construction.

Accept: local-only/direct versus remote research is unmistakable; local inference
never implies remote web-search privacy; reuses A10/A30 capability work.

Historical presets: 6.3 · 6/7/6 · S; per-stage model choice: 6.3 · 6/7/6 · S.

Earlier effort: M.

### A35a · Read a chosen page and recheck its evidence

Missing features — nice-to-have

Automatic bounded reading exists, but the earlier high-ranked idea also proposed a user-selected source fetch followed by re-assessment.

Suggested fix: Offer an explicit read/recheck action over the existing reader and assessment services, without arbitrary model-written browsing.

Accept: Disclose the extra calls. Preserve source numbering, snippet/page-text provenance, budgets and cancellation. A fetched page is marked read only if its text reached the model.

Historical score: 9.3 · 10/8/10 · L.

### A36 · Confirm successful Copy and offer copy formats

Novel, delightful, or quirky ideas worth trying — nice-to-have

Copy has no success feedback. Earlier ideas also requested answer-only, evidence-inclusive and paragraph-with-resolved-sources copies.

Suggested fix: Show a brief accessible Copied receipt only after successful pasteboard write; offer formats over TranscriptFormatter and explain an empty answer-only copy.

Accept: Keep failed/stopped state and app-owned source definitions in evidence-inclusive output.

Where: Vervellum/Views/TurnView.swift:191–200. Feedback effort: 1–2 hours (S28). Historical copy options: 6.3 · 7/6/6 · M; paragraph copy 6.0 · 6/5/7 · S.

Earlier effort: S–M.

### A36a · Pin a pocket finding

Novel, delightful, or quirky ideas worth trying — nice-to-have

A compact claim/source card could stay visible while the reader works elsewhere.

Suggested fix: Prototype a user-pinned card from existing turn data without another model call.

Accept: Keep the verdict, citation and limitations together; never imply a numerical confidence score.

Earlier effort: S–M.

### A36b · Export an evidence receipt

Novel, delightful, or quirky ideas worth trying — nice-to-have

A shareable receipt should preserve question, model, date, verdicts, limits and sources.

Suggested fix: Offer a receipt format over the same complete export machinery as A46.

Accept: Use existing turn data; retain incomplete/failure labels and unambiguous per-turn sources.

Earlier effort: S–M.

L04 adds a plain-text Copy Receipt action beside Copy. Use TranscriptFormatter and list the level, successful searches, pages actually seen by the model, evidence kept or dropped, assessment model and elapsed time wherever the turn records them. Omit unavailable fields in older archives. Keep the incomplete state explicit for a turn that stopped before assessment.

### A36c · Remember the last inspected source

Novel, delightful, or quirky ideas worth trying — nice-to-have

Readers lose their place when returning from a source inspection.

Suggested fix: Keep a session reading bookmark. Persist scroll offsets only after user evidence justifies that behavior, since reopened threads often target the newest answer.

Accept: Do not let streaming or layout changes override deliberate reading position.

Earlier effort: S–M.

Use the turn ID alongside the citation number for an explicit return to the originating claim. Check repeated source numbers across turns, a revised answer, thread deletion and Reduce Motion. Use only session state and avoid additional provider requests.

### A36d · Seed a counter-evidence follow-up

Novel, delightful, or quirky ideas worth trying — nice-to-have

A finding has no quick Ask about this claim, Challenge this or What would change
this answer seed.

Suggested fix: Seed a disconfirming question without auto-sending it or destroying an existing draft.

Accept: Reuse the claim and its originating turn's source context; never rebind old
citation numbers to a new evidence list. Add no model call until the user submits.

Where: Vervellum/Views/TurnView.swift:292–320; PanelRootView.swift:1108. Effort: half a day (S27).

### A36e · Notify quiet Linux completion

Novel, delightful, or quirky ideas worth trying — nice-to-have

A hidden Linux window has no optional completion signal. The macOS status glyph already exists.

Suggested fix: Offer a generic opt-in desktop completion notification, not an answer-text banner.

Accept: Never leak answer text on the lock screen or steal focus; do not duplicate the Mac signal.

Earlier effort: S–M.

### A36f · Show a restrained planning cue

Novel, delightful, or quirky ideas worth trying — nice-to-have

Planning may remain silent while a non-streaming model works.

Suggested fix: Try an optional indeterminate cue with a static Reduce Motion alternative.

Accept: Never invent an ETA or animate individual streamed blocks.

Earlier effort: S.

### A36g · Use the planner reading as a thread subtitle

Novel, delightful, or quirky ideas worth trying — nice-to-have

A completed first turn's existing reading can be more useful than a truncated question title.

Suggested fix: Reuse that text for a title/subtitle after the first turn, without another model call.

Accept: Preserve user-assigned titles and incomplete-state labels.

Historical score: 7.0 · 7/7/7 · S.

### A36h · Badge disputed findings

Novel, delightful, or quirky ideas worth trying — nice-to-have

A collapsed trail hides whether any finding is mixed or contradicted.

Suggested fix: Add a compact disagreement badge whose tooltip/accessibility label names the affected claim or count.

Accept: Use existing verdicts; do not portray all-supported findings as a truth seal.

Historical score: 6.3 · 6/6/7 · S.

### A36i · Style the summary-only caveat as an evidence cue

Novel, delightful, or quirky ideas worth trying — nice-to-have

The snippet-versus-page distinction could be easier to scan.

Suggested fix: Try a small magnifier chip while keeping the written summary/page-read caveat accessible and accurate.

Accept: Only text actually sent to the model earns page-read styling.

Earlier effort: S.

Step-5-3 update: #292 puts the existing `wasRead` distinction directly in every GTK
source row as `page read` or `search summary`, including hostless sources without a
dangling separator. The optional magnifier treatment and rendered theme/contrast checks
remain. `Source.wasRead` is backed by non-empty `fullText`, and the runner clears text
withheld from the model; do not relabel a fetched-but-unseen page as read.

Linux pass 2027-01-02: independent open #313 also adds `page read`/
`search summary` to each GTK source row and makes valid finding source numbers
open their own source URL while leaving invalid numbers literal. Reconcile it
with #292 so only one row format and citation behavior remains; retain the
default empty `sources` argument that keeps one-argument `findings` callers
source-compatible.

### A37 · Compare research across time

Novel, delightful, or quirky ideas worth trying — nice-to-have

The earlier backlog's comparison feature remains unimplemented. Start with manual research-again-and-compare, preserving old evidence, source additions/removals, changed verdicts, source churn and changed conclusions.

Suggested fix: Build an auditable ResearchDiff first. Consider scheduled watches only afterward, with explicit budgets, retention, provider disclosure and notification controls.

Accept: Never silently resend old threads or present a refreshed source list alone as a changed answer.

Earlier effort: L. Historical options: watch 5.3 · 5/5/6 · M; comparison strip 4.7 · 5/4/5 · M.

### A40 · Documentation and release-gate drift remainder

General issues — nice-to-have

Verified drift remains across documentation and release automation. `CICD.md` names
a nonexistent `glm-review.yml` trigger instead of the single
`zai-code-review.yml` review workflow, and describes three release assets although
releases publish four including Flatpak. The tag workflow runs shared tests but skips
the provider fixtures, GTK lifecycle check, and desktop validation used by ordinary
Linux CI; it installs `desktop-file-utils` without invoking it, while `linux.yml`
does not run for tags. README still hard-codes `0.1.0` outside the release marker
and leaves Linux scope ambiguous for search and Up/Down recall. `PRIVACY.md`
misstates the update User-Agent and omits Linux stderr logging. Remaining Markdown
emphasis claims, erase-backup fixture claims, and the ICON-CREDITS SF Symbol inventory
also need reconciliation against code.
Launch-with-history-off already covers backup creation and should not gain a
duplicate regression.

Suggested fix: update each document to the behavior that exists, share or reproduce
the complete Linux verification gate in the release workflow, validate every stated
test against a failure it can actually catch, and keep the published asset inventory
in step with release automation.

### A43 · Bounded transient retry remainder

General issues — nice-to-have

The multi-provider fallback chain with attribution and Stop respect exists.
Remaining: at most one bounded same-provider backoff retry for transient
planning/assessment failures (rate limits, dropped connections); streamed answers
stay fail-fast; blind replay duplicates prose and charges; injected-clock tests
for retryable-versus-permanent classification and attempt limits; cancellation
during backoff; an offline gate before spending a call; a 429 `Retry-After`
countdown instead of a bare "try again"; classify only sanitized status/transport
outcomes, never provider error text.

Suggested fix: a retry policy beside the fallback chain with an injected clock and
visible retry progress.

Accept: retry progress and any additional provider calls stay visible; no
automatic streamed-answer replay.

Historical network-state score: 5.7 · 6/5/6 · M.

Earlier effort: M.

### A44 · Machine-readable CLI output

Missing features — nice-to-have

Add `vervellum --json` with a versioned output contract: question, answer,
findings, sources, notices, completion/failure state, and partial output. Keep
progress on stderr and JSON alone on stdout (`StandardErrorLog` already anticipates
the split). Mirror the transcript's completion rules: a failed turn keeps its
partial text beside a failure state; a stopped one is marked stopped.

Suggested fix: a portable transcript encoder in Core shared by the CLI and the
transcript formatter.

Accept: success, direct, partial failure, cancellation, Unicode, and empty-result
fixtures parse as one document with a meaningful exit status; keys and foreign
errors are never serialized.

Historical score: 6.0 · 6/6/6 · S.

Earlier effort: M.

### A45 · Escape the revoked-selection-grant loop

Usability: speed, convenience, clarity — nice-to-have

The prompt explains the ad-hoc re-signing revoke. Remaining: a remembered "Open
without selection" fallback after grant loss or denial, until the user chooses
selection again; never re-prompt on every summon and never silently request
Accessibility. A38 is the signing fix, not an excuse to trap the user in alerts.

Suggested fix: a preference-backed fallback mode offered from the existing alert,
keeping the summon path itself permission-free.

Accept: revoked/denied/restored grants, subsequent summons, and preference resets
are predictable; no captured text is sent or retained by the fallback.

Earlier effort: S.

### A46 · Export a whole research thread

Missing features — nice-to-have

Whole-thread Markdown export through ⌘S and `NSSavePanel` (activate the agent
before showing the save panel; restore focus afterward), plus Linux UI/CLI exposure
(S17; multi-turn researchers can copy turns but cannot save a coherent thread).
Export questions, evidence, findings, limitations and per-turn completion state;
numbered sources must stay unambiguous across turns, with `[n]: url` reference
definitions written by Vervellum from the list it owns. Copy-one-citation,
copy-a-code-block and ⌘⇧C for the last answer ride the same formatter.

Suggested fix: a thread-level pass over `TranscriptFormatter` with per-turn source
numbering, exposed through a save panel and the Linux CLI.

Accept: multi-turn source-number collisions, failures with partial prose,
non-ASCII paths, cancellation, denied writes, and history disabled; export only on
explicit request; existing archive and secret-store boundaries untouched.

Linux pass 2027-01-02: add a per-turn overflow with Copy answer, Copy sources
and Export Markdown before whole-thread export. Reuse `TranscriptFormatter`
so citations, findings, limitations and sources stay intact. Report clipboard
failure instead of showing a false "Copied" notice.

Where: Sources/VervellumKit/Core/Text/TranscriptFormatter.swift; Vervellum/Views/TurnView.swift:189–200. Effort: 1 day (S17). Historical export: 7.7 · 7/7/9 · S; last-answer copy: 4.7 · 5/4/5 · S.

Earlier effort: M.

### A47 · `/digest` brief from unsettled claims

Missing features — nice-to-have

Produce a brief from the current thread's unsettled claims without new searches.
Label it "No fresh search"; a thread summary, not a new evidence check. Preserve
uncertainty and per-turn provenance; old citation numbers must never bind to a
different turn's sources.

Suggested fix: a shared command dispatching to the existing context assembly and a
summarizing model call over the current thread only.

Accept: no-search execution; empty and no-unsettled-claim threads; context
trimming; source-number collisions; cancellation; the summarizing call is
disclosed; other threads are never re-sent and A06's budgets are not bypassed.

Earlier effort: M.

### A48 · Reasoning-stage progress

Missing features — nice-to-have

`delta.reasoning_content` can precede `delta.content` for tens of seconds (GLM-5,
DeepSeek-R1, o-series through gateways) and is currently unhandled; the trail
shows dead air. Count it as progress with a phase/activity indicator; optionally
offer collapsed provider-supplied reasoning intended for display. Never confuse
reasoning with the final answer or treat it as retrieved evidence.

Suggested fix: parse reasoning deltas in `ChatCompletionsClient.streamText` behind
the existing progress plumbing, without altering content parsing or empty-answer
detection.

Accept: reasoning-only prefixes, mixed deltas, normal models, cancellation, and
non-streaming replies with both reasoning and content; new persisted progress or
reasoning fields decode tolerantly so older archives load; fixtures first, then a
live compatible model before shipping optional display.

Earlier effort: M.

### A49 · Pin the Linux CI image as documented

General issues — nice-to-have

`linux.yml`'s comment claims a digest pin, but the job uses the mutable
`swift:6.1-noble` (S11). Pin an explicit tested digest and document the refresh
cadence, or remove the claim.

Suggested fix: pin the image by digest; record the refresh policy beside it.

Accept: workflow metadata agrees with the actual image reference; deliberate
refreshes run build/tests/package/install checks before adoption; pins receive
security updates rather than becoming stale snapshots; Swift language-mode parity
across platforms is preserved.

Where: .github/workflows/linux.yml:28–32. Effort: 1–2 hours (S11).

Earlier effort: S.

### A50 · Rename threads and delete individual turns

Missing features — nice-to-have

Stable user titles instead of truncated first questions; remove a wrong turn
without deleting the whole thread; undo/confirmation; coordinate active-turn
cancellation, queued snapshots, read-only archives and history-off behavior.

Suggested fix: `ResearchThread`/`ThreadLibrary` operations with tolerant optional
title decoding, exposed in both UIs.

Accept: rename/reload, empty or Unicode titles, deleting first/middle/active
turns, undo, and denied writes; retained turns keep their own citation/source
associations.

Historical pin/rename option: 5.0 · 5/5/5 · M.

Earlier effort: M.

### A51 · Safe external ask entry point

Missing features — nice-to-have

Support `vervellum://ask?q=…` from Shortcuts, Alfred or bookmarklets. Incoming URLs
are untrusted input: bound and validate decoding, redact captured content, and seed
an inspectable composer rather than silently sending to a provider. Do not accept
arbitrary commands, provider reconfiguration, credentials, or raw shell execution.

Suggested fix: URL registration routing into the existing seed-the-composer path
behind the same redaction/metadata rules as selection.

Accept: encoded Unicode, malformed/oversized URLs, repeated activation, and drafts
in progress; the incoming query is never logged; summon/focus behavior preserved;
any auto-submit automation needs a separate explicit consent design.

Historical Services/URL entry option: 5.7 · 6/5/6 · M. A Linux ask GApplication action was also proposed.

Earlier effort: M.

### A52 · `/clip` redacted clipboard capture

Missing features — nice-to-have

Read the clipboard only on the explicit command; seed the composer through the same
redaction/metadata path as selection (builds on A07: redact before truncation and
before display); preserve the existing draft or make replacement reversible without
putting unredacted captured text into undo history.

Suggested fix: a platform clipboard abstraction behind the command dispatch,
feeding the shared capture/redaction path.

Accept: secrets/PEMs, oversized or non-text clipboard contents, active runs, undo,
and visible truncation/redaction notices; never auto-send, poll the clipboard, log
captured text, or replace the user's clipboard contents.

Historical score: 7.7 · 8/9/6 · S.

Earlier effort: M.

### A53 · Recent threads in the status menu

Usability: speed, convenience, clarity — nice-to-have

Expose a bounded list of recent titles (five was the earlier proposal) with reopen actions, coordinated with the
status glyph, renamed titles and active research. Makes history reachable from the
app's persistent surface.

Suggested fix: a status-menu section over the existing thread store.

Accept: empty/disabled history, deleted/renamed threads, keyboard menu navigation,
and a run in progress; reopening never discards a draft or silently interrupts
research; archive access stays behind the store.

Earlier effort: S.

### A54 · Failure card with the right next action

Usability: speed, convenience, clarity — nice-to-have

The failure card still offers only "Try again", which re-runs the identical
pipeline. Put "Answer without search" and "Open Settings…" on the card, driven by a
small `failureKind` enum on the turn (`search`, `model`, `configuration`, `other`)
rather than by parsing the message; give the Linux card the same actions where the
platform has the feature.

Suggested fix: classify failures at the runner boundary and drive card actions from
the enum.

Accept: each failure class shows the matching action; Try again still re-asks in
the original mode.

Historical score: 7.0 · 7/7/7 · S.

Earlier effort: S.

### A55 · Full test-connection check

Missing features — nice-to-have

"List this provider's models" gives one cheap sanitized call (S16 is the broader
ask). Remaining: pair it with the MCP handshake check so quota-versus-bad-key
errors are distinguishable; cancellable semantics with the button disabled while a
test runs; point the empty state at the check; disclose exactly what leaves the
machine.

Suggested fix: a Settings-side orchestrator running the same two cheap calls the
runner starts with, reporting Vervellum-authored sentences.

Accept: wrong path, wrong model, bad key, quota error and success each produce a
distinct sanitized sentence; no provider text is shown.

Where: Vervellum/Settings/ProvidersView.swift:594–650. Effort: 1 day (S16). Historical score: 8.7 · 9/9/8 · M.

Earlier effort: S.

### A56 · "Verify this claim"

Novel, delightful, or quirky ideas worth trying — nice-to-have

A per-finding action that plans two searches aimed at that claim (one to confirm,
one to disconfirm), appends new sources with continuing numbers, and re-grades only
that claim; turning an `insufficient` verdict from a dead end into a next step.
Sequential with the rest of the pipeline; budgets from A06.

Suggested fix: a per-finding stage in the runner over the existing plan/search/grade
machinery.

Accept: the re-graded finding shows its new verdict and sources without touching
the others; cancellation mid-verify leaves the original finding; numbering never
collides with the turn's existing sources.

Historical score: 8.3 · 9/7/9 · M.

Earlier effort: M.

### A57 · One-line evidential summary per turn

Usability: speed, convenience, clarity — nice-to-have

`✓ 4 searches · 17 sources · 6 claims: 4 supported, 1 mixed, 1 not established ·
0:41`; one Core formatter shared by the macOS trail, the Linux trail, the CLI and
the transcript, instead of the two half-implementations that exist separately.

Suggested fix: a single formatter in Core shared by all four consumers.

Accept: identical text on both platforms for the same turn; cancelled and failed
turns say so in the same line; pluralisation is tested.

Historical score: 7.3 · 7/7/8 · S.

Earlier effort: S.

### A58 · `/sources` evidence-only mode

Missing features — nice-to-have

Plan and search, show the numbered source list, skip answer generation and assessment, not the planning call.
Persisted as a turn with an empty answer and a notice, so history and the
transcript stay honest.

Suggested fix: a `Mode.sourcesOnly` path in the runner behind the existing command
dispatch.

Accept: no answer or assessment call is made; the turn renders its sources and "no
answer was requested"; a follow-up in the thread does not treat it as an answer.

Historical score: 4.3 · 4/4/5 · S.

Earlier effort: S.

### A59 · Thread tags

Missing features — nice-to-have

Optional `tags` on `ResearchThread` with tolerant decoding, a `/tag` command, and a
`tag:` prefix in the history filter that combines with text search.

Suggested fix: as above; the Linux CLI can list by tag once A30 lands.

Accept: old archives load; a tag survives rename and reopen; the filter combines
with text search.

Historical score: 3.0 · 3/3/3 · S.

Earlier effort: S.

### A60 · Consolidate the typography scale

Aesthetics and theming — nice-to-have

Text now scales, but the earlier six-step type proposal remains separate from the existing many-size metric funnel.

Suggested fix: Evaluate 10/11/13/15/17 plus 11.5 mono, with every step accepting the reading scale.

Accept: Verify 140% text, both appearances and screenshots before claiming improvement. Keep code/citations monospaced.

Where: Vervellum/Views/PanelTheme.swift. Historical score: 7.3 · 8/6/8 · M.

Earlier effort: M.

### A60a · Simplify verdict card hierarchy

Aesthetics and theming — nice-to-have

Verdict rows repeat meaning through an icon column, tracked uppercase text and a spine.

Suggested fix: Try one icon-and-label pill while keeping the 2 pt spine and reclaiming the 24 pt column.

Accept: Retain readable verdict words/symbols, source actions and contrast at enlarged text sizes.

Historical score: 6.3 · 6/5/8 · S.

### A60b · Show an accessible verdict distribution

Aesthetics and theming — nice-to-have

A small distribution could summarize the finding table and collapsed trail.

Suggested fix: Prototype a 4 pt segmented Claims bar, 3 pt collapsed-trail variant and History-row distribution with accessible counts, verdict labels and incomplete status.

Accept: Never substitute the bar for written uncertainty or present it as a confidence score.

Historical score: 6.7 · 6/5/9 · S.

### A60c · Clarify section and turn boundaries

Aesthetics and theming — nice-to-have

Sections can read like consecutive paragraphs.

Suggested fix: Try larger between-section spacing, section hairlines and a turn separator.

Accept: Verify narrow/large-text layouts and both schemes before adopting.

Historical score: 6.0 · 6/5/7 · S.

### A60d · Refine citation styling

Aesthetics and theming — nice-to-have

The earlier visual proposal used superscript chips.

Suggested fix: Try superscript citations while keeping brackets in copied text and independently accessible source actions.

Accept: Keep the app-owned numbered-citation rule and measured contrast.

Historical score: 7.0 · 8/5/8 · M.

### A60e · Generate source monograms locally

Aesthetics and theming — nice-to-have

Small deterministic source tiles could aid scanning without favicon requests.

Suggested fix: Prototype a 16 pt letter tile with stable FNV-1a hue and the registrable label's first letter.

Accept: No network fetch; labels and contrast must remain usable without color.

Historical score: 3.7 · 4/3/4 · S.

### A60f · Make panel chrome and resizing explicit

Aesthetics and theming — nice-to-have

Width is set through Settings, panelHeight has no UI, and header-dragged placement is not remembered.

Suggested fix: Evaluate leading Close, grouped New/History, demoted Settings and a resizable style with min/max dimensions persisted through preferences.

Accept: Coordinate placement with A77c/A77d; verify short displays, full-screen use and enlarged text.

Historical score: 5.3 · 6/4/6 · M.

### A60g · Illustrate the empty research state

Aesthetics and theming — nice-to-have

The earlier proposal used a small search/evidence/verdict composition to explain the pipeline.

Suggested fix: Try a 44 pt SF Symbol composition and pending-stage illustration, not decorative per-token motion.

Accept: Keep readable onboarding and configuration actions; verify real screenshots.

Historical score: 3.3 · 3/3/4 · S.

### A60h · Bring evidence styling to GTK

Aesthetics and theming — nice-to-have

Linux still lacks the proposed per-finding cards and shared evidence-health cues.

Suggested fix: Evaluate colored card spines, theme-following secondary-text alpha, superscript citations and a block-character distribution bar.

Accept: Retain words/symbols, adaptive contrast and accessible counts. No platform parity claim before GUI QA.

Step-5-3 update: #292 adds written evidence status to source rows without introducing
cards or another badge. Verify contrast in light, dark and high-contrast Adwaita at
140% text before adding further styling. The custom header, emoji attachment glyphs,
hourglass queue marker and non-wrapping level row remain polish candidates, not
verified visual defects.

Linux pass 2027-01-02: #319 replaces the custom title/content header with a
`GtkHeaderBar` titlebar and the toolkit's standard window controls. Rendered
GNOME/Wayland appearance, narrow-width packing and high-contrast behavior still
need a GUI pass before claiming a visual improvement.

Historical score: 6.0 · 5/6/7 · M.

Opus pass 2027-01-02: measured on Adwaita dark, the verdict, notice, accent and secondary
colours were at 1.95 to 3.0:1, and three were under 4.5:1 on light. #326 uses a set per
theme with a contrast test. Candidates left: a distribution bar above the claims (A60b)
and one row per claim with its reasoning collapsed.

### A61 · Summon-again semantics and the restore target

Usability: speed, convenience, clarity — nice-to-have

A product decision, not a defect: the summon hotkey *hides* a panel that is open
but no longer key, where Spotlight and Raycast re-focus. PLAN §5.1, the §5.3 key
table and the Shortcuts footnote all document "press again to dismiss"; decide,
and if re-focus wins, update the three documents with the code. The restore-target defect is tracked under A77b. Cheap delight from the same file: a hotkey double-tap
reopens the last thread.

Suggested fix: record the chosen semantics in PLAN, the footnote, and the code
comment.

Accept: whichever semantics is chosen is stated consistently; Escape returns focus
to the app the user actually left.

Earlier effort: S.

### A62 · Range citations

Bugs — nice-to-have

`[1-3]`, `[1–3]` and `[2—4]` used to match nothing in the digits-and-commas
citation regex, leaving a turn looking clean when it was not. #245 replaced #233
and accepts `\d+\s*[-–—]\s*\d+` inside the brackets, expanding it bounded by
`sourceCount`; reversed and oversized ranges are flagged, markers made only of
plausible years (1500 to 2100) are prose, and expansion is capped.

Accept: `[1-3]` renders chips for 1, 2, 3 and marks them cited; `[9-2]` and
`[1-300]` are flagged; code spans stay ignored.

Earlier effort: S.

### A64 · A citation click reveals the source in the panel

Usability: speed, convenience, clarity — nice-to-have

Every click on `[3]` currently leaves the panel for the browser. Make a click
scroll to and flash source 3's row; ⌘-click opens the page; keyboard activation
does the same as click. Pairs with A25's inspector and keeps the
"evidence is the product" reading loop inside the panel.

Suggested fix: a scroll proxy from `MarkdownText` chips to `SourcesView` rows,
with Command-click taking the existing open path. Option-click can copy an
app-resolved Markdown footnote ([1]: url title), with an accessible Copy source
alternative and A36's success receipt. Add an explicit Open all cited action,
showing the count and confirming large groups; never open multiple tabs implicitly.

Accept: click flashes the row without leaving the panel; ⌘-click opens;
keyboard-activated chips behave identically.

Historical score: 6.3 · 7/5/7 · S.

Earlier effort: S.

### A65 · Keyboard-complete thread and ⌘F

Usability: speed, convenience, clarity — nice-to-have

There is no designed keyboard traversal from the composer to Copy, Try again,
follow-ups, source disclosure and trail actions: Tab inserts a tab. Tab/Shift-Tab should leave the composer and walk the last turn's actionable
items with a visible focus ring; ⌥1–3 ask the follow-ups; ⌘E toggles the trail;
⌘R retries; ⌘⇧A toggles uncited sources; ⌘F opens a find bar highlighting matches
in answers, findings and sources with ⌘G/⌘⇧G stepping. The composer stays an
`NSTextView` (AGENTS.md); this adds `doCommandBy` handling, not a replacement
view. Coordinate the history half with A28.

Suggested fix: `performKeyEquivalent` routing plus `insertTab:`/`insertBacktab:`
in the composer coordinator, a `PanelCommand` enum, and a find bar over a match
index on the rendered blocks.

Accept: every visible action is reachable without a pointer; the focus ring is
visible in both schemes; Escape returns focus to the composer before its usual
back-out order; find highlights update as the answer streams without restarting
the search.

Scroll slice implemented in #239 (Mistral Vibe pass, merged): ⌘↑/⌘↓ scroll the
thread to its top/bottom; while the composer holds text they stay with the
composer.

Historical traversal: 6.3 · 8/4/7 · M; find: 5.3 · 6/5/5 · M.

Earlier effort: M.

### A66 · Complete heading navigation and verify streamed reading

Usability: speed, convenience, clarity — nice-to-have

Stage announcements and some heading traits exist; native composer labeling is covered. Generic SectionLabel still needs heading semantics for Claims, Limitations and Next, plus the question. Real VoiceOver behavior during per-chunk updates remains unverified. Finding-source action exposure is covered by merged #145.

Suggested fix: Add missing heading traits. Verify whether streamed answer updates restart reading; if they do, expose block-boundary accessibility updates rather than per-token value changes.

Accept: Rotor navigation reaches Claims, Sources and Next; each stage is announced once; streaming does not repeatedly interrupt reading. Verify deletion with the separate History work.

Where: Vervellum/Views/FindingsView.swift:119–139; TurnView.swift; AnswerTextView.swift. Earlier effort: M.

Historical score: 7.3 · 7/7/8 · M.

### A67 · App Intents and a Services-menu entry

Missing features — nice-to-have

"Research with Vervellum" (Services menu, with the selected text) and "Ask
Vervellum" (Shortcuts, Spotlight) through the same redaction path as the selection
shortcut, never auto-submitting. Neither needs the Accessibility grant, and both
survive the ad-hoc re-signing that revokes it (A45). Extends A51's URL scheme.

Suggested fix: a macOS `AppIntent` target and `NSServices` in Info.plist feeding
the existing seed-the-composer path.

Accept: same input rules as A51; the Services entry appears only for text
selections; no capture is logged or sent without the user pressing Return.

Historical score: 5.7 · 6/5/6 · M.

Earlier effort: S.

### A68 · Print, Save as PDF, share sheet

Missing features — nice-to-have

⌘P prints the current turn (or thread) with its sources; the share sheet takes the
same rendering. Reuse the transcript completeness rules so a printed answer never
lacks its sources.

Suggested fix: command dispatch over `TranscriptFormatter`/an attributed renderer
into the standard print/share infrastructure.

Accept: page breaks never split a finding from its citation; failed and stopped
turns print their state line.

Historical score: 4.3 · 4/4/5 · S.

Earlier effort: S.

### A69 · Diagnostics report

General issues — nice-to-have

"Copy diagnostic report": app version, OS, provider endpoints and model names
(never keys), search backend, secret backend in use, hotkey registration state,
history state, last failure class and stage timings; everything a bug report
needs and nothing PRIVACY forbids.

Suggested fix: an About/Settings action on macOS and `vervellum --doctor` on Linux
over a shared Core assembler.

Accept: the report contains no key, no question text and no provider error text;
`--doctor` exits non-zero when a required piece is missing.

Historical score: 5.3 · 5/6/5 · S.

Earlier effort: S.

### A70 · Library backup and restore

Missing features — nice-to-have

Export and import the whole `threads.json` from Settings ▸ General through the
version guard: a newer document is refused with the reason; an older one is loaded
and re-saved at the current version.

Suggested fix: save/open panels over the archive's existing encode/decode with the
version gate applied to imports.

Accept: the round trip preserves every turn; importing a newer version is refused
visibly; a corrupt file is refused without touching the current library.

Historical score: 5.0 · 5/5/5 · S.

Earlier effort: S.

### A75 · Keep minimal progress when process detail is off

Usability: speed, convenience, clarity — nice-to-have

With Show what each search did off, plan/search phases can render only the question.

Suggested fix: Show a minimal spinner/stage row for nonterminal turns; let the preference govern detailed and finished trails.

Accept: Verify all stages with detail on/off and at enlarged text sizes.

Where: Vervellum/Views/TurnView.swift:64–66. Earlier effort: S.

### A75a · Show stopped planning as stopped

Usability: speed, convenience, clarity — nice-to-have

A turn cancelled during planning can remain a bare question without status or retry.

Suggested fix: Show a cancelled-stage trail or a Stopped/Try again row, preserving the question and original mode.

Accept: Stop during every stage; do not silently relaunch queued billable work.

Where: Vervellum/Views/TurnView.swift. Earlier effort: S.
GLM 5.4 Linux pass 2027-01-02: the Linux instance is #360 (open); the macOS half
remains.

### A75b · Size ordered-list markers for multiple digits

Visual issues and layout problems — nice-to-have

The fixed 16 pt marker column cannot reliably fit 10. and longer markers.

Suggested fix: Size the marker column from its font/content instead of a fixed narrow frame.

Accept: Verify double/triple digits, 140% text and long wrapped items.

Where: Vervellum/Views/MarkdownText.swift:387. Earlier effort: S.

### A75d · Avoid repeated login-item status probes

Performance problems, stuttering, and jank — nice-to-have

General-pane renders query SMAppService.mainApp.status. The cost needs measurement, not an assumed latency claim.

Suggested fix: Sample on presentation or cache with correct invalidation if profiling shows repeated service work.

Accept: Verify enabling/disabling login launch and external status changes.

Where: Vervellum/Model/Preferences.swift; Vervellum/Settings/GeneralView.swift. Earlier effort: S.

### A76 · Linux and documentation smalls remainder

General issues — nice-to-have

The quit GAction exists internally but is undiscoverable: add `vervellum --quit`
and a `[Desktop Action quit]` whose identifier matches the GApplication action name
(the desktop file currently has only toggle/install-shortcut), plus a README line
(S18/B59); scope README's Up/Down recall and "Threads are searchable" claims per
platform until Linux has them (B56, with A40). The double synchronous `secret-tool`
spawn on empty renders is resolved by #132's cached probe; B108's backend recording
is carried by A17.

Step-5-2's #295 implements the CLI/desktop quit slice with plain GApplication so
quitting needs no display, plus isolated D-Bus/Xvfb integration checks. The
Linux build, shared tests, launch/quit integration and GTK lifecycle job passed;
Flatpak/RPM jobs remain queued. The visible native Quit command and README
platform scoping remain.

Suggested fix: CLI flag plus desktop action wired to the existing GAction; README
platform scoping.

Accept: a user can quit the resident service without knowing D-Bus; README claims
match each platform's actual features.

Where: Sources/VervellumKit/Linux/LinuxApp.swift:272–276; packaging/debian/ch.lkmc.Vervellum.desktop:13. Quit effort: 2 hours (S18).

Linux pass 2027-01-02: a visible native Quit command is still needed in addition
to the CLI action. On Flatpak and non-GNOME desktops, shortcut recovery should
provide Copy command and desktop-specific guidance rather than only a notice
containing the command. Verify the accepted binding and never claim a universal
Settings deep link.

Earlier effort: S.

Step-5-3 update: #299 keeps the empty-state markup across summons and invalidates it
when relevant panel settings change. This removes the repeated readiness/keyring probe
on the summon path; it does not make credential acquisition asynchronous (A17).

### A77c · Preserve a dragged panel position

Visual issues and layout problems — nice-to-have

Showing an already-open panel re-places it, losing header-dragged positioning.

Suggested fix: Skip placement while already open unless the target display changes; define session versus persisted placement explicitly.

Accept: Verify repeated summon, pointer-screen changes and short/multiple displays.

Where: Vervellum/Panel/PanelController.swift:113. Earlier effort: S.

### A77d · Re-place the panel after display changes

Visual issues and layout problems — nice-to-have

No didChangeScreenParametersNotification observer repairs an edge layout after a display disappears.

Suggested fix: Revalidate an open panel's geometry on screen-parameter changes.

Accept: Unplugging a display leaves the panel visible and usable, without claiming Wayland positioning parity.

Where: Vervellum/Panel/PanelController.swift. Earlier effort: S.

### A78 · Stamp the Linux binary's version at build time

General issues — nice-to-have

`AppIdentity.version` falls back to the hard-coded `0.1.0` whenever `Bundle.main`
lacks `CFBundleShortVersionString`, which is always the case for the Linux
executable. The tag's version reaches the package name and `DEBIAN/control` but
never the binary, so a released `.deb` reports `0.1.0` forever from `--version`,
the User-Agent and the update comparison (S10; the updater UI is macOS-only, so
this is a diagnosis problem, not a demonstrated Linux update loop).

Suggested fix: generate a small Swift source (or resource) from `VERSION` in
`build-deb.sh` before `swift build`, have `AppIdentity` read it on Linux, and fail
a release build when the stamp is missing.

Accept: `vervellum --version` in the installed package prints the tag; the update
check compares the real version; a local `swift build` without a stamp still runs
and says so.

Where: Sources/VervellumKit/Core/Platform/AppIdentity.swift:23–29; packaging/build-deb.sh:11,33. Effort: half a day (S10).

Earlier effort: S.

### A80 · Validate persisted attachment sizes

Bugs — nice-to-have

#235 replaced #236 and clamps a negative decoded `byteCount` on decode while
keeping the record, so a damaged archive cannot display nonsensical sizes or
corrupt accounting. Tolerant-decoding tests pin the behaviour.

### A81 · Decode declared legacy page encodings accurately

Bugs — nice-to-have

Before #232, `DirectPageReader` tried UTF-8 before the declared charset, mapped
Windows-1252 to ISO-8859-1, and mapped explicit UTF-16LE/UTF-16BE declarations to
the BOM-sensitive native UTF-16 decoder, so older pages could arrive with garbled
punctuation and euro characters, while BOM-less UTF-16 containing ASCII was
accepted as NUL-filled UTF-8 and yielded no useful page text.

#232 resolves it: an explicit UTF-16 endianness is acted on before the generic
fallback, a declared Windows-1252 page uses the Windows codec, and a strict UTF-8
decode still wins for the single-byte charsets so a mislabelled UTF-8 page reads
correctly. Byte fixtures distinguish each encoding. Rough effort: about one hour.

### A82 · Measure the assessment stage rather than the whole turn

General issues — nice-to-have

#237 resolved this: the assessment trace captures a start immediately before the
assessment and reports only that interval, using a monotonic clock. Maintainers
diagnosing a slow assessment provider now see the assessment duration; end users
are unaffected. Rough effort: under one hour.

### A83 · Evict idle research sessions

Performance problems, stuttering, and jank — nice-to-have

At `Vervellum/Research/ResearchEngine.swift:50–54,108–126,181–201`, `ResearchEngine`
retains a full `ResearchSession` for every thread opened during the process lifetime.
Repeated `/new` commands alone create an unbounded map of blank idle sessions, while
long-running menu-bar users accumulate duplicate in-memory thread state.

Suggested fix: evict inactive sessions after they become idle, have no returned queued
questions, and their latest thread snapshot is durable; always retain running, queued,
and currently active sessions. Rough effort: about half a day.

The returned queue also pins its `PendingAttachment` bytes: a dropped screenshot's
megabytes are held for the process lifetime because nothing else refers to them.

### A83a · Recover waiting questions after a detached Linux run fails

ResearchSession clears its queue before calling onQueueReturned. In
LinuxPanel.makeSession the callback ignores sessions other than the active
one (source inspection, e38090a). Start a delayed synthetic failure, queue a
question with a pasted screenshot, then switch threads before failure.

Keep returned items in memory by session ID with level and files intact.
Offer recovery or explicit discard on reopening without replacing a newer
draft. Define a reachable recovery path for history-off and evicted threads
before changing pruneSessions. Test that another thread never receives the
files, no unsent bytes reach disk, nothing automatically retries, and discard
or thread deletion releases the retained bytes.

Step-5-3 confirmation: this remains open. The callback still restores queued questions
only for the active session, so a detached failure can lose their text and in-memory
attachment bytes. Treat it as a data-loss fix, not a polish item.

### A84 · Restore activation when Vervellum is frontmost at summon

Bugs — important

`PanelController.show()` captures the frontmost app only when the panel is closed,
and stores nil when that app is Vervellum itself; `restoreActivation` then has no
target and does nothing, so Esc/⌘W leaves Vervellum frontmost with no windows — a
dead keyboard. Reachable by re-summoning inside the activation handoff, by
`applicationShouldHandleReopen`, or by pressing the summon hotkey while an alert is
up. `SettingsWindowController.windowWillClose` has the same shape with no Finder
fallback. Distinct from A77b, which is a *stale* target; this is no target at all.

Suggested fix: remember the last non-self frontmost app (workspace activation
notifications) and fall back to it, or to Finder, whenever the panel is dismissed
with Vervellum frontmost and no window of its own.

Accept: Escape returns focus to a real app on every summon path, with no unrelated
activation changes.

Where: Vervellum/Panel/PanelController.swift:104–110,338–360;
Vervellum/Settings/SettingsWindowController.swift:85–96. Effort: S.

### A85 · A provider retry can resurrect the dead provider's partial answer

Bugs — important

`streamAnswer` resets `answer` to empty in `beforeRetry` when the chain moves to the
next provider. The reset is published through `SnapshotCoalescer`, and a growth
snapshot from the dying provider can still be waiting in it: the reset's delivery is
queued on the main queue, while a coalescer flush scheduled earlier can land first,
restoring the fragment the new provider's chunks then append to — the exact seam the
reset exists to remove. Reachable when a provider fails within the 100 ms
coalescing window of its last chunk.

Suggested fix: give the runner a way to flush-and-supersede the coalescer when it
resets the answer, or have the retry path discard pending snapshots through the
session.

Accept: a fallback answer never contains text from the provider that failed; the
ordering guarantees in `SnapshotCoalescer` are unchanged.

Where: Sources/VervellumKit/Core/Research/ResearchRunner.swift:1802–1877;
Sources/VervellumKit/Core/Research/ResearchSession.swift:336–360. Effort: M.

### A86 · Route source and finding activation through the URL funnel

General issues — nice-to-have

#255 resolved this: `SourceRow` and the `FindingsView` chip now route through the
same openable-URL predicate as the citation chip, which refuses every scheme but
http(s) with a host, and userinfo is refused at click time as well as at harvest
time. Sources are http(s) by construction today, so this was defence in depth.

Accept: no behaviour change for a real source; a malformed stored URL cannot launch
another scheme.

Where: Vervellum/Views/SourcesView.swift:140–142; Vervellum/Views/TurnView.swift:93–94;
Vervellum/Views/MarkdownText.swift:282–293. Effort: S.

### S08 · Clear stale preview state

Bugs — nice-to-have

Dismissing the Settings preview through another panel-hide path can leave the preview toggle on. Runtime reproduction remains open.

The concrete gap: `PanelController.hide()` sets `isPreviewing = false` but does not
post `.vervellumPanelPreviewChanged`, so dismissing a preview with the summon
shortcut, Esc or ⌘W leaves the General toggle reading on over a panel that is not
there. `setPreviewing(false)` also early-returns when the flags already match.

Suggested fix: Clear preview state on panel-hide notification as well as Settings close.

Accept: Toggle preview, dismiss with the summon shortcut, and verify the control matches the visible panel.

Where: Vervellum/Settings/GeneralView.swift:192–202. Effort: 1 hour.

### S23 · Distinguish denied Keychain access from missing keys

Usability: speed, convenience, clarity — nice-to-have

A denied ad-hoc build's Keychain prompt is cached as unreadable, so stored credentials look absent until relaunch.

Suggested fix: Expose access-denied versus absent states and an explicit retry. Do not introduce repeated unsolicited authorization prompts.

Accept: Verify denied, restored and absent-key states. Keep the ad-hoc signing limitation documented until authenticated distribution exists.

Where: Vervellum/Security/KeychainStore.swift:113,176–186. Effort: half a day.

### S32 · Scope warnings to the answer or draft they describe

Bugs — nice-to-have

A clean revision can retain generic invalid-citation or URL warnings from the replaced draft. The same notice can also originate in assessment references, so clearing it merely because the displayed answer is clean would lose information.

Suggested fix: Track draft, assessment and displayed-answer validation separately. Revalidate replacement prose and label retained draft warnings by scope; never clear the whole notice list.

Accept: Cover clean revisions of invalid drafts, assessment-only invalid references, invalid displayed prose, and failed/discarded revisions that must preserve the original answer.

Where: Sources/VervellumKit/Core/Research/ResearchRunner.swift:1664,1680–1687,2036–2058; ResearchModels.swift:633–637. Effort: half a day.

Draft attribution for regather, revision, both in sequence and legacy records is covered by #208. Verify interrupted adoption as part of the provenance fixtures below.

Bind saved draft citations to the evidence available when that draft was generated. TranscriptFormatter can omit a draft-only citation from its bibliography. The macOS and GTK draft renderers can resolve a formerly invalid number against sources added later. Capture the draft-time source bound and which pages were read, define a conservative display for older regather records without that provenance, and use it in both renderers and export. Test a draft-only source, a number introduced on the second pass, and a page promoted from summary to full text. Keep unrelated hits out of the bibliography.

### S33 · Confirm image fallback before disabling vision

Bugs — nice-to-have

Before #234, any image-bearing HTTP 400 could be attributed to missing vision,
even when a wrong model name caused the failure, costing a retry and potentially
suppressing later images for that provider. #234 records image rejection only after
the no-image retry answers, retaining sanitized errors and per-provider state, with
the double-failure case pinned.

Accept: Test both successful image fallback and a 400 that also fails without images.

Where: Sources/VervellumKit/Core/Research/ChatCompletionsClient.swift:302–317. Effort: 2 hours.

### R01 · Retain a first-use selection seed

Bugs — nice-to-have

showWithSelection posts the composer-seed notification synchronously after show. On first construction, SwiftUI may not yet have installed its onReceive observer; later presses use the retained hosting view. Confidence is medium; verify on a Mac.

Suggested fix: Carry the seed as state or a pending slot consumed on appearance, rather than a fire-and-forget notification.

Accept: First use after launch and later use both seed the composer, without sending automatically or replacing an existing draft.

Where: Vervellum/Panel/PanelController.swift:88–93; Vervellum/Views/PanelRootView.swift:160.

### R02 · Make checkpoint-starvation tests load-independent

General issues — nice-to-have

The checkpoint test assumes a 0.05-second debounce has fired within 0.5 seconds. The concurrent review observed three parallel-run failures that passed on retry/serially; this review also hit that timing assertion once.

Suggested fix: Use a bounded expectation while updates continue, then flush and verify the final contents. Do not stop the producer before checking the checkpoint: that would let a debounce-reset regression pass.

Accept: The test must still fail if continuous snapshots postpone every checkpoint.

Where: Tests/VervellumKitTests/ThreadArchiveTests.swift:263–276, assertion :273.

### R03 · Give notices meaningful visual tones

Aesthetics and theming — nice-to-have

Before #240, NoticesView used the same mixed-color warning triangle for every
TurnNotice, including answerRegathered and other informational events. #240 maps
notices to a shared `NoticeTone` in Core, used by both renderers, with
informational notices using the secondary text colour.

Accept: Retain written labels, uncertainty and accessible distinctions; informational styling must not become a truth seal.

Where: Vervellum/Views/TurnView.swift:248; PangoMarkup.notices.

### R04 · Normalize common publication-date spellings

Visual issues and layout problems — nice-to-have

Source rows and previews display provider timestamps verbatim, so a full ISO timestamp competes with compact metadata.

Suggested fix: Normalize recognized ISO-8601 shapes once in Core to a short date; preserve unparseable values as written.

Accept: Keep formatting portable and Linux formatter usage thread-safe. Do not invent dates.

Where: Vervellum/Views/SourcesView.swift:163–165; SourcePreview.swift.

### R05 · Complete model command arguments

Missing features — nice-to-have

Command completion stops at the first space, so /model cannot suggest the provider names it accepts.

Suggested fix: Add argument-aware completion for commands that take arguments, driven by ProviderSettings.modelProfiles.

Accept: Complete configured names without provider calls or exposing credentials; keep command-word, keyboard and IME behavior.

Where: Sources/VervellumKit/Core/Text/ComposerCommand.swift:136.

### R06 · Measure history search latency

ThreadLibrary scans questions and full answers on each query edit, up to 2,000 threads. The matcher also checks findings, limitations, follow-ups and sources. A missing phrase across 200 one-turn threads with 8,200-character answers took 0.56–1.07 seconds per scan in a local debug build on arm64. [The single-scan change](https://github.com/L-K-M/Vervellum/pull/213) shares the result for the rows and empty state. Compare release-build input latency at the default and maximum library sizes.

The #198 fixture took median times of 730 ms and 5.97 s for an unsuccessful query over 200 and 2,000 threads respectively (one 4.3 KB answer per thread, nine debug scans on a busy Mac). That PR removes full-text scanning from the UI thread. Measure time to first useful result and memory on release builds before adding an index or a roughly 150 ms debounce. Preserve all search fields and newest-first ordering. A questions-only early return would need an explicit scope choice from the reader.

Where: ThreadLibrary, HistoryView and the macOS history matcher in #198.

A no-match fixture of 2,000 one-turn threads with about 4 KB of answer text each took 1.1–1.9 seconds per scan across three optimized runs on a busy arm64 Mac (3.8–5.6 seconds in Debug). The fixture times ThreadLibrary.search, excluding rendering. Record end-to-end release keystroke latency for early, late and missing matches, then run matching off the UI thread against immutable library snapshots. Cancel obsolete work, key results to both query and library revision, and test deletion or a streamed update during a search. A query-only cache can leave a removed thread on screen.

Prototype a bounded excerpt from the first matching field so a URL or finding match explains why an otherwise unrelated title appears. Reuse that scan and render plain text. Test composed characters, a match near the end of a long answer, VoiceOver and clearing the filter.

### G01 · Let Linux level controls wrap

Visual issues and layout problems — nice-to-have

Four level buttons and separators occupy one non-wrapping row in the 560 px
window. Clipping at large text or narrower widths is a source-derived risk,
not a reproduced GUI result.

Suggested fix: Verify the layout, then try a GtkFlowBox or grouped wrapping layout
that preserves the selector's semantic groups and separators.

Accept: 140% text and narrow windows retain readable labels and reachable controls.

Linux pass 2027-01-02: compare a native dropdown or compact segmented control
with the five-button row using the same levels and spending summary. Keep the
semantic No search / staged rounds / agent-loop groups and typed per-question
overrides. Validate at 560 px, 200% text and long translations before adopting.

Where: Sources/VervellumKit/Linux/LinuxPanel.swift:181–209.

Step-5-3 confirmation: the row is still a non-wrapping GtkBox. Test 140% text, a long
translated level name, and the narrowest usable window before replacing it; preserve
the existing in-place focus behavior when a level button is activated.

Opus pass 2027-01-02, measured: the level row fits down to a 365 px window at 100% text
and sets the window's minimum width there. 140% text and long translations are still
untested. The header bar (#333) did not raise the minimum.
GLM 5.4 Linux pass 2027-01-02: verified that nothing clips today; the row's natural
width sets a ~383 px minimum for the window instead. #361 (open) wraps the three
groups in a `GtkFlowBox`; DSF02 is the same work.

### G02 · Refresh relative history dates while visible

Usability: speed, convenience, clarity — nice-to-have

History's relative dates are recomputed only on render, so an open list can keep
an old age label.

Suggested fix: If touching A28's rows, use a shared periodic minute tick while
History is visible rather than a timer per row.

Accept: Labels advance without interfering with selection, reading or focus.

Where: Vervellum/Views/HistoryView.swift:154.

On Linux, `LinuxPanel.renderHistory` also formats ages only when it renders.
Archive notifications (#378) and row caching (#318) cannot advance the clock
while idle. Use one GLib timeout while History is visible, refresh on return
and update just the changed labels. Stop the timeout when hidden. With a
controlled clock, cross a minute boundary with no active run and verify that
the label changes while the focused row and scroll position stay put.

### G03 · Apply shared palette presets on Linux

Aesthetics and theming — nice-to-have

The macOS palette presets live in Core, but Linux's hand-written stylesheet does
not consume them.

Suggested fix: Map the selected shared palette into GTK color variables, keeping
the existing stylesheet as fallback and respecting the actual appearance scheme.

Accept: Both schemes, contrast and live preference changes need GUI verification.
Use the existing preference, not another Linux-only theme store.

Linux pass 2027-01-02: replace attachment/queue emoji with a consistent symbolic
family or plain text, and use sentence-case Pango section headings. Verify
missing-glyph behavior in Adwaita light/dark/high-contrast at minimum size.
Keep verdict glyphs because they duplicate meaning independently of color.

Where: Sources/VervellumKit/Core/Platform/ThemePresets.swift; LinuxPanel.stylesheet.

### G04 · Make Linux level selection theme-independent

Aesthetics and theming — nice-to-have

The selected level uses a bullet, bold text and a CSS class. A theme that ignores
the class leaves a subtle signal.

Suggested fix: Add a checkmark or a real checked-state style and accessible state,
without relying on color or a particular GTK theme.

Accept: Selection stays clear under Adwaita variants and enlarged text.

Where: Sources/VervellumKit/Linux/LinuxPanel.swift:213–225.

Opus pass 2027-01-02: #333 makes the levels a group of toggle buttons, so the theme draws
the chosen one as pressed and assistive technology gets the state.
GLM 5.4 Linux pass 2027-01-02: #361 (open) uses linked `GtkToggleButton` groups,
so the checked state is the toolkit's; arrow-key movement between members and
Orca's announcement were not verified.

### G05 · Compare the passages a revision changed

Novel, delightful, or quirky ideas worth trying — nice-to-have

The reader can expand the complete saved draft. Prototype a changed-paragraph view
that keeps source buttons usable in both versions and retains access to both full texts
when paragraph alignment is ambiguous.

Suggested fix: Diff draftAnswer against the displayed answer locally, using the
existing Markdown views. A line-based diff is a starting point, not a claim of
sentence-level alignment.

Accept: No model call; bound work on long answers, retain both complete versions,
and say which prose the findings assessed.

Prototype a local “Find in assessed answer” action when a finding has one verbatim match. Use the assessment target to select the draft or displayed answer, reveal the passage, and preserve the return position. Suppress the jump for paraphrases and repeated matches. Exercise a regather followed by correction and keyboard focus after disclosure.

### N01 · Flag a single-domain evidence set

Novel, delightful, or quirky ideas worth trying — nice-to-have

Implemented in #247 (merged): `ResearchTurn.citesSingleDomain(using:)` derives the
cue from the same `Source.domain` the harvester's diversity cap uses, and the runner
adds a `singleDomain` notice when two or more cited sources share one domain. One
cited source, no citations and a varied set do not fire it; the message is a fact
about the evidence, not a verdict.

Historical score: 7.3 · 7/7/8 · S.

### N02 · Show whether a plan sought counter-evidence

Novel, delightful, or quirky ideas worth trying — nice-to-have

The prompt asks for disconfirming research, but the plan has no corresponding visible badge.

Suggested fix: Try a purpose-based cue/tag without claiming the model actually disproved anything.

Accept: Use existing data and explicit user actions; no silent model call or privacy expansion.

Historical score: 7.7 · 7/7/9 · M.

### N03 · Publish running-turn state independently

Novel, delightful, or quirky ideas worth trying — nice-to-have

Whole-thread publication can trigger avoidable view work during streaming.

Suggested fix: Profile a per-turn ObservableObject in the macOS shell; republish the thread only at boundaries if that wins. No Combine in Core.

Accept: Use existing data and explicit user actions; no silent model call or privacy expansion.

Historical score: 7.3 · 8/7/7 · M.

### N04 · Flush dismissals without blocking the interface

Novel, delightful, or quirky ideas worth trying — nice-to-have

Synchronous archive flush can delay hiding the panel.

Suggested fix: Evaluate async dismissal flush while keeping a synchronous termination checkpoint and durable final snapshot ordering.

Accept: Use existing data and explicit user actions; no silent model call or privacy expansion.

Historical score: 6.3 · 6/7/6 · S.

### N05 · Keep an unread-result indicator

Novel, delightful, or quirky ideas worth trying — nice-to-have

A completion glyph need not say whether the result was read.

Suggested fix: Try a small unread dot until the reader opens the result; expose its state accessibly.

Accept: Use existing data and explicit user actions; no silent model call or privacy expansion.

Historical score: 6.3 · 6/6/7 · S.

### N06 · Open a dedicated reading window

Novel, delightful, or quirky ideas worth trying — nice-to-have

Long answers may be easier to read in an ordinary resizable window.

Suggested fix: Offer an explicit reading window, such as Command-Shift-O, over the same thread data without another run.

Accept: Use existing data and explicit user actions; no silent model call or privacy expansion.

Historical score: 4.7 · 6/4/4 · M.

### N07 · Prepare localization before translating

Novel, delightful, or quirky ideas worth trying — nice-to-have

Strings, plural rules and date presentation are not organized for localization.

Suggested fix: Plan a String Catalog, locale-aware dates and a portable Core localization seam before the first translation.

Accept: Use existing data and explicit user actions; no silent model call or privacy expansion.

Historical score: 2.7 · 3/2/3 · L.

Give the submit chord one localized spoken name shared by the first-use hint and live VoiceOver announcements, with a separate compact visual keycap.

### N08 · Open cited sources by number key

Novel, delightful, or quirky ideas worth trying — nice-to-have

The last answer's sources lack direct number-key access.

Suggested fix: Evaluate Command-1 through Command-9 over app-owned source numbers; coordinate existing panel shortcuts and grouping behavior.

Accept: Use existing data and explicit user actions; no silent model call or privacy expansion.

Historical score: 6.0 · 6/6/6 · S; alternate 5.0 · 5/5/5 · S.

### N09 · Avoid redundant citation validation scans

Novel, delightful, or quirky ideas worth trying — nice-to-have

Some consumers need spans but still pay for URL scanning.

Suggested fix: Profile a spans-only validator entry point and one scan per answer change; preserve complete validation on every trust boundary.

Accept: Use existing data and explicit user actions; no silent model call or privacy expansion.

Historical score: 5.3 · 5/6/5 · S.

### N10 · Deliver streaming deltas instead of whole turns

Novel, delightful, or quirky ideas worth trying — nice-to-have

Every streamed callback can copy a growing turn.

Suggested fix: Profile append-in-place front-end delivery against coalesced snapshots before changing ownership or cancellation behavior.

Accept: Use existing data and explicit user actions; no silent model call or privacy expansion.

Historical score: 4.0 · 4/4/4 · M.

### N11 · Match completion styling to evidence state

Novel, delightful, or quirky ideas worth trying — nice-to-have

A stage-aware caret/tick could make completion easier to scan.

Suggested fix: Use existing stages/verdicts with a static reduced-motion alternative. Never imply verified truth from completion alone.

Accept: Use existing data and explicit user actions; no silent model call or privacy expansion.

Historical score: 4.3 · 4/4/5 · S.

### N12 · Group and filter history through the composer

Novel, delightful, or quirky ideas worth trying — nice-to-have

The earlier type-to-filter proposal included day grouping beyond in-list navigation.

Suggested fix: Offer composer-driven filtering and day groups, reusing A28's arrows/Return without destroying a draft.

Accept: Use existing data and explicit user actions; no silent model call or privacy expansion.

Historical score: 8.0 · 8/8/8 · M.

### N13 · Step between answer citations by keyboard

Novel, delightful, or quirky ideas worth trying — nice-to-have

Readers have no direct next/previous citation traversal while comparing a long answer to its sources.

Suggested fix: Evaluate Control-bracket keys, or Command-arrow only outside the composer, to select the next/previous app-owned citation in MarkdownText/AnswerTextView.

Accept: Do not intercept composer editing; use existing citation data without another model call.

### N14 · Show waiting-question counts in the status menu

Novel, delightful, or quirky ideas worth trying — nice-to-have

Waiting follow-ups are invisible while the panel is hidden, unlike the busy-run glyph.

Suggested fix: Read queue state when building the menu and observe queue changes, not only busy-state transitions. Label whether the count is active-thread or all-session.

Accept: Use existing AppDelegate/engine data; no question text or extra provider calls are needed.

Where: Vervellum/App/AppDelegate.swift:387.

### M01 · Do not let notice markdown eat literal filename characters

Bugs — nice-to-have

Attachment refusals and progress notices embed user filenames and are rendered
through `MarkdownBody` (`NoticesView`). A file named `*draft*.md` or `**bold**.png`
loses its asterisks to emphasis in the message that explains why it was refused.

Suggested fix: render refusal/progress lines as plain text (the `/help` and `/model`
notices deliberately use markdown and should keep it), or escape filenames when the
message is built.

Accept: a filename with `*`, `**`, `_`, `` ` ``, `[` or `#` survives verbatim in
its refusal notice; the markdown-capable notices still render.

Where: Vervellum/Views/TurnView.swift (`NoticesView`), the refusal message builders
in `Vervellum/Views/PanelRootView.swift`. Effort: 1 hour.

### M02 · Name the answering model when only one provider is configured

Usability: speed, convenience, clarity — nice-to-have

The composer model chip only appears with `profiles.count > 1`, so a single-provider
setup cannot see which model answers without opening Settings. The turn footer does
print it — but only after the fact.

Suggested fix: show a read-only model label on the empty state or beside the level
chip when exactly one profile exists; keep the picker interactive when there are
two or more.

Accept: a one-provider user can identify the model before asking; no new picker or
extra settings surface.

Where: Vervellum/Views/PanelRootView.swift (`modelPicker`). Effort: 1 hour.

### M03 · Show a drop affordance while dragging onto the composer

Usability: speed, convenience, clarity — nice-to-have

`ComposerTextView` accepts file and image drops, but nothing highlights the
composer as a target — users discover drop support only by trying it. The empty
state now names the feature; a visual target would complete the affordance.

Suggested fix: have `draggingEntered`/`draggingExited`/`performDragOperation` flip
a flag that draws an accent ring or tint over the composer (bridge the state into
SwiftUI via the coordinator, or overlay a border in `ComposerView`).

Accept: the highlight appears only while a valid payload is over the composer and
clears on exit/completion; no per-frame work added to the streaming path.

Where: Vervellum/Views/ComposerView.swift:341+; Vervellum/Views/PanelRootView.swift
(composer section). Effort: 2 hours.

### M04 · Tint the panel glass and separate the composer visually

Aesthetics and theming — nice-to-have

The panel uses the untinted `.regular` material/glass and a hairline between
scrolling content and composer. Against macOS 26 glass this is honest but spare:
the theme's surface colour never reaches the backdrop, and the composer does not
read as a distinct surface over a long answer.

Suggested fix: tint the glass subtly with `PanelPalette.surface` (glass APIs accept
a tint on both NSGlassEffectView and `.glassEffect`), and evaluate a soft top
shadow on the composer divider. Keep `.floating` level, material fallback, and all
contrast/adaptation behaviour intact; measure both appearances.

Accept: Increase Contrast and Reduce Transparency still readable; no window-level
change; screenshots in light and dark.

Where: Vervellum/Views/PanelBackground.swift; Vervellum/Panel/ResearchPanel.swift;
the composer divider in PanelRootView. Effort: half a day.

### M05 · Show the global hotkey chords in the status menu

Usability: speed, convenience, clarity — nice-to-have

"Ask Vervellum…" and "Research the Selection…" in the status menu carry no hint of
their registered shortcuts — the single most important interaction in the app is
undiscoverable from its own menu.

Suggested fix: display the recorded `HotkeyBinding.displayString` beside the items
(right-aligned text or the key-equivalent column, taking care that assigning
`keyEquivalent` also makes the chord fire while the menu tracks — same action, but
verify).

Accept: the menu shows the live configured chords and updates when a shortcut is
re-recorded; no double invocation.

Where: Vervellum/App/AppDelegate.swift (`makeMenu`). Effort: 1 hour.

### M06 · Cycle threads with ⌘[ / ⌘]

Usability: speed, convenience, clarity — nice-to-have

Keyboard users can open History (⌘Y) but cannot move between threads without the
pointer; ⌘[ / ⌘] back/forward through history order matches both Safari and the
panel's existing shortcut vocabulary.

Suggested fix: handle the pair in `ResearchPanel.performKeyEquivalent` like the
other panel chords, mapping to `openThread` on the previous/next entry in
`library.threads` order. Coordinate with A28's list-key model and N13's citation
stepping so the chords do not collide.

Accept: cycles across the visible ordering only while a thread view is shown; no
interception while the history search field or composer has marked text.

Where: Vervellum/Panel/ResearchPanel.swift (`performKeyEquivalent`);
Vervellum/Views/PanelRootView.swift (`openThread`). Effort: 2 hours.

### M07 · Panel-UX smalls

General issues — nice-to-have

Two marginal items from the same pass, held here so they are not lost:

- The level picker only dismisses via Escape, its chip, or a selection — clicking
  the thread area leaves it open. Harmless (the fixed composer never overlaps),
  but a click-away dismiss would match macOS convention.
- `PanelRootView` reads `preferences.textScale` at the root, so a settings-slider
  drag republishes the whole tree per tick. Profile before changing observation. The root injects the scale for
  its children, so an environment lookup at the root reads its parent’s value.
  Isolate scale-dependent chrome in a descendant if profiling warrants it.

Where: `showsLevelPicker` in Vervellum/Views/PanelRootView.swift; `textScale` at
PanelRootView root. Effort: 1–2 hours.

### H01 · Reveal why a history result matched

HistoryRow shows a title, turn count and age even when the only matching text is
buried in a finding several turns back. Prototype a single excerpt labeled by
field and open the thread at the matching turn. Have ThreadLibrary's existing
search return the match location as part of its walk. Generate the excerpt only
where it is displayed. Preserve result ordering, normal unfiltered reopening and
the session identity of detached live threads. Exercise a claim-only hit in an
older turn, a source-title-only match, mixed-script input and a cleared query. Announce the matching field and excerpt with the row, and test keyboard opening, a changing answer, and deletion during search. Measure together with R06.

### H02 · Distinguish retrieved and cited domains in follow-up context

ResearchContext.historyEntry removes old citation numbers, then populates
`source_domains` from every retrieved source. Its documentation describes these
as the domains backing the previous answer. Compare payloads for a two-turn
fixture with an answer citation, an assessment-only source and an unused result.
Decide whether the following planner needs search coverage separately from
citation provenance. Name the fields for their actual meaning, retain the budget
and trimming notices, and keep earlier citation numbers out of subsequent prose.

## Codex pass 2026-11-21

Reviewed against `origin/main` at `e90efc3`. Full read of the macOS front end, the
shared Core pipeline, persistence, the text layer and the Linux/GTK front end; the
macOS suite passes (1043 tests) and a Debug build runs without runtime warnings.
Four small fixes from this pass were carried by PRs #233 (range citations), #234
(image-retry state), #236 (negative attachment size) and #240 (notice tones).
#234 and #240 merged; #233's work landed in #245 and #236's in #235. Their
slices are annotated in place above and are not repeated here. Concurrent branches
and other agents' PRs were not inspected.

### C01 · `/clear` leaves the redaction banner on an empty composer

Bugs — nice-to-have

`PanelRootView.newThread()` resets `notice`, `queueFullNote`, `attachments`,
`draft` and `recallIndex`, but not `redactionNote`
(`Vervellum/Views/PanelRootView.swift:1170`, state at `:58`, banner at `:354`).
After `/clear`, `/new` or the header's new-thread button, "N credential-shaped
values removed from the captured text." keeps showing above an empty composer.

Suggested fix: clear `redactionNote` in `newThread()`. `showsLevelPicker` is reset
by `submit` but not by the header's new-thread button; both entry points should go
through the same reset.

The same reset gap exists on dismissal: `.vervellumPanelWillHide` resets history,
notice and recall but not `showsLevelPicker`, so a panel dismissed with the list
open reopens with it still expanded; `queueFullNote` survives until the next
submission even after the queue has drained itself.

Accept: `/clear` by command and by the header button both leave no banner; a
selection-seeded draft still shows its count; a resummon opens on the thread with
no stale list or queue warning.

### C02 · Attaching a file clears whatever notice is showing

Bugs — nice-to-have

`PanelRootView.receive(_:restoring:)` does `notice = nil` whenever an attachment
is accepted (`Vervellum/Views/PanelRootView.swift:1002`). A "Finish the command
name" notice, or a refusal from an earlier drop, is discarded by an unrelated
attachment. The chips are visible on their own; the notice is the only record of
the other event.

Suggested fix: do not clear `notice` here. If a clear is wanted, clear only the
attachment-related notices this view itself posts.

Accept: a refusal or command notice survives a later attach; an attach-specific
notice is still replaced by a newer attach result.

### C03 · `/history` and `/settings` clear the words but leave the bytes armed

General issues — nice-to-have

`submit` handles `.openHistory` and `.openSettings` by setting `draft = ""` and
nothing else (`Vervellum/Views/PanelRootView.swift:925`). `attachments` survives.
`openThread` deliberately documents that the composer is global and keeps its
words and attachments while earlier work is consulted, so persisting across
History may be intended — but the two commands clear the words and keep the bytes,
so a screenshot attached for one question silently rides the next one asked from
History.

Suggested fix: decide it explicitly. If the bytes travel with the draft, clear
both; if they persist, stop clearing the draft in these two branches. Record the
decision in the comment beside `openThread`.

Accept: a question asked straight after `/history` either carries the attachment
deliberately and says so, or does not carry it; the choice is documented.

Linux pass 2027-01-02: #311 makes every non-ask Linux command consume composer
text and pending attachments together, while `/clear`/New keep their explicit
clear path and Stop's returned queue keeps its attachments. The same PR restores
History when a queue-full ask is refused, since refusal publishes no session
change. The macOS decision in this item remains open.

### C04 · Attachment bytes are written synchronously on the main thread

Performance — nice-to-have

`ResearchSession.start` writes every pending attachment with
`attachmentStore.write` before appending the turn
(`Sources/VervellumKit/Core/Research/ResearchSession.swift`, in `start`). `start`
is reached from `ResearchEngine.ask`, which the panel calls on the main thread, so
up to 4 × 4 MB of file writes block the UI before the turn exists. The comment
justifies the synchronous order, and the order is real — the bytes must exist
before a save names them — but it does not require the write to be on the calling
thread.

Suggested fix: perform the writes off the main thread and append/publish the turn
when they finish, keeping the pre-append ordering. `AttachmentStore.sweep`'s grace
window already covers the gap between a write and the save that names it.

Accept: a 4 × 4 MB attach does not stall the composer; a crash between the write
and the save still leaves bytes the sweep collects; a failed write still raises
`attachmentNotStored`.

### C06 · Header buttons have a fixed hit area that ignores the text-size preference

Visual / accessibility — nice-to-have

`HeaderButton` draws its symbol at `PanelTheme.Font.at(10.5, textScale)` inside a
fixed `frame(width: 20, height: 18)` (`Vervellum/Views/PanelHeaderView.swift`). At
140 % text the glyph is 14.7 pt in an 18 pt frame and the touch target stays
20 × 18 pt, well below the 44 pt guideline. The five controls also crowd at the
right edge with no padding. #205 closed without merging and its work landed in
#230 (merged), which grows the hit target to 26×26 via real-frame padding and
covers the fixed-size half here; the textScale-scaling half remains open.

Suggested fix: scale the frame with `textScale` while preserving the enlarged
hit target from #230, or use a minimum 44 pt hit area with centre alignment, and
keep the glyph centred.

Accept: 140 % text shows no clipped glyph; every header control meets the target
guideline at both ends of the text-size range.

### C07 · Profile transcript equality alongside rendering

`TurnView.==` compares a growing answer, sources and findings on the coalescer's 10 Hz delivery path. Profile equality separately from MarkdownBody reparsing the whole answer on each publish and ComposerView.height(for:) constructing a fresh TextKit stack (A20/S14). Before narrowing the comparison, test an unchanged-length answer correction, newly arrived evidence, notices and findings. Each can change the visible row without a stage transition.

For large-library matching use R06's fixture. For session retention use A83. These measure different costs and need separate before/after measurements.

### L01 · The composer is marked dirty ten times a second while an answer streams

Performance — nice-to-have

`ComposerView.updateNSView` ends with an unconditional `textView.needsDisplay = true`
(`Vervellum/Views/ComposerView.swift`). The composer representable is rebuilt on every
publish from `PanelRootView`, and the coalescer publishes at about 10 Hz while an answer
streams, so the text view is told to redraw itself ten times a second even when its
text, font and selection have not changed. The two assignments that can actually
change its contents (`string` and `font`) already invalidate it.

Suggested fix: delete the line, or guard it behind the same "did anything change"
condition as the text and font writes. Profile a long answer before and after; the win
is small but it is free, and the composer is on the hottest path in the panel.

Accept: the composer still redraws on text, font, selection and placeholder changes;
no visible difference.

### L02 · `PLAN.md`'s known limits and the README dependency bullet contradict the code

Documentation — nice-to-have

`PLAN.md` §8 still says "**One provider each.**" and "**No page fetching.** Vervellum
never retrieves a source's full text." Both are false: the app has multi-provider model
chains, search fan-out across engines, and page reading is a default-on feature with
three modes. `README.md` says "no third-party dependencies" in the same bullet that
names the Updraft and Keycap packages; `AGENTS.md` says those two first-party packages
are the only exception.

Suggested fix: rewrite §8's stale bullets to match the code and qualify the README
bullet. State what is implemented, never what is aspirational.

Accept: a reader comparing `PLAN.md` §8 and `README.md` to the code finds no
contradiction.

### L03 · Attachment text capping re-measures the whole payload per cut

Performance — nice-to-have

`ResearchContext.cappingAttachmentText` calls `measure(capped)` — a full JSON
serialization of the payload — on every loop iteration, and the loop runs once per
character removed. A four-file payload at the 60 KB cap is a few hundred serializations.
It is once per turn, not on a hot path, so this is a note rather than a redesign.

Suggested fix: track the payload's measured size as entries are cut, or compute the cut
from the entry sizes already known. Keep the visible `\n[…]` marker and the `changed`
flag.

Accept: the same payloads cap to the same bytes; the `attachmentTrimmed` notice still
fires exactly when something was cut.

### L05 · Copy a finding's citations from its chip

Novel, delightful, or quirky — nice-to-have

The findings chip already names its sources. Copying `[3, 7]` (or the source titles)
would let a reader paste the provenance into an email or a notes app without opening the
panel's Copy, which carries the whole answer.

Suggested fix: a small copy affordance on the chip, or a ⌘-click, writing the citation
list to the pasteboard. Reuse the existing pasteboard helper; no new format.

Accept: the copied text is exactly the cited numbers; no answer text is copied by
accident.

## Codex pass 2026-11-21 (second)

### V01 · Surface a failed thread write

Bugs — nice-to-have

Before #242, `ThreadArchive.writeNow` caught every write and rotation error and
wrote one line to stderr without setting `readFailure` or `eraseFailure`, so
`scheduleSave`'s gate kept believing the last save succeeded and Settings kept
showing history as healthy. A full disk, a read-only folder or a permission
regression is exactly when the user needs to know their threads are not being kept.
A14 covers backup rotation and concurrent erase/flush; this is the primary write
path.

#242 resolves it: `saveFailure` and `backupFailure` are recorded in Vervellum's own
words, a failed write keeps its snapshot pending for a real retry, and Settings
shows one storage warning with a **Try Again** button.

Accept: a forced write failure reaches the UI in Vervellum's own words; a later
successful save clears it; no path or foreign error text is shown.

Where: `Sources/VervellumKit/Core/Store/ThreadArchive.swift:391–420`;
`Vervellum/Store/ThreadStore.swift` (`eraseFailure`). Effort: half a day.

### V02 · Time `ResearchTrace.stage` with the injected clock

General issues — nice-to-have

#237 landed the monotonic stage clock: `ResearchTrace` reads
`ProcessInfo.processInfo.systemUptime` through an injected closure, so a mid-turn
wall-clock adjustment cannot produce a negative or inflated duration, and
`stage`, `elapsed` and the completion logs all use it. What remains is the fixture
test: no case pins deterministic per-stage durations.

Suggested fix: add a fixture-clock test that predicts each stage duration.

Accept: a fixture clock produces deterministic stage durations; live behaviour is
unchanged.

Where: `Sources/VervellumKit/Core/Research/ResearchTrace.swift:33–45`. Effort: under
one hour.

## Mistral Vibe pass 2026-11-21

Reviewed against `origin/main` at `1ed52ba`. Full write-up with method and the
"genuinely good" list is in `tmp.md`; three helper deep-reads (core pipeline,
store/text, macOS views/settings) were merged into it. Findings below were
cross-checked against the entries above; existing IDs are cited instead of
duplicating them.

### Implemented in this pass (merged, closed or superseded)

- #230 `review/larger-header-hit-areas` (merged): header-button hit target grown
  from the 20×18 glyph frame to 26×26 by padding the button's real frame
  (pad → `contentShape(Rectangle())` → inverse pad), derived from
  `PanelTheme.Space.small / 2` so neighbours never overlap; `PanelHeaderViewTests`.
  Covers the target-size half of C06.
- #239 `review/thread-scroll-shortcuts` (merged): ⌘↑/⌘↓ scroll the thread to
  top/bottom; while the composer holds text they stay with the composer
  (`performKeyEquivalent` → new `PanelCommand.scrollToTop/scrollToBottom`, boxed
  `ScrollViewReader` proxy, top anchor); help text; `PanelCommandTests`. Slice of
  A65.
- #241 `review/redactor-case-insensitive-scheme` (merged): `SecretRedactor.urlUserInfo`
  scheme class is `(?i)`, so `HTTPS://u:p@host` is redacted. Redactor slice adjacent
  to A63.
- #244 `review/composer-whitespace-consistency` (merged): `ComposerCommand.parse`
  and `commandWord` share one `whitespace` set / `isWhitespace(_:)` (U+200B diverged).
- #246 `review/about-version-string` (closed refuted): the pinned updater returns a
  non-optional String, so the About pane never showed `Optional("0.3.1")`; the
  finding is retired.
- #250 `review/citation-regex-unbounded-digits` (closed; work landed in #245):
  citation pattern is `\d+`, so `[1000]` renders as a chip and is flagged
  out-of-range instead of passing as plain text; #245 treats markers made only of
  plausible years (1500 to 2100) as prose and caps range expansion.
- #251 `review/strip-hostile-source-fields` (merged): `HostileText.stripped` applied to
  `publishedAt` and to `linkTitle` (whose path percent-decodes RLO overrides).
- #253 `review/theme-restyle-open-thread` (merged): `TurnView` carries and compares the
  palette, `MarkdownBody` passes font/colour explicitly to every `MarkdownText`,
  and `AnswerTextView` refreshes `linkTextAttributes` only when the accent moved;
  the open thread restyles live on a theme change.

### A87 · Re-throw non-parse provider failures in the agent loop

Bugs — important

`ResearchRunner.swift:1229` wraps the follow-up call in `try?`, so a total provider
outage becomes "no usable sources" and the blame lands on the question. Only parse
failures should degrade to a skip.

Suggested fix: catch `ResearchError` and re-throw unless it is the parse case;
keep the soft path for genuinely empty evidence.

Accept: a provider outage surfaces as a provider error, not as
"the question found nothing".

Where: `Sources/VervellumKit/Core/Research/ResearchRunner.swift:1229`. Effort:
under one hour.

### A88 · Report `contextTrimmed` on deep follow-up and regather payloads

Bugs — important

The answer-stage `assemble` reports trimming, but the deep follow-up, regather and
assessment payloads (`ResearchRunner.swift:1030,1225,1636`) can drop history
without the `contextTrimmed` notice — against the never-truncate-silently rule
(A07's contract).

Suggested fix: emit the notice after every `assemble`, not just the answer stage.

Accept: any payload that dropped turns carries the notice in the turn/transcript.

Where: `Sources/VervellumKit/Core/Research/ResearchRunner.swift:1030,1225,1636`.
Effort: under one hour.

### A89 · Measure `fixedContent` per stage, not the empty reading block

Bugs — nice-to-have

`ResearchRunner.swift:585` / `ResearchContext.swift:235`: the answer and assessment
payloads measure `fixedContent` against reading/`searches_run` blocks that are
empty at that point, so a long reading can push the assessment past the cap and
fail soft instead of trimming history first.

Suggested fix: measure the real per-stage blocks (sources actually included).

Accept: a long-reading thread trims history with a notice before the assessment
fails soft.

Where: `Sources/VervellumKit/Core/Research/ResearchRunner.swift:585`;
`ResearchContext.swift:235`. Effort: half a day.

### A90 · Treat an empty `searchProfiles` as not ready

Bugs — important

`ProviderSettings.problems` (`ProviderSettings.swift:650,675`) never checks
`searchProfiles.isEmpty`, so readiness says "ready" while the runner throws "no
search provider configured".

Suggested fix: add the empty-list case to `problems` with a settings deep-link.

Accept: Settings shows "no search provider" instead of "ready" when the list is
empty but present.

Where: `Sources/VervellumKit/Core/Providers/ProviderSettings.swift:650,675`.
Effort: under one hour.

### A91 · Verify a gateway's completion signal before accepting a missing finish reason

Some local gateways reportedly omit `finish_reason` on successful answers. The earlier proposal to accept nil unconditionally conflicts with the explicit-completion contract in PR-REVIEW.md and the partial-stream fixtures. Capture a content-free fixture for the specific gateway and identify a documented positive completion signal. Evaluate compatibility only for that response shape. Pair the successful fixture with a truncated response ending on the same last content token, an idle disconnect and a length-limited answer. Preserve partial prose and its interruption notice whenever the two outcomes are indistinguishable.

Where: Sources/VervellumKit/Core/Research/ChatCompletionsClient.swift, checkFinishReason. Earlier estimate for the narrow compatibility change was under one hour.

### A92 · Reject malformed tool-call arguments

Bugs — nice-to-have

`ResponseParsers.swift:72`: a present-but-not-a-dictionary `arguments` value falls
back to the raw entry instead of failing, so a malformed call can reach the
planner as garbage.

Suggested fix: throw invalid-plan for a non-dict `arguments`.

Accept: a malformed arguments fixture is rejected, not passed through.

Where: `Sources/VervellumKit/Core/Research/ResponseParsers.swift:72`. Effort:
under one hour.

### A93 · Never surface foreign error text from the credential commit

Bugs — important (security)

`ProviderCredentialCommit.swift:66`: `secretWriteAfterCommit` appends
`error.localizedDescription` to the user-facing message. A foreign (OS/keychain)
error string can carry paths or account details into the UI.

Suggested fix: a fixed sentence naming the account/provider only; details stay in
logs.

Accept: a forced secret-store failure shows Vervellum's own words only; no
`localizedDescription` reaches any view.

Where: `Sources/VervellumKit/Core/Providers/ProviderCredentialCommit.swift:66`.
Effort: under one hour.

### A94 · Guard `eraseEverything` in read-only archives

Bugs — important

`ThreadArchive.swift:261`: `eraseEverything()` has no `isReadOnly` guard, so the
history toggle can delete a newer-version document and the archive stays read-only
forever. Overlaps A12/A14 — coordinate with them.

Suggested fix: refuse erase while read-only, with the same sanitized explanation
A12 proposes for the UI.

Accept: a read-only archive cannot be erased from the panel; the refusal is
explained in Vervellum's words.

Where: `Sources/VervellumKit/Core/Store/ThreadArchive.swift:261`. Effort: under
one hour.

### A95 · Don't let the launch trim delete attachments of recoverable threads

Bugs — important (data loss)

`ThreadArchive.swift:206` + `AttachmentStore.swift:194`: lowering the thread limit
trims in memory only, but the launch sweep deletes the trimmed threads' attachments
while the threads themselves come back on relaunch — pictures vanish from threads
that are still shown.

Suggested fix: sweep only attachments of threads that are gone from the archive
after the trim is persisted, or keep the grace window until the trim is committed.

Accept: lowering the limit never deletes pictures of threads that still exist.

Where: `Sources/VervellumKit/Core/Store/ThreadArchive.swift:206`;
`AttachmentStore.swift:194`. Effort: half a day.

### A96 · Distinguish an absent provider list from an empty one

Bugs — nice-to-have

`CorePreferences.swift:243`: a present-but-empty provider list decodes as "no
list", so deleting the last provider resurrects the defaults on relaunch.

Suggested fix: distinguish key absence (defaults) from `[]` (explicitly none).

Accept: an explicitly emptied provider list stays empty across relaunch.

Where: `Sources/VervellumKit/Core/CorePreferences.swift:243`. Effort: under one
hour.

### A97 · Don't restore activation on Settings close when the app wasn't active

Bugs — nice-to-have

`SettingsWindowController.swift:94`: `windowWillClose` restores activation
unconditionally; `PanelController` guards with `NSApp.isActive`. Match it (related
to A77).

Suggested fix: guard the activation restore the same way.

Accept: closing Settings while the app is inactive does not steal activation.

Where: `Vervellum/Settings/SettingsWindowController.swift:94`. Effort: under one
hour.

### A98 · Don't pin the current appearance when switching Automatic → explicit

Visual — nice-to-have

`AppearanceView.swift:299`: the fallback resolves the semantic colour against the
*current* appearance and stores it, so ticking Text on in Dark Mode pins white text
after a later switch to Light.

Suggested fix: store the semantic choice, resolve at render time; or resolve
against the effective appearance on every change.

Accept: Automatic → explicit never freezes a literal colour that later mode
switches contradict.

Where: `Vervellum/Settings/AppearanceView.swift:299`. Effort: half a day.

### A99 · Keep the source popover open across streamed replacements

Visual / usability — nice-to-have

`AnswerTextView.swift:101`: the popover closes on every streamed storage swap
under a resting pointer.

Suggested fix: re-evaluate the chip under the last pointer location after each
swap instead of closing.

Accept: a streaming answer does not dismiss an open source preview.

Where: `Vervellum/Views/AnswerTextView.swift:101`. Effort: half a day.

### N15 · Give the providers model menu unambiguous identity

Bugs — nice-to-have

`ProvidersView.swift:342`: `ForEach(models, id: \.self)` — duplicate aliases from
an endpoint make identity ambiguous.

Suggested fix: enumerated ids (`id: \.offset`).

Accept: a model list with duplicate names renders and selects correctly.

Where: `Vervellum/Settings/ProvidersView.swift:342`. Effort: under one hour.

### N16 · Cancel model-list tasks when the pane disappears

Bugs — nice-to-have

`ProvidersView.swift:410`: model-list tasks can write state after the pane is
gone. Related to A18b (unsaved provider edits).

Suggested fix: cancel on `onDisappear` as well as on replace.

Accept: no state write lands after the pane is gone.

Where: `Vervellum/Settings/ProvidersView.swift:410`. Effort: under one hour.

### N17 · Line-limit the code-block language label

Visual — nice-to-have

`MarkdownText.swift:405`: a long fence info string grows the code-block header.

Suggested fix: `.lineLimit(1)` + truncation.

Accept: a 200-character info string renders one truncated line.

Where: `Vervellum/Views/MarkdownText.swift:405`. Effort: minutes.

### N18 · Rebuild the sources-by-URL index only when sources change

Performance — nice-to-have

`AnswerTextView.swift:69`: `sourcesByURL` is rebuilt on every streamed chunk.

Suggested fix: memoize on `sources` identity/equality.

Accept: streaming publishes no longer rebuild the index per chunk.

Where: `Vervellum/Views/AnswerTextView.swift:69`. Effort: under one hour.

### N19 · Track the citation substitution cursor

Performance — nice-to-have

`MarkdownText.swift:316`: each citation does `range(of:)` from the start of the
block — O(n·m) over a long answer. Related to A20/C07 (re-parse per chunk).

Suggested fix: scan once, advancing a cursor past each substitution.

Accept: a 50-citation answer substitutes in one pass.

Where: `Vervellum/Views/MarkdownText.swift:316`. Effort: under one hour.

### N20 · Pin and cache the relative-date formatter

General — nice-to-have

`Formatting.swift:44`: `relativeDate` uses an unpinned `DateFormatter` (a
non-Gregorian locale yields a Buddhist year) and allocates one per row.

Suggested fix: pin the calendar only, keep the user's locale, and cache behind a
lock.

Accept: a non-Gregorian locale renders Gregorian years; no per-row allocation.

Where: `Sources/VervellumKit/Core/Text/Formatting.swift:44` (or the macOS-side
equivalent). Effort: under one hour.

### N21 · Remove the original filename in the attachment sweep on Linux

Bugs — nice-to-have (Linux)

`AttachmentStore.swift:231`: the sweep parses `UUID(uuidString:)` but removes
`url(for: id)` (the canonical lowercase form), so uppercase-UUID filenames survive
on Linux filesystems.

Suggested fix: remove the directory entry's original name.

Accept: an uppercase-UUID attachment file is swept on Linux.

Where: `Sources/VervellumKit/Core/Store/AttachmentStore.swift:231`. Effort:
under one hour.

### N22 · Reject wrong JSON types in the settings store

Bugs — nice-to-have

`SettingsStore.swift:71,67`: `{"keptThreads": true}` bridges to the number 10 via
Any bridging.

Suggested fix: type-check before casting; ignore or coerce explicitly.

Accept: a bool where a number is expected is rejected, not bridged to 10.

Where: `Sources/VervellumKit/Core/SettingsStore.swift:67,71`. Effort: under one
hour.

### N23 · Make `removeAll` delete only attachment files

Bugs — nice-to-have

`AttachmentStore.swift:204`: erase removes anything in the directory, not just
UUID-named attachment files.

Suggested fix: skip entries that are not attachment filenames.

Accept: a foreign file dropped in the attachments directory survives erase.

Where: `Sources/VervellumKit/Core/Store/AttachmentStore.swift:204`. Effort:
under one hour.

### N24 · Don't trust launch-time trustworthiness for backup rotation

Bugs — nice-to-have

`ThreadArchive.swift:376`: rotation trusts that the primary was trustworthy at
launch, so an externally replaced primary is copied over the good `.bak`.
Overlaps A14.

Suggested fix: re-verify the primary before rotating it into the backup slot.

Accept: a tampered primary never overwrites the last good backup.

Where: `Sources/VervellumKit/Core/Store/ThreadArchive.swift:376`. Effort: half a
day.

### D01 · Keyboard citation peek with labelled chips

Delight / accessibility — nice-to-have

Tab into the answer, arrows across citation chips, Return presents the same
`SourcePreview` the pointer gets; chips get accessibility labels ("Source 1, title").
Closes the VoiceOver gap found in review. Related: N13, A64, A66.

Accept: every citation is reachable and readable without a pointer.

Where: `Vervellum/Views/AnswerTextView.swift`, `MarkdownText.swift` chip view.
Effort: one day.

Linux pass 2027-01-02: GTK labels already expose source number, title, domain,
date and page-read/search-summary status in a hover tooltip. Provide the same
facts to keyboard and AT-SPI users, and add a decisive snippet only where it
fits. Verify that each link can be enumerated and activated without a pointer;
otherwise add adjacent Open source and Ask follow-up actions. Refused URLs must
still never reach GTK's default URI handler.

### D02 · Cross-highlight citations and source rows

Delight — nice-to-have

Hovering `[7]` underlines source row 7; hovering a row highlights its chips in the
answer. Pure view state, Reduce-Motion safe.

Accept: both directions highlight; no layout shift.

Linux pass 2027-01-02: a Cited / Page read / All source filter or a jump from a
claim to its first source would expose the evidence relationship without a new
decorative panel. Keep all sources available and preserve their numbers.

Where: `Vervellum/Views/AnswerTextView.swift`, source list view. Effort: half a day.

### D03 · Answer-footer micro-metrics

Delight — nice-to-have

Word count, reading time and citation count next to the model name — a pure
function over `turn.answer`/`turn.sources`, testable in `Formatting`.

Accept: metrics update on stream completion; pure function unit-tested.

Linux pass 2027-01-02: consider a copyable research receipt with question,
level, model, duration, searches, pages read, cited count and limitations.
Every value must come from recorded turn state; never invent metrics or add a
celebratory badge.

Where: `Vervellum/Views/TurnView.swift` footer; `Formatting`. Effort: half a day.

### D04 · Copy-the-question affordance

Delight — nice-to-have

A hover copy button on each question row, complementing Copy-answer. Related: A36.

Accept: one click copies the question; confirmation matches A36's tone.

Where: `Vervellum/Views/TurnView.swift` question row. Effort: under one hour.

### D05 · Status-item pulse when a detached run finishes

Delight — nice-to-have (macOS)

A one-shot status-item pulse when a run finishes while the panel is hidden — the
macOS half of A36e.

Accept: a detached run's completion is visible from the menu bar once.

Where: `Vervellum/App/` status item + `ResearchPanel` completion hook. Effort:
half a day.

### D06 · Inline live theme mock in Appearance

Delight — nice-to-have

A small flat-fill panel preview in Appearance animating live with the sliders —
never nested glass, honouring Reduce Transparency.

Accept: the mock reflects accent/text-size immediately; flat under Reduce
Transparency.

Where: `Vervellum/Settings/AppearanceView.swift`. Effort: one day.

### D07 · Source provenance chips

Delight — nice-to-have

Show which planned query/round produced each source — the data is already in
`PlannedSearch`/`Source`.

Accept: each source row names its producing query; pure mapping, testable.

Where: source list view; `Sources/VervellumKit/Core/Research/` plan model.
Effort: one day.

### D08 · "Not settled" section with one-click re-ask

Delight — nice-to-have

Surface `insufficient` findings as a "Not settled" section with a one-click re-ask
of that sub-question.

Accept: an insufficient finding is re-askable in one click; the new turn links
back.

Where: findings disclosure in `TurnView`; runner follow-up path. Effort: one day.

## Verification gaps

Verification gaps noted by this pass: static review cannot confirm Liquid Glass on
macOS 26, real VoiceOver order, IME composition, frame times on long threads or
full-screen placement; CI (macOS + Linux + automated GLM review) is the gate and GUI
QA remains manual.


## Mistral Vibe pass 2026-11-21 (second, worktree 0jlhruyq)

Reviewed against `origin/main` at `fc5da67` — a full read of the macOS app, panel,
store, settings window and shared Core, plus four delegated read-only review passes
(macOS views; settings/keychain/pasteboard; panel/engine/store; networking and the
research pipeline). The full write-up with method, per-entry locations and
confidence is in `tmp.md`; findings below were cross-checked against the entries
above and existing IDs are cited instead of duplicating them. Concurrent branches
and other agents' PRs were not inspected during this review.

### Implemented in this pass (merged, closed or superseded)

- #258 `vibe-0jlhruyq/preview-ownership` (closed; work landed in #215):
  `show(takingFocus: true)` clears `isPreviewing`, so a user-summoned panel is no
  longer hidden when Settings closes.
- #259 `vibe-0jlhruyq/sweep-gating` (merged): attachment sweeps gate on the archive
  being writable (`!isReadOnly`, `eraseFailure == nil`); regression test in
  `AttachmentFlowTests` (fails without the fix).
- #260 `vibe-0jlhruyq/dragged-position` (merged): an open panel is re-placed only
  when side/width/height actually changed, not on any preference write.
- #261 `vibe-0jlhruyq/first-launch-no-focus` (merged): the first-launch panel is
  shown without taking focus.
- #262 `vibe-0jlhruyq/composer-theme-font` (merged): the composer, placeholder and
  height measurement use `PanelTheme.NativeFont.at`, so theme font designs reach
  the typed text.
- #263 `vibe-0jlhruyq/caret-reduce-motion` (closed; work landed in #214):
  `StreamingCaret` holds a steady opacity under Reduce Motion and resumes blinking
  if the setting is switched off mid-stream; pure opacity function pinned in
  `PanelMotionTests`.
- #264 `vibe-0jlhruyq/followups-offset-ids` (merged): follow-up rows are identified
  by offset, not by the model-written string.
- #265 `vibe-0jlhruyq/markdown-body-equatable` (closed; measured no gain, slice of
  A20 not implemented): 2 body evaluations in 11 updates with and without it, so
  `MarkdownBody` is not Equatable and the work stays open.
- #266 `vibe-0jlhruyq/jpeg-pasteboard` (merged): JPEG clipboard images and drags are
  accepted as-is and named off the sniffed bytes (`.jpg`), via a new
  `AttachmentIntake.name(forPastedImage:sniffing:)`.
- #267 `vibe-0jlhruyq/delete-all-wording` (merged): the Delete All confirmation names
  the stored attachment bytes too.
- #268 `vibe-0jlhruyq/providers-close-reset` (merged): the providers pane reloads on
  `.vervellumSettingsDidClose`, so typed keys, an armed Clear and a stale status do
  not survive close/reopen.
- #269 `vibe-0jlhruyq/deep-followup-json-only` (merged): `ResearchPrompts.deepFollowUp`
  ends in `\(jsonOnly)` like the other four JSON prompts; pinned by
  `ResearchPromptsTests`.
- #270 `vibe-0jlhruyq/searxng-cheap-budget` (merged): SearXNG searches carry a 30 s
  budget on both clocks (the SearXNG half of A22; annotated in place above).

### A100 · The MCP page reader has no per-page deadline

Bugs — important

`ReaderMCPClient.read` loops over sources calling `session.callTool`, whose deadline
defaults to the transport's 600 s; `DirectPageReader` bounds each page at 12 s, the
reader path has no equivalent. Up to 8 pages per deep turn can hold a turn for ~80
minutes on a stalled reader service, with no visible "hung" vs "slow" distinction.

Suggested fix: thread a `deadline` through `MCPSession.call`/`callTool` (or a
`read(_:within:)` requirement on `PageReading`), budget per batch by subtracting
elapsed time across the loop, sized near `DirectPageReader`'s per-page bound. Pure
Foundation/Dispatch. Where: ReaderMCPClient.swift:68-84, MCPSession.swift:100-102,
HTTPTransporting.swift:63-69. Effort: S-M.

### A101 · Reader plain text is mangled by the HTML extractor

Bugs — important

`ReaderMCPClient.pageText` always runs `HTMLTextExtractor.text(from:)`, so a reader
returning plain text containing code (`a < b`, `<div>`, `&amp;`, `&#169;`) gets tags
stripped and entities decoded before becoming evidence — lossy on the path whose
purpose is fidelity. Suggested fix: detect markup vs plain text and add a lossless
plain-text mode (only `HostileText.stripped` + whitespace normalization + the length
cap); pure and unit-testable. Where: ReaderMCPClient.swift:138-146,
HTMLTextExtractor.swift:238-303. Effort: S-M.

### A102 · Page reading fails open on a missing Content-Type

Bugs — important

`PageReader` accepts an empty Content-Type and its decode falls back to Latin-1,
which cannot fail, so a host serving binary without a type has its bytes decoded into
"page text". Suggested fix: fail closed on an absent type, or reject decoded text
containing NUL / a high control-character ratio (mirror `Attachment.text(from:)`).
Where: PageReader.swift:201-207, 459-475. Effort: S.

### A103 · Unbounded model-written metadata can fail a healthy turn

Bugs — important

`purpose`, `displayQuery`, `reading`, `subquestions`, `claim`, `reasoning` and
`followups` enter later payloads uncapped; `encodeUserContent` hard-fails past
`maxCharacters` with the non-retryable `invalidContext`, so one verbose model reply
kills an otherwise healthy turn at the answer or revision stage, blamed on the
question. Suggested fix: cap each value where it enters a payload
(`PlanParser`/`AssessmentParser`, `searches_run` total) and raise the existing
`contextTrimmed` notice when a cap fires. Related A06. Where: ResearchRunner.swift:729-735,
ResearchModels.swift:78-90, ResponseParsers.swift:52-95, 220-260. Effort: M.

### A104 · `noPagesRead` can be suppressed by reads for trimmed-away sources

Bugs — important

`alreadyRead` is derived from `plannedReads` before the evidence trim, so a page read
for a source the trim drops still counts and the "no page could be read" notice stays
silent on a snippets-only turn. Suggested fix: derive from the final kept sources
(`sources.filter { $0.wasRead }.count`) or prune `plannedReads` to kept numbers.
Where: ResearchRunner.swift:646, 678, 690. Effort: S.

### A105 · Historic `unsettled` findings describe the draft, not the revised answer

Bugs — important

When a revision landed, history carries the revised answer but findings that graded
the draft, so a follow-up can be answered against claims about prose the model never
saw. Suggested fix: include the shortened, citation-stripped draft beside the revised
answer in `historyEntry`, or mark `unsettled` as grading the draft. Where:
ResearchContext.swift:136-140, ResearchModels.swift (`draftAnswer`). Effort: S-M.

### A106 · A failed turn records a model that never produced an answer

Bugs — important

`ResearchSession.start` sets `turn.model` up front; `recordAnsweringModel` overwrites
only on success, so a turn that failed during planning keeps the configured name next
to an error, contradicting the field's documentation. Suggested fix: leave `model`
empty until `recordAnsweringModel` runs. Where: ResearchSession.swift:259. Effort: S.

### A107 · The revision payload can exceed the context ceiling for long answers

Bugs — important

`answerContextReserve` (20 000) covers the assessment payload only; `revise` sends
answer + evidence + reading + findings, so the longest answers — the ones most worth
correcting — fail with `revisionUnavailable`. Suggested fix: reserve for the answer
in the revision payload too (drop lowest-ranked evidence for that call only), or state
the limit in the notice. Related A06. Where: ResearchContext.swift:39,
ResearchRunner.swift:2039-2075. Effort: M.

### A108 · The reader endpoint is never validated in Settings readiness

Bugs — important

`ProviderSettings.problems` checks the model endpoint and the search provider but
never `readerEndpoint` when `pageReading == .reader`; a typo surfaces mid-turn as a
vague notice, repeatedly. Suggested fix: validate `readerEndpoint` (and require the
reader key) in `problems`, plumb a `hasReaderKey` parameter. Where:
ProviderSettings.swift:650-709, 417-420. Effort: S-M.

### A109 · Every streamed delta copies the whole answer

Performance problems, stuttering, and jank — important

`update` copies the turn and `turn.answer += chunk` copy-on-writes the entire answer
per delta — quadratic over a long stream — plus a full-turn `Equatable` per chunk in
the coalescer. Suggested fix: a delta fast path mutating stored state directly, with
the coalescer owning the publish cadence. Where: ResearchRunner.swift:319-325, 1851.
Effort: M.

### A110 · History assembly runs the full forbidden-link scanner for nothing

Performance problems, stuttering, and jank — important

`withoutCitationMarkers` calls `CitationValidator.validate` (eleven regexes plus a
markdown-link walk) and uses only `.spans`, once per historic turn per `assemble`.
Suggested fix: a spans-only scope/helper in `CitationValidator`. Where:
ResearchContext.swift:211-219, CitationValidator.swift:46-49. Effort: S.

### A111 · History is re-summarized from scratch on every model call

Performance problems, stuttering, and jank — important

Each `assemble` re-parses markdown, re-parses URLs and re-encodes JSON for every
completed turn, at every stage of every round. Suggested fix: cache per-turn summaries
keyed by turn id, invalidated on mutation, keeping the drop-oldest budget arithmetic
in `assemble`. Where: ResearchContext.swift:74-160. Effort: M.

### A112 · The MCP reader handshakes once per read batch

Performance problems, stuttering, and jank — important

`readLinkedPages`, `performReads` and `readPlannedPages` each build a fresh reader
and `connect()` (three round trips) — at least three handshakes per deep turn, plus
`tools/list` per turn in `SearchMCPClient`. Suggested fix: one connected reader per
turn (keyed by the endpoint), or a short turn-scoped cache; never persist a session
id. Where: ResearchRunner.swift:2312, 2518-2527; SearchMCPClient.swift:65-75. Effort: M.

### A113 · Streaming republishes `ThreadStore.library` at snapshot rate

Performance problems, stuttering, and jank — important

Every save calls `archive.onChange`, which assigns the `@Published library` that
`PanelRootView` observes, so the whole panel body re-evaluates at the coalesced
stream rate (~10 Hz) even with history closed. Suggested fix: move the library mirror
into a nested `ObservableObject` observed only by `HistoryView`. Where:
ThreadStore.swift:14, 70-77; ResearchEngine.swift:203-215; PanelRootView.swift:23.
Adjacent A20/N03. Effort: M.

### A114 · `HTMLTextExtractor` runs nine whole-document regex passes plus a greedy match

Performance problems, stuttering, and jank — important

One `NSRegularExpression` per never-prose name over up to 800 KB, then a greedy
`(.*)` article match with `dotMatchesLineSeparators`. Suggested fix: measure first;
combine the never-prose names into one alternation and/or replace the greedy article
match with the existing linear helpers. Where: HTMLTextExtractor.swift:61-223.
Effort: M.

### A115 · Read targeting is recomputed and re-logged per source per pass

Performance problems, stuttering, and jank — important

`readableTargets` re-parses and re-logs every source on every round, and
`readPlannedPages` matches requests with `numbers.contains` (O(n·m)). Suggested fix:
compute the readable set once per source-list rebuild and use a `Set<Int>`. Where:
ResearchRunner.swift:2460-2518. Effort: S.

### A116 · Attachment intake is synchronous multi-megabyte I/O with no async form

Performance problems, stuttering, and jank — important

Core's `AttachmentIntake.read` does all file reads synchronously and both front ends
call it from UI-adjacent paths; the macOS pasteboard additionally re-encodes TIFF and
reads up to 16 MiB files mid-gesture. The write/read of stored bytes at submit/retry
is C04. Suggested fix: add an async intake entry point that performs the reads off the
calling actor, keeping the pure policy unchanged. Where: AttachmentIntake.swift:104-220;
PasteboardIntake.swift:195-205. Effort: M.

### A117 · The progress label says "Searching the web · N of N" while pages are read

Bugs — important

With all searches complete and pages outstanding, `runningProgressLabel` falls
through to the finished-search label; a link-only plan shows the bare stage label for
the whole read. Suggested fix: label "Reading pages · N of M" from
`pagesAttempted`/`pagesRead` when the search stage is done; keep it a computed label
(no new stage case — old builds must still decode). Where: ResearchModels.swift:609-640.
Effort: S.

### A118 · The Shortcuts pane never records the selection grant

Bugs — important

`SelectedTextReader.rememberGrant()` is not called from the Shortcuts pane, so the
row cannot distinguish "never granted" from "reset by an update"
(`grantWasRevoked()` is only used in the summon alert). Suggested fix: call
`rememberGrant()` from the pane and use `grantWasRevoked()` in the row. Where:
ShortcutsView.swift:155. Adjacent A45. Effort: S.

### N25 · Decide the popover policy on the non-activating panel

UX and accessibility — nice-to-have

The citation hover preview uses SwiftUI `.popover` (MarkdownText.swift:142) while
`PanelRootView` deliberately avoids popovers on the panel. Either popovers are safe
there (then the level-picker comment overstates the risk) or they are not (then
citation previews break over full-screen apps). Adjacent A99. Effort: S (decision +
verification in a full-screen Space).

### N26 · Copy-link on source rows; snippet in the accessibility value

UX and accessibility — nice-to-have

Source rows open the URL on click with only a hover tooltip, and the hover-only
snippet is invisible to keyboard and VoiceOver. Suggested fix: a hover copy-link
affordance and `accessibilityValue` carrying the snippet/caveat. Where:
SourcesView.swift:178-197. Row stability itself is A25. Effort: S.

### N27 · Autocorrection off on the endpoint fields

UX and accessibility — nice-to-have

The model and reader endpoint TextFields lack `.autocorrectionDisabled(true)` (the
search endpoint has it). Where: ProvidersView.swift:236, 178. Effort: XS.

### N28 · Reveal toggle for the typed key entry only

UX and accessibility — nice-to-have

A typed key cannot be inspected, and a save that fails after the fixed slot was
deleted leaves the field's text gone. Suggested fix: reveal only the typed entry,
never the stored secret. Where: ProvidersView.swift:537-545, 620-630. The Test
action is A55. Effort: S.

### N29 · Settings as a NavigationSplitView sidebar

Visual issues and layout problems — nice-to-have

Five panes in a 560×520 TabView read as an iOS-style window; macOS System Settings
uses a sidebar. Suggested fix: `NavigationSplitView` with symbol + title rows, no
behavioural change. Where: SettingsView.swift:18-35. Effort: M.

### N30 · Preview panel on the opposite edge from the Settings window

Visual issues and layout problems — nice-to-have

The Settings live-preview panel can cover the Settings window it is meant to be
watched from. Suggested fix: place the preview on the opposite screen edge.
Effort: S.

### N31 · Middle-truncate the header title

Visual issues and layout problems — nice-to-have

Long thread titles lose their beginning under `.tail`; middle truncation reads better
for questions. Where: PanelHeaderView. Effort: XS.

### N32 · Respect the pinned-to-bottom flag when a turn is added

UX and accessibility — nice-to-have

The answer-change scroll checks `isPinnedToBottom` but the turn-count handler scrolls
unconditionally, so a retry while scrolled up yanks the view down. Where:
PanelRootView turn-count `onChange`. Effort: XS.

### N33 · Say "Saved." before the problems list; clear the status on edit

UX and accessibility — nice-to-have

A save-with-problems status shows only the problem text, never "Saved.", and is not
cleared when a field changes. Where: ProvidersView.swift:702-706. Effort: XS.

### N34 · Save is the window's default action while a Clear can be armed

Bugs — nice-to-have

`Button("Save").keyboardShortcut(.defaultAction)` means Return in a field can commit
an armed key Clear. Suggested fix: drop the default-action shortcut or guard commit
while a Clear is armed. Where: ProvidersView.swift:202. Effort: XS.

### N35 · Give the disabled Ask button a reason when the draft is blank

UX and accessibility — nice-to-have

`askDisabledHelp` returns nil for a plain blank draft, so VoiceOver hears only "Ask,
dimmed". Suggested fix: "Type a question to ask" as help/hint. Where:
PanelRootView.swift:496-499, 545-551. Effort: XS.

### N36 · Re-ask a turn at a different level

Missing features — nice-to-have

"Ask again" always retries at the stored level. Suggested fix: an "Ask again ▸" menu
with the four levels on the turn footer. Where: ResearchSession.retry, TurnView
footer. (D08 is the "not settled" re-ask — different.) Effort: S.

### N37 · Quote the selected answer passage into a follow-up

Missing features — nice-to-have

The answer prose is selectable and the composer-seed notification path exists with
redaction metadata; there is no gesture that turns a selected sentence into a
follow-up. Suggested fix: a context-menu item / `PanelCommand` posting the seed
notification with the selected substring; submission stays explicit. Where:
TurnView.swift:186-205, PanelRootView.swift:200-215. Effort: M.

### D10 · Live evidence-budget meter in the panel header

Delight — nice-to-have

"12/18 sources · 3/5 pages · 70k chars" derived from existing turn fields makes the
level choice legible and turns an invisible constant into a visible spend. Where:
ResearchRunner.swift:690-710 (droppedSources, withheldPageText, pagesRead/Attempted);
render in ProcessTrailView. Effort: M.

### D11 · Draft-vs-revised diff toggle

Delight — nice-to-have

A pure line/word diff over `draftAnswer` vs `answer`, rendered as an expandable
secondary view — the most compact proof the check-and-revise stage ran. Where:
ResearchModels.swift, ResearchRunner.swift:2039-2110. Effort: M.

### D12 · ⌘1..⌘4 to cycle the research level in the panel

Delight — nice-to-have

Currently only the chip or a typed command. Effort: S.

### N38 · Surface the load-time prune in the app, not only on stderr

UX and accessibility — nice-to-have

Lowering `keptThreads` between launches trims the in-memory library and explains the
recovery path only through `FileHandle.standardError` (ThreadArchive.swift:214) —
a Dock-launched app has no terminal, so "where did my threads go" is unanswerable in
the app, on the one destructive path with no user gesture behind it. Suggested fix:
carry a `trimmedOnLoadCount` on the archive and show it beside the History/Settings
thread counter with the "raise the limit and relaunch" guidance. Adjacent A12.
Effort: S.

### D13 · Warn on a duplicate question and offer the earlier answer

Delight — nice-to-have

Before spending a run, a normalized exact/near-exact question match against
`ThreadLibrary` could offer "You asked this on <date> — reopen, or compare" instead of
producing two slightly different answers to the same question. Suggested fix:
match on a case/whitespace/punctuation-folded question across threads; on a hit show
a non-blocking Reopen / Ask anyway / Compare prompt. Never auto-send or silently
substitute the old answer. Where: ThreadLibrary.swift:118, ResearchEngine ask path.
Effort: M.

## Follow-ups from the 22 November merge pass

### F01 · Sweep attachments only after the removing save succeeds

Bugs — important

Delete and prune sweep attachments before their debounced save lands. If that
save fails, threads.json still names attachments whose bytes are gone, and the
thread returns at the next launch without them. #259 gated this only for a
read-only archive or a failed erase. Found by reading; not reproduced.

Where: ThreadStore.sweepAttachments, ThreadArchive. Effort: M.

### F02 · Report failed test-plist cleanup

General issues — nice-to-have

Suite cleanup deletes plists with a silent `try?`, and PreferencesTests teardown
force-unwraps values that are unset when setUp fails.

Where: VervellumTests/SuitePlistCleanup.swift,
VervellumTests/PreferencesTests.swift. Effort: S.

### F03 · Separate critical Linux notices from contradicted verdicts

Visual issues and layout problems — nice-to-have

On Linux a critical notice uses the same glyph and colour as a contradicted
verdict.

Where: Sources/VervellumKit/Linux/PangoMarkup.swift. Effort: S.

### F04 · Export citations that appear only in finding prose

Bugs — nice-to-have

Transcript export does not harvest citations that appear only in finding prose.
Found while reviewing #203.

Where: TranscriptFormatter. Effort: S.

### F05 · Name the review workflow correctly in CICD.md

General issues — nice-to-have

CICD.md lists `.github/workflows/glm-review.yml`; the file is
`zai-code-review.yml`.

Where: CICD.md. Effort: S.

### F06 · Redact URL passwords that have no user name

Bugs — important

URL credential redaction requires a user name, so `scheme://:password@host` is
not redacted.

Where: Sources/VervellumKit/Core/Platform/SecretRedactor.swift. Effort: S.

### F07 · Share the scheme and host predicate

General issues — nice-to-have

ForbiddenLinkScanner copies SourceHarvester's scheme and host predicate, and the
openableURL comment misplaces the userinfo check. Share the predicate with an
explicit userinfo rule and correct the comment.

Where: ForbiddenLinkScanner, SourceHarvester. Effort: S.

### F08 · Clear first-answer warnings after a clean regather

Bugs — nice-to-have

Citation and link warnings raised for a first answer stay after a clean
regathered answer replaces it. Found by reading; not reproduced.

Where: ResearchRunner.regather. Effort: S.

### F09 · Run the pending hands-on checks

General issues — important

The merged changes had no hands-on GUI, VoiceOver, live-provider,
release-workflow, Wayland or real-clipboard check.

Where: PLAN.md verification gates. Effort: M.

### F10 · Stop the serial Linux test run crashing without a display

Bugs — nice-to-have

`swift test` without `--parallel` and without a display crashed with signal 11
in LinuxPanel initialization, on `1e4fc72` and on the merged tree. CI's parallel
and Xvfb steps pass.

Where: Tests/VervellumKitTests/LinuxPanelLifecycleTests.swift. Effort: S.
GLM 5.4 Linux pass 2027-01-02: reproduced (the second `gtk_init_check()` in the
process answers yes after a first failure) and fixed by the display check in #352
(open).

### F11 · Report citation markers with broken separators

Bugs — nice-to-have

Markers such as `[1--3]`, `[1-,2]` and `[1, 2, 3,]` are neither cited nor
reported as invalid, so a revision containing one still counts as clean.

Where: CitationValidator. Effort: S.

### F12 · Enforce owner-only permissions on an unchanged save

Bugs — nice-to-have

ThreadArchive returns early when the bytes are unchanged and does not reapply
mode 0600. Found by reading; not reproduced.

Where: ThreadArchive.writeNow. Effort: S.

### F13 · Recover from a staged backup

Bugs — nice-to-have

Loading considers the primary and `.bak`, but not a `.bak.tmp` left by a failed
rotation, and a later rotation deletes that copy. Found by reading; not
reproduced.

Where: ThreadArchive.load. Effort: S.

### F14 · Define thread-scroll keys while History is open

UX and accessibility — nice-to-have

With History open and an empty composer, Command-Up and Command-Down are
consumed and scroll nothing, although help presents them as thread shortcuts.

Where: PanelRootView.scrollToEdge, ResearchPanel. Effort: S.

### F15 · Validate citations inside the renderer's block boundaries

Bugs — nice-to-have

A marker split across blocks, such as `[1,\n\n2]` or `[1\n- 2]`, counts as
cited in document validation but renders as literal text with no chip.

Where: CitationValidator, CitationMask, MarkdownParser. Effort: M.

### F16 · Rescue UTF-8 pages mislabelled UTF-16

Bugs — nice-to-have

Since #232, a BOM-less UTF-8 body declared as `charset=utf-16` decodes to
unrelated characters and still counts as a successful read. Before it, the
strict UTF-8 attempt recovered the text. Browsers honour the header too, so
decide whether evidence reading should be more lenient before changing it.
Found by review and reading; not reproduced.

Where: DirectPageReader.decode. Effort: S.

## Linux-only design follow-ups, step-5-2 (2027-01-02)

This pass reviewed `e38090a` with the ux-design skill and kept Linux/GTK/Wayland
in scope. The baseline Linux workflow passed, but no Linux host was available
for a real Wayland, IME, Orca/AT-SPI, contrast or rendered-layout pass. Source
findings already covered above remain in A17, A20, A23/A24, A27, A28, A30,
A30a, A46, A76, D02, G01 and G03 rather than being duplicated here. The items
below are the remaining distinct work.

### LX05 · Finish Linux control semantics and target sizes

Accessibility — nice-to-have

Attachment removal now has an accessible name, but its label-sized visual
target remains small. The composer has no accessible field label, and the
research-level selector uses a bullet and CSS class rather than a checked
state. History and queue deletion naming is covered by A28's #287/#294/#296
work and should not be reimplemented here.

Give the composer an accessible name, use GTK's standard icon-button sizing
with visible focus, and expose level selection as a checked state where the
widget permits. Verify with GTK's test accessibility backend and Orca at 200%
text in light, dark and high-contrast themes. Keep the existing shortcut hint
and editing chords. Where: LinuxPanel.swift, GTK.swift. Effort: S.

The Linux controls item previously shared the ID L05 with the citation chip.
Check the header alongside #333, #349 and #367. Only History currently uses
the level selector's `level` class. Give peer actions consistent sizing and
focus cues, and verify the window icon resolves through `ch.lkmc.Vervellum`
in both the native and Flatpak launchers.

### L06 · Add native command discovery beyond slash commands

Usability and aesthetics — nice-to-have

New, History and Close are custom content-header buttons. There is no native
application menu or accelerator for New, History, Copy answer, Find, Settings
or Quit, so `/help` and the desktop entry's hidden actions carry most command
discovery. Closing hides the window while quitting stops the process and its
sessions; that difference needs one consistent explanation. The CLI/desktop
quit action is A76.

Evaluate a GTK header bar or application menu with standard accelerators and
one close path. Preserve composer editing chords and restore focus after a
dialog or view change. Test keyboard-only use, a narrow window and long
translations. Do not claim macOS shortcut parity. Where: LinuxPanel.swift,
LinuxApp.swift. Effort: M.

Linux pass 2027-01-02 (deepseek): #319 supplies the native header-bar slice,
#322 adds window-level Escape/Ctrl-W, and #327 adds inline slash-command
completion. A native application menu, discoverable New/History/Copy/Find
accelerators and a consistent hide-versus-quit explanation remain open.

### L07 · Prototype a local evidence map

Delight — nice-to-have

A compact claim-to-source view could show whether one source carries an answer
or several independent sources agree. Use only validated findings and existing
source numbers; make no model call. Keep words and symbols alongside color,
retain access to every source, and avoid a decorative dashboard or invented
confidence score.

Compare it with the simpler cited/page-read filters in D02 on the same
synthetic completed turn. Accept: every edge resolves to a real source, uncited
sources remain available, keyboard traversal follows the visual layout, and
the full answer stays primary. Effort: M.

### L08 · Offer prior-question reuse before spending a request

Delight and research quality — nice-to-have

Before asking, a normalized exact or near-exact question match against saved
threads could offer Reopen, Ask anyway or Compare, with the prior date and
model. Never auto-send, silently substitute an old answer, or imply old
evidence is current. Attachments and history-off need explicit policies.

Match on case, whitespace and punctuation-folded text; preserve Unicode and
composed characters. Test duplicates across threads, edited follow-ups, a
deleted match, and cancellation during a run. Prefer this bounded local check
over another model call. Where: ThreadLibrary.search and LinuxPanel.submit.
Effort: M.

### L09 · Define attachment erasure when a Linux thread is deleted

Privacy and data lifecycle — nice-to-have

Linux history deletion removes the archive entry and session but does not sweep
the thread's attachment files. The launch sweep can remove them later once no
thread references them. The confirmation copy must not promise immediate
attachment erasure until this policy is explicit.

If Delete thread should erase the files, sweep only after the archive deletion
is durable, preserving F01's failure ordering. Test read-only storage, a failed
save, active and detached sessions, and history-off. Where: LinuxPanel.deleteThread,
LinuxEnvironment, AttachmentStore. Effort: M.

Deepseek review confirmation: `LinuxPanel.deleteThread` still does not sweep
attachments, and the LinuxEnvironment comment still says this front end has no
delete. Resolve that policy before adding the copy that promises or disclaims
immediate erasure. Follow DSF01 for the backup policy. Update the stale
session and sweep comments in `LinuxPanel` and `LinuxEnvironment` alongside
the chosen behavior. Test that unrelated, queued and detached attachments
survive deletion, including files still inside the sweep grace period.

### L10 · Constrain the Linux reading column on wide windows

Visual issues and layout problems — nice-to-have

The scrolling thread expands to the full resizable window width. At the 560 px
default the reading measure is reasonable, but a maximized or wide window
produces very long answer lines and stretched evidence rows.

Keep the window resizable while centering or constraining the thread column to
roughly 70-90 characters; let the composer and chrome use the available width.
This is source-derived and needs a rendered check at minimum, default,
maximized and 140% text sizes before adoption. Accept: no horizontal scrolling
at narrow widths, a readable measure at wide widths, and unchanged scroll/focus
behavior. Where: LinuxPanel.swift, `threadScroller`/`threadBox`. Effort: S.

### L11 · Move first-run shortcut installation off the startup path

Performance problems, stuttering, and jank — nice-to-have

`ShortcutInstaller.installOnFirstRun` runs before `g_application_run` and shells
out to `gsettings` synchronously several times, each with a two-second cap. A
slow or broken desktop settings service can delay first paint or a cold shortcut
activation before GTK starts.

Run first-run binding after the window is visible or off the main loop, keeping
the same bounded subprocess policy and marking success only after the desktop
write genuinely succeeds. Add a slow fake `gsettings` fixture that proves the
window can paint and toggle while setup is pending. Accept: no in-process grab,
no overwrite of a manually changed binding, and no false installed flag.
After a successful setup the first-run flag prevents another automatic write.
X101 covers explicit setup, which bypasses that flag and can reset a binding.
Where: ShortcutInstaller.swift, LinuxApp.swift.

DFL01 also covers the desktop `install-shortcut` action. Run both paths on a
worker with a single shared in-flight guard. Report one result in the panel
through the GTK main loop. Keep `--install-shortcut` headless. Test simultaneous
activation, a hung tool, success on GNOME and failure on other desktops and
in Flatpak. The window must stay responsive and each outcome must be accurate.
Allow S to M for both paths.

### L12 · Ship AppStream metadata in native Linux packages

Packaging polish — nice-to-have

The Flatpak build installs `ch.lkmc.Vervellum.metainfo.xml`, but the `.deb` does
not stage it and the `.rpm` spec has no entry. Native software centers therefore
lose the summary, description, license, developer and release metadata that the
Flatpak receives.

Stage one version/date-substituted metainfo file in `build-deb.sh` under
`usr/share/metainfo` and add it to `rpm/vervellum.spec`; keep the Flatpak as a
consumer of the same source. Validate the XML and ensure desktop/AppStream
identifiers match `ch.lkmc.Vervellum`. Accept: all three package formats install
the same metadata, with version/date matching the release. Where:
packaging/build-deb.sh, rpm/vervellum.spec, flatpak metadata. Effort: S.

### L13 · Use Linux key names in the Linux shortcut instructions

General issues — nice-to-have

`ShortcutInstaller` binds `<Control><Alt><Super>space`, while the Linux
getting-started step displays `⌃⌥⌘Space`. On Linux the key is Super/Windows/
Meta, not Command; the Command glyph sends users looking for the wrong key.

Use "Ctrl+Alt+Super+Space" in Linux instructions and keep macOS glyph notation
in the macOS sections. Mention the Super-key label where useful. Accept: README,
`--help` and installer output agree, with no platform parity claim. Where:
README.md, LinuxApp.swift, ShortcutInstaller.swift. Effort: XS.

### L14 · Let queued questions be reordered before they start

Novel and convenient — nice-to-have

The queue shows up to three waiting questions with remove controls, but once
typed their order is fixed. For planned multi-part research, letting the reader
put a clarification before a broader follow-up can save a wasted request.

Add keyboard-accessible move-up/move-down actions on queue chips, preserving
each item's level and in-memory attachments. Never reorder the active turn,
never silently start a question, and keep attachment bytes resident until the
item runs or is removed. Test first/middle/last moves, a full queue and a stop
that returns items in their new order. Accept: visible order, model order and
returned-composer order agree. Where: ResearchSession.Queue, LinuxPanel.queueBox.
Effort: S.

### L15 · Keep short command feedback out of the conversation transcript

Delight and clarity — nice-to-have

Linux `/copy`, `/model`, `/settings` and shortcut-setup feedback use synthetic
local turns. They are excluded from persistence, but they still occupy the
thread, change scroll position and can be mistaken for conversation content
until restart. #308 stops them from changing saved history recency, not their
transcript presentation.

Evaluate a persistent status strip or transient toast for short confirmations,
keeping multi-line `/help` in a dedicated dismissible panel rather than a fake
turn. Preserve `/copy` failure messages and never announce a clipboard success
without checking the write. Test focus, screen-reader order, repeated commands
and a live stream beside the feedback. Accept: short confirmations are visibly
transient, never enter history, and do not disturb the reader's place. Where:
LinuxPanel.appendNotice, statusLabel. Effort: S.

X111 proposes a `GtkRevealer` above the composer for one-line results such as
“Copied the answer” or “Finish the command name”. Keep longer `/help` and
`/model` listings available in the thread until a dismissible panel can replace
them. Preserve `persistableThread` filtering and Return and Escape behavior.

## Linux-only pass 2027-01-02

Reviewed against `e38090a` with the ux-design Linux guidance. The host was an
arm64 Mac, so Linux build, packaging and Xvfb checks run in CI; real GNOME
Wayland, IME, Orca/AT-SPI and perceived smoothness remain unverified. Findings
already covered above were consolidated into A18c, A20, A27, A28, A30, A30a,
A46, A76, D01-D03 and G01/G03. Open implementation PRs remain listed here
until they land; their acceptance checks are not waived by opening a PR.

### LR01 · Protect a nonempty Linux draft on New

Usability — important

`LinuxPanel.newThread` clears composer text and pending attachment bytes
immediately. A pasted screenshot exists nowhere else until submitted. History
switching preserves the draft, so the loss is specific to New and `/clear`.

Offer a native Keep editing / Start new thread confirmation when either text or
attachments exist. Keep the current Escape sequence unchanged. A confirmed
switch must not cancel a detached run, and the empty-draft path should stay
immediate. Accept: multiline drafts, attachments, both Return settings and a
detached run retain their state until the user chooses. Where: LinuxPanel.swift.
Effort: M.

### LR02 · Reject accidental positional CLI arguments

Bugs — important. Implementation open in #288.

Before the fix, any first argument not beginning with `-` started GTK, so a typo
on a headless host failed with a display error. The new `LinuxCommand` parser
returns usage and exit code 2 for unexpected positional arguments, preserves
all documented double-dash level flags and aliases, and keeps zero-argument
panel startup and `--gapplication-service`. GoodPrompt's single-dash regression
finding is addressed. Accept: Linux parser tests plus executable checks for
help/version stdout, unknown options, positional typos and missing questions.

Linux pass 2027-01-02: independent open #325 also routes unknown-option usage
to stderr with empty stdout and exit 2, keeps `--help` on stdout, and adds
loopback CLI tests. Reconcile it with #288 rather than maintaining two parsers.

### LR03 · Make citation and follow-up links keyboard-operable

Accessibility — important, interaction not yet reproduced.

GTK answer/source/follow-up labels have click handlers, but tests prove markup
and routing rather than keyboard enumeration or activation. Walk Tab/Shift-Tab,
Enter and a screen reader's link navigation with focus visible. Confirm Enter
activates the link rather than submitting the composer. If GtkLabel cannot
expose the actions reliably, add adjacent Open source and Ask follow-up controls.
Accept: every link has a destination/source-number accessible name and works
without a pointer; refused URLs never reach GTK's default handler. Effort: M.

### LR04 · Explain what Stop preserved

Delight — nice-to-have

Stopping already preserves the partial answer and returns queued questions with
their attachments. A factual inline state such as "Stopped · partial answer kept
· 2 questions returned" makes that recovery visible. Do not imply the partial
claims were assessed. Accept: cancelled and failed runs report only what was
actually preserved; no extra notice is persisted as conversation. Effort: S.

### LR05 · Wrap Linux help by terminal display width

General issues — nice-to-have

`LinuxApp.wrapped` measures `String.count` and never splits a word. Wide CJK text can
therefore exceed the intended 78-column layout, combining marks are miscounted, and a
long unbroken token can run past the terminal width. This is source-derived, not a
rendered terminal observation.

Suggested fix: extract a small CLI-only wrapping helper with an injectable display-width
function. Preserve words when they fit, split overlong tokens safely, and keep the
hanging indent. Add a pseudo-terminal test for stage progress as well as the captured-
stderr test in #289, so both sides of the TTY contract stay pinned.

Accept: ASCII, CJK, combining characters, long tokens and empty input remain readable
at 80 columns; help stays on stdout, errors on stderr, and no progress animation is
written to a pipe.

Where: Sources/VervellumKit/Linux/LinuxApp.swift (`wrapped`, `printUsage`,
`runHeadless`). Earlier effort: S.

Linux pass 2027-01-02: open #325 suppresses synthetic `… stage` progress when
stderr is not a TTY and adds captured-stderr assertions. The pseudo-terminal
side and display-width wrapping above remain necessary.

### LX01 · Include the reader key in Linux command help

`LinuxSecretStore.environmentKey` recognizes `VERVELLUM_READER_KEY`, but
`LinuxApp.printUsage` lists only the model and search variables. Add the
reader variable to the configuration paragraph and the store's overview.
Keep the wording consistent with the manual in #373. Explain that these
names apply to the fixed accounts and keep derived profile behavior intact.

Run `vervellum --help` without a display and with distinct synthetic values
for all three variables. Assert exit 0, all three names on stdout, empty
stderr and no values in either stream. Effort S.

### LX02 · Verify file drops into the Linux Flatpak

The manifest grants no general host filesystem access. Whether GTK can read
a host file delivered through the desktop portal remains unverified. Compare
the installed Flatpak with the native package in a GNOME Wayland session.
Drag a synthetic PNG and text file from outside the sandbox to the composer.
If #372 lands, repeat over the rest of the window. Test a denied or revoked
file too. Keep the manifest's existing permissions.

Each accepted file should appear once and pass the usual `AttachmentIntake`
limits. An unreadable file should produce an actionable refusal and preserve
the draft. If only the sandbox fails, trace `GTK.onDrop` through the file
list conversion in `Sources/CGtk/shim.h` and check that portal access lasts
until intake finishes. Record the desktop and portal versions. Effort M.

## Mistral 5 Flash Linux review (2027-01-02)

Reviewed the Linux front end and its shared-core dependencies at `e38090a`, using the
ux-design Linux guidance. Consolidation started from `f27922a`. Sixteen focused PRs are
open; none was merged by this run. This section adds an index and distinct findings only:
no earlier entry was removed, and other agents' overlapping implementations were not
inspected or compared.

Verification boundary: source inspection, UX checklists, contrast calculations, and
script syntax checks were performed locally. Linux CI is the build, test, Xvfb, and
package authority. No local Linux desktop, GNOME Wayland session, IME, Orca, real
keyring, or user device was available. Completed GoodPrompt findings were addressed or
answered with a scoped rationale. Many latest CI and review runs were still queued at
consolidation, so an open PR is not treated as verified or complete.

The fixed-color review measured secondary at 4.11:1 on `#fafafa`. Against `#242424`,
secondary measured 3.62:1, accent 3.80:1, supported 2.92:1, contradicted 2.46:1,
mixed 3.28:1, insufficient 2.81:1, and opinion 2.55:1. These are sRGB calculations
against assumed surfaces, not rendered theme measurements; A27 still requires actual
light, dark, and high-contrast samples.

### Open implementation index

| Existing backlog item | Open PR | Scope and remaining boundary |
| --- | --- | --- |
| N04 | #300 | Flush every session and the archive on close, hide, quit, and shutdown. Async dismissal remains N04's separate tradeoff. |
| A23 | #301 | Preserve a nonempty draft when a follow-up is activated; attachment-only behavior stays explicit. |
| A18c, V01 | #324 | Show archive read/erase/save/backup failures inline with contextual retry. Live settings reload remains A18c. |
| A28, L09, F01 | #329 | Confirm deletion and remove only newly unreferenced attachment IDs after primary and backup saves succeed. Other implementations were not compared. |
| A17 | #336 | Throw on unconfirmed keyring deletion, preserve file copies on uncertainty, and reject environment-key deletion. Async acquisition remains A17. |
| MF01 below | #302 | Show sent attachment records and actual storage state in Linux turns. |
| A09 | #321 | Expose the recorded plan, search purposes/queries, and page counts. Per-query outcome persistence and truthful run state remain A09. |
| A36i | #305 | Put page-read/search-summary state in source rows and handle empty domains. Rendered contrast checks remain A27. |
| A25 | #307 | Give every grouped citation number its own destination and tooltip. Keyboard operation remains LR03. |
| MF02 below | #309 | Link valid finding citations through the existing safe URL handler; invalid stored numbers stay plain. |
| A18c | #304 | Correct `/settings` to say external edits arrive at the next launch, not the next question. Live reload remains A18c. |
| A28, A30a | #312 | Give each Escape press one focus-dependent owner and make bubble propagation explicit. Wayland and IME checks remain. |
| LX05, G03, G04 | #315 | Name queue/history actions, bound their labels, expose selected levels, and replace decorative emoji. Target-size work remains LX05. |
| A27 | #334 | Remove fixed evidence foreground colors in favor of GTK text/link colors, alpha, weight, labels, and glyphs. Rendered measurements remain A27. |
| G03, A60c | #335 | Use readable sentence-case section labels instead of uppercase extra-small eyebrows. |
| LR02 | #317 | Reject undocumented positional CLI arguments with exit code 2 instead of launching GTK. Other parser implementations were not compared. |

### MF01 · Show sent attachment records in Linux turns

Bugs and trust context — important. Implementation open in #302.

Pending attachment chips disappear when Ask clears the composer, and `turnView` did not
render `turn.attachments` even when a notice said the file was listed above. Render the
record's kind, escaped name, size, and actual storage state beneath the question.
Distinguish missing bytes from intentional history-off storage and from an older file
that still exists after history is disabled.

Accept: synthetic text and image records, four attachments, long and markup-shaped
names, missing bytes, history off, and a surviving older file. Do not imply an image
preview or reopen action exists when only the record is shown. Existence sampling and
its render-cost boundary need profiling under A20.

### MF02 · Make finding citations open their evidence

Usability — nice-to-have. Implementation open in #309.

Finding source numbers were plain colored text while answer citations and source rows
were links. Pass the turn's sources into the findings renderer, link each valid number
to its own source and preview, and route activation through the existing http(s)-only
handler. Leave invalid or absent numbers plain.

Accept: grouped findings, out-of-range stored data, escaped source fields, and no new
URL syntax in model output. Keyboard enumeration and activation remain LR03 rather than
being proved by markup tests.

X125 covers the same links. Compare #309, #313 and #342. A64 explores
revealing a source inside the panel.
Test that the two numbers in `[1,4]` open distinct destinations through
`handleLink` and that uncited findings have no link. Consider letting the
claim itself scroll to its source rows without opening the browser.

### MF03 · Report Linux browser and clipboard failures

Bugs — important. Not implemented.

`GTK.openLink` ignores `g_app_info_launch_default_for_uri`'s result and returns true
after scheme validation. `GTK.setClipboardText` can return without a clipboard while
`/copy` still appends `Copied the answer.` Return actual success where the API permits,
keep the existing URL allow-list, and show safe inline recovery instead of false
success. Inject failure seams for tests, then verify real Wayland clipboard ownership
and browser launching. Coordinate copy formats with A36 rather than duplicating them.

Where: Sources/VervellumKit/Linux/GTK.swift and LinuxPanel.swift. Effort: S–M.

### MF04 · Correct Flatpak architecture labeling and coverage

Packaging — nice-to-have. Not implemented.

`scripts/build-flatpak.sh` always writes `vervellum-linux-amd64.flatpak`, although the
Debian and RPM paths derive architecture. Derive the bundle name from the package and
runtime architecture, or explicitly enforce and document x86_64-only support. Add an
ARM build/install smoke job if ARM is intended; do not infer ARM support from an
unverified filename.

Where: scripts/build-flatpak.sh, `.github/workflows/linux.yml`, and release docs.
Effort: S–M.

### MF05 · Correct Linux AppStream placement and feature copy

Documentation and first use — nice-to-have. Not implemented.

The Flatpak metainfo says Vervellum opens at the edge of the screen, but the supported
GNOME Wayland front end is an ordinary compositor-placed window. Change the claim to a
research window unless a real supported environment provides placement. Scope remaining
feature copy to what Linux implements and add genuine Linux light/dark screenshots when
a rendered session is available. Coordinate the broader documentation gate in A40.

Where: flatpak/ch.lkmc.Vervellum.metainfo.xml and README.md. Effort: S.

### MF06 · Put full research-cost details on demand

Visual layout and cost awareness — nice-to-have. Not implemented.

The level row is horizontal, and the footer permanently shows the selected level's full
summary and cost. Deep and agent explanations can take several lines at the default
560-pixel width, squeezing the answer and composer. Keep the selected level and concise
explanation visible, but move full spending details into a native `Research cost`
disclosure or popover. Coordinate wrapping with G01 rather than implementing two
competing selectors.

Accept: 360- and 560-pixel windows, 200% text, long translations, keyboard focus, and
per-question cost remaining visible before Ask. Treat this as source-derived until those
GTK layouts are rendered.

In the same layout pass, hide empty status/secondary regions and their spacing so idle,
running, and history transitions do not leave blank gaps or jump the composer.

Where: Sources/VervellumKit/Linux/LinuxPanel.swift and ResearchLevel.swift. Effort: M.

### MF07 · Add live Linux text-zoom shortcuts

Accessibility and convenience — nice-to-have. Not implemented.

The shared `textScale` preference currently requires a settings edit and restart on
Linux. Add Ctrl-plus, Ctrl-minus, and Ctrl-zero for the thread, apply the existing
clamped preference live, and keep the system font as the default. Show the current
percentage only while it changes; do not scale chrome independently of the user's GTK
text settings.

Accept: keyboard discoverability in `/help`, 0.85–1.4 bounds, focus and scroll position
preservation, long answers, and compatibility with IME and desktop zoom shortcuts.
Verify actual GTK rendering at both extremes before claiming readability.

Where: Sources/VervellumKit/Linux/LinuxPanel.swift, GTK.swift, and CorePreferences.swift.
Effort: M.

### Remaining work consolidated elsewhere

Do not duplicate these existing items when picking up the next Linux task:

- LR01 still covers confirmation before New or `/clear` destroys a draft.
- A17 and A18c still cover asynchronous credential acquisition and deliberate live
  settings reload; A30 covers the native setup window.
- A20 and A30a still require measured streaming, whole-library persistence, and history
  redraw work, including 2,000 synthetic threads and selection/focus preservation.
- A23a and A24 still cover command completion, recall, IME routing, and a Stop shortcut.
- A30a still covers history search, no-results state, virtualization, and focus.
- A36 and A44 still cover copy formats and versioned machine-readable CLI output.
- G01 and G03 still cover adaptive level controls and a decision on shared palettes.
- LR03 and LR05 still cover keyboard-operable links and terminal display-width wrapping.
- A40 still owns the broader documentation and release-gate reconciliation.

## Opus 5.6 Linux pass (2027-01-02)

### OP01 · Keep a rendered Linux check in the repository

General issues — important

Every Linux pass so far reported "no desktop available", and the bugs that showed up at
once in a running window (no follow while streaming, lost History clicks, Return during
composition) had been missed or left as guesses. None of it needs real hardware.

Suggested fix: add `scripts/linux-lab.sh`, which starts Xvfb, openbox, a private session
bus and a loopback provider (extend `Tests/Integration/provider_fixtures.py` with a slow
streaming answer), writes synthetic threads, drives the app with `xdotool` and saves
screenshots. Upload them as a CI artifact; do not compare pixels.

Accept: one command on a machine with Docker produces light, dark, minimum-width, 140%
and streaming screenshots from synthetic data. Keys and real settings are never read.

Effort: half a day.

### OP02 · Select CI's display tests by suite, not by one class name

General issues — nice-to-have

The Xvfb step filters on `LinuxPanelLifecycleTests`. A display test in any other class is
skipped in the parallel run and never selected in this one, so it looks green without
running. The opus-5-6 PRs work around it with extensions of that class.

Suggested fix: name display suites `…DisplayTests`, filter on that suffix, and fail the
step when no test ran.

Accept: a new display test file runs in CI without touching the workflow.

Where: .github/workflows/linux.yml. Effort: 1 hour.

### OP03 · Collapse the empty status line

Visual issues and layout problems — nice-to-have

Observed: the status label keeps its height while nothing runs, and the level summary
always takes two lines (four for Deep rounds), so about 80 px above the composer are
spent before a question is typed. Selecting a level makes the thread jump by two lines.

Suggested fix: hide the label while it is empty. Reserve the height of the longest
summary, or show cost on demand (MF06).

Accept: changing the level or starting a run does not move the composer.

Where: LinuxPanel.footer, renderChrome. Effort: 1–2 hours.

### OP04 · GNOME Shell search provider for past threads

Novel, delightful, or quirky ideas worth trying — nice-to-have

Typing in the GNOME overview could list matching saved threads and "Ask Vervellum: …".
It reaches the app without a shortcut, which also helps where none can be installed.

Suggested fix: implement `org.gnome.Shell.SearchProvider2` on the existing bus name and
install its `.ini` in the `.deb` and `.rpm`. Match with `ThreadLibrary.search`. Activating
"Ask" opens the panel with the text in the composer and does not send it.

Accept: nothing is sent to a provider while typing in the overview; history off returns
no threads; titles can be kept out of the overview by GNOME's own search setting.

Effort: 1–2 days.

### OP05 · Read the question from standard input

Missing features — nice-to-have

`git diff | vervellum --ask -` and heredocs do not work: a question must fit an argument.

Suggested fix: treat a lone `-` as "read stdin", cap it at the attachment text limit, and
refuse an empty or oversized input with exit code 2. Pairs with A44's JSON output.

Accept: `--ask -` works with pipes and files, a terminal on stdin gets a one-line hint,
and other arguments keep their meaning.

Where: LinuxApp.ask, CLIQuestion. Effort: 2 hours.

### OP06 · Install the shortcut on KDE Plasma

Missing features — nice-to-have

Only GNOME gets the shortcut; elsewhere the app prints a command to bind by hand. Plasma
reads `X-KDE-Shortcuts` from a desktop action and lists it in System Settings.

Suggested fix: add `X-KDE-Shortcuts=Meta+Ctrl+Alt+Space` to the `toggle` action and check
on Plasma 6 that it is registered on install and can be changed there.

Accept: a user's own binding wins; GNOME ignores the key; `desktop-file-validate` passes.

Unverified: whether Plasma 6 picks it up without a new login. Effort: 2 hours plus a test
machine.

## DeepSeek 4.1 Flash 3 Linux pass (2027-01-02)

### Implemented in this pass

The L numbers in the first column belong to this review’s original notes.
For #337, follow DFL02 for search latency and LX05 for control accessibility.
The separate L05 heading elsewhere in this backlog covers citation chips.

| Pass finding | PR | What this covers and what remains |
| --- | --- | --- |
| L01, L02, L09 | #328 | Tab and Shift-Tab leave the composer; Escape is handled at window level after focus moves to buttons; the composer and queued-question removal controls have accessible names; focus returns after navigation. Real Wayland, IME and Orca checks remain. |
| L03, L04, L05, L08, L13 | #337 | History has a persistent `GtkSearchEntry` backed by `ThreadLibrary.search`, keeps rows stable through streamed snapshots and refreshes on completion, opens saved threads at the first question, names row actions, uses inline delete confirmation, refuses mutation with a visible reason for read-only or unreadable archives, and keeps row labels non-selectable. The old History row-destruction path also emitted a reproducible `gtk_widget_is_ancestor` critical; this persistent view no longer does. Whole-library search latency remains DFL02. |
| L12 | #339 | Readiness stays cached when the same empty panel is shown again or New is selected, invalidating only when level or selected provider changes. The initial check remains synchronous under A17. |
| L15, A27 Linux slice | #345 | Appearance is resolved from the widget CSS foreground, with a pre-4.10 fallback; separate light and dark semantic palettes clear 4.5:1 on the rendered `rgb(246, 245, 244)` and `rgb(53, 53, 53)` surfaces; appearance notifications rebuild rendered content. Other GTK themes and Wayland portal changes remain unverified. |
| L10, L11, L17, L18 | #349 | Native `GtkHeaderBar` with named History/New symbolic actions and window controls, suggested Ask and destructive Stop styles, composer focus treatment, footer separator, native pressed state for research levels, and no decorative emoji in attachment or queue rows. GNOME Wayland decoration and a live Stop transition were not rendered. Overlaps G01, G04 and LX05. |
| L06, L07, L19, L20 | #353 | Linux copy says settings require a restart, `/model` can use the Linux settings path instead of a nonexistent Settings window, the desktop shortcut action confirms success in the panel, Flatpak AppStream says research window rather than edge placement, and unknown CLI options keep usage on stderr. The remaining documentation and shortcut-device validation stays under A40 and MF05. |
| A29a | #354 | Triple-star runs render as bold italic, incomplete runs remain literal while streaming, and later emphasis in the same block survives a skipped longer run. Pango typography was unit-tested rather than recaptured in GTK. |

- DFL01 · Move first-run shortcut setup off the GTK startup path. See [L11](#l11--move-first-run-shortcut-installation-off-the-startup-path).

### DFL02 · Keep large Linux History searches off the GTK thread

Performance problems, stuttering and jank - nice-to-have

#337 filters through `ThreadLibrary.search` on the GTK main loop. That is comfortable
for a small library, but R06 measured 1.1 to 1.9 seconds per full scan for 2,000 threads
with multi-kilobyte answers. Running that work synchronously would freeze the search
field at the supported maximum.

Suggested fix: search an immutable library snapshot on a bounded serial worker, cancel
or skip superseded queries, and publish only results matching both query and archive
revision. Keep the query and row focus stable, and clear pending deletion if the results
change. Share any cancellation or indexing change with R06 and A20.

Accept: measured time to first useful result and main-loop lag on release builds with
200 and 2,000 synthetic threads; no stale result can replace a newer query; deletion,
streamed update and History exit while a search is in flight remain coherent.

Where: Sources/VervellumKit/Linux/LinuxPanel.swift, ThreadLibrary. Effort: M.

### DFL03 · Do not call an unconfigured model an active provider

Usability and copy clarity - nice-to-have

Observed: with `{}` in `settings.json`, `/model` lists "Unnamed provider (active)" even
though the empty state reports that the endpoint and model name are missing. The active
mark implies a usable provider where there is only an empty legacy slot.

Suggested fix: distinguish a configured profile from the placeholder profile. Show the
setup guidance when every profile has no endpoint or model, and only mark a provider
active when it is actually usable. Keep unnamed-but-partially-configured profiles
visible so the reader can finish them.

Accept: empty config, partial legacy config, one complete profile and multiple profiles;
the listing never calls an unconfigured profile active or runnable.

Where: Sources/VervellumKit/Linux/LinuxPanel.swift, Sources/VervellumKit/Core/Text/ComposerCommand.swift,
ProviderSettings. Effort: XS–S.

## DeepSeek 4.1 Flash 1 Linux pass (2027-01-02)

### Implemented in this pass

| Pass finding | PR | What this covers and what remains |
| --- | --- | --- |
| History navigation | #323 | Opening a saved thread starts at its first question; History opens at its own top; Back/Escape restores the exact prior thread scroll offset; Escape works from the whole window; opening/leaving restores composer focus; the stored History button is wired once. GoodPrompt round-one findings were addressed in the follow-up commit. Real Wayland/compositor focus remains unverified. |
| Control accessibility | #330 | Chrome labels no longer enter text-selection/focus order, the composer has an accessible Question name and mode-specific key description, open/delete/remove actions carry explicit target names, and attachment/queue emoji become readable words. Real Orca reading order remains unverified. |
| Follow-up draft loss | #332 | A non-empty GTK draft is preserved when a suggested follow-up is clicked, pending attachments still load beside an empty draft, repeated blocked notices are deduplicated, and focus restoration checks the window/composer before acting. This is intentionally stricter than macOS undoable replacement. |
| Linux paste redaction (A63 Linux slice) | #338 | Ctrl-V text is read through GDK only when redaction is on, passed through `SecretRedactor`, inserted at the caret as one undoable edit, and followed by a visible count notice; file/image precedence and the redaction-off native paste path remain. README, PRIVACY and SECURITY are updated. Cross-process Wayland clipboard ownership remains unverified. |
| Contrast, headings and critical notices (A27 Linux slice, F03) | #344 | Fixed hex foregrounds are removed from answer/evidence/trail/notice markup; semantic words inherit the GTK foreground, secondary text uses 70% alpha, headings are sentence case, critical notices use a distinct double mark, and queue-full text no longer uses a fixed colour. Measured body/secondary contrast clears 4.5:1 in rendered Adwaita light/dark; GTK's own dark link accent remains the named platform exception. |
| Safe History deletion (A28 and F01 Linux slice) | #351 | Delete requires a second inline confirmation naming the thread and attachments, read-only/unreadable/failed-erase archives stay intact with a visible reason, `ThreadArchive.deleteDurably` flushes the removal and rolls back memory on write failure, and only the deleted thread's attachment IDs are removed after success. The backup-aware residual is DSF01. |
| Pango delimiter runs (A29a) | #355 | Star runs are matched by length and rendered recursively so triple bold-italic, nested bold/italic, shared runs, citations inside emphasis, and code precedence behave correctly; unmatched streaming markers stay literal and recursion is capped. |
| Slash completion palette | #358 | The shared `ComposerCommand` catalogue appears above the GTK composer, supports stable arrow selection across all rows, Tab/Return acceptance with an argument space, Escape dismissal, clickable rows, accessible selected state and comfortable scrolling. Overlaps the concurrent completion PRs listed above. |

### DSF01 · Make Linux attachment deletion backup-aware

Bugs - important

PR #351 removes a deleted thread's blobs only after the primary archive write succeeds.
`ThreadArchive` normally rotates the pre-delete primary into `.bak` before writing, so
that backup can still name the thread after its attachment bytes are gone. A later
primary repair could therefore restore a thread with missing attachments. This is the
same retention question recorded under A14, now concrete for user-ordered deletion.

Suggested fix: choose and document one policy: rewrite `.bak` to the same post-delete
document before removing blobs, or keep blobs until a later save no longer references
that thread. Preserve crash safety, backup recovery and 0600 modes; do not change Erase
All semantics.

Accept: corrupting the primary after one successful delete either recovers no deleted
thread or recovers it with its attachments intact; a failed save keeps both the record
and blobs. Exercise with aged synthetic blobs, reload from both primary and backup, and
keep user deletion distinct from prune.

Where: Sources/VervellumKit/Core/Store/ThreadArchive.swift, LinuxPanel.deleteThread.
Effort: M.

### DSF02 · Make the Linux level selector a real wrapping radio group

Accessibility and layout - nice-to-have

G01 and G04 track wrapping and a theme-independent selected state. A GTK 4.14 display
fixture also showed that `GtkCheckButton` placed in a radio group still reports
`GTK_ACCESSIBLE_ROLE_CHECKBOX`, while the current plain buttons expose only a bullet,
bold class and missing checked state. A true radio needs a custom accessible role or a
verified native control, plus spatial arrow navigation that follows the wrapped
geometry.

Suggested fix: prototype a custom `GtkButton` subclass with accessible role RADIO and
checked state inside a FlowBox of semantic groups
(`[No search] | [One pass, Deep rounds] | [Agent loop]`), or another GTK-native radio
control verified on the supported GTK versions. Update the checked state in place and
move focus toward the spatially nearest level. Do not rebuild buttons during activation.

Accept: Orca announces radio, checked and group position; visible focus survives
selection and arrow movement; 320/560-pixel widths and 140% system text show no clipped
labels, separators or unreachable controls.

Where: LinuxPanel.levelBox/buildLevelSelector/markSelectedLevel, CGtk/shim.h, GTK.swift.
Effort: M.

### DSF03 · Give the GTK window contextual identity

Usability and visual orientation - nice-to-have

The window title stays `Vervellum` while viewing a specific saved thread or running a
question, so the compositor's window switcher and taskbar offer no orientation. A short
thread title plus running state would make the resident-service window much easier to
pick out.

Suggested fix: set a bounded plain-text title such as `Vervellum - <short question>` and
add a calm running marker in the header or title without putting any answer text in
OS surfaces. Strip markup/control characters, truncate at a sensible character boundary
and keep the D-Bus name, `.desktop` identity and `StartupWMClass` unchanged.

Accept: thread switching, New, delete and run completion update the title; no answer
text or attachment name reaches a lock-screen-capable surface; Wayland compositors that
ignore client titles remain usable.

Where: LinuxPanel init/render, GTK.swift. Effort: S.

### DSF04 · Give the empty GTK composer a visible target

Visual clarity and discoverability - nice-to-have

Rendered GTK captures show an empty bordered text box with no placeholder, including
after a thread has content and the empty-state explanation is gone. File/image drops
also give no hover state. This overlaps M03's drag affordance, but the GTK surface has
no placeholder or drag cue at all.

Suggested fix: overlay a non-selectable `Ask a question...` hint while the composer
buffer is empty, remove it as soon as text or IME preedit exists, and highlight the
composer border only while a valid file/image payload hovers over it. Keep the send
button and accessible description as the authoritative submit guidance.

Accept: empty, typed, multiline, IME composition, drag-enter/leave and drop states are
visually distinct; the hint never enters copied text or accessibility focus order;
ordinary text drags still insert text.

X124 suggests a dimmed, insensitive `GtkLabel` inside a `GtkOverlay` with a
“/ for commands” hint. Hide it for pending attachments too. Check that theme
changes keep the hint legible and assistive technology never reads it as input.
`GtkTextView` has no built-in placeholder.

Where: GTK.textView/observeDrop, LinuxPanel.footer/wireComposer. Effort: S-M.

### Deferred work already tracked

The remaining findings from this pass map to existing entries instead of adding
duplicates:

- Native Linux setup: A30. Searchable Linux History: A30a and DFL02.
- Readiness/credential, streaming rebuild, shortcut-startup and history-search
  performance: A17, A20 and DFL01.
- IME, Stop and quit shortcuts: A24 and A76.
- Evidence/code actions, grouped citations and keyboard previews: A25, A29, A46, D01
  and D02.
- History headings, relative-date ticks, empty-state bullets and footer cost pressure:
  G02, OP03 and MF06.
- Shortcut onboarding, diagnostics, version stamp, completion notification and palette
  presets: A36e, A40, A69, A78 and G03.
- Draft/delight prototypes (resume after relaunch, claim-to-question seed, answer
  receipt, cross-highlighting): A23b, A36d and D01.


## GLM 5.4 Linux pass (2027-01-02)

Reviewed `e38090a`, Linux only. The shared core, the GTK front end, the shim, the
packaging, the Linux CI job and the command line were read whole. The real binary ran
in the CI image family (Ubuntu 24.04, GTK 4.14.5, Swift 6.1.3, arm64) under Xvfb with
a private session bus and a synthetic loopback provider; the window was driven with
xdotool and screenshots reviewed in the Default theme's light and dark variants at
560 px, 340 to 380 px and 140% text. Contrast was computed from pixel values sampled
from those renders. The shared suite ran: 1061 XCTest cases pass in parallel.

Not verified: a real GNOME or Wayland session (compositor title bar and placement,
the real keyring, Orca, IME, a colour-emoji font), the Flatpak and rpm installs, and
history-open latency (the timing probe was unreliable). GTK 4.14 ships only the
Default theme for a GTK-only app; Adwaita was not available to render.

### Implemented in this pass

| Finding | PR | What this covers and what remains |
| --- | --- | --- |
| X02, F10 | #352 | The serial run without a display no longer segfaults: `requireDisplay()` also demands a default display. |
| X20, X26, X27, X29, X31, X32 | #356 | A light and a dark `PangoMarkup.Palette` chosen from the theme's text colour, each clearing 4.5:1 (pinned by test); secondary text is the theme foreground at 72%; citations share the accent and lose their underline in prose; code sits on a background; level-three headings are no longer below body size; a source row says "page read" or "search summary" on the title's line; a turn that failed before starting prints no duration; a settings change triggers a render. Remaining: the shared palette presets (G03). |
| X21, X37, X40 | #357 | Themed icons for attachment rows, queue chips in words, `list-remove` and `user-trash` icon buttons with accessible names and tooltips, centred in their rows; "Stop to cancel". Remaining: the attachment row on screen, Orca. |
| X01 | #359 | The title is not selectable; switching threads focuses the composer; opening History focuses the first row; a rebuild that destroys the focused widget puts focus back somewhere useful; `historyRows` is cleared before any row dies. Remaining: a visible focus ring on the row (pointer-initiated focus draws none). |
| X04, X05 | #360 | A stopped turn always shows its trail ("Stopped"), and "Try again" follows the partial answer. |
| X24, X06, X25 | #361 | Linked toggle groups in a flow box, the checked state carried by the toolkit, bold on `:checked`, the summary line with a stop between its sentences, a tooltip per level. Remaining: arrow keys between group members, Orca. |
| X03 | #362 | `SettingsStore.reload()`, `CorePreferences.reload()`, asked before each question, retry and follow-up; the `/settings` notice and README say so. Remaining: reload on focus, persistence-error state, `textScale` without relaunch. |
| X07, X08, X13, X52 | #363 | A positional argument is a usage error naming `--ask`; the unconfigured `--ask` names the settings file; readiness through `ProviderReadiness` (no `secret-tool` spawn); `--install-shortcut` success on stdout as "Bound Ctrl+Alt+Super+Space", and a notice in the panel from the desktop action. |
| X10, X15 | #364 | `AttachmentStore.remove(_:keeping:)`; a deleted thread's bytes go at once, once the removal is on disk; a flush when the main loop ends. Overlaps #351. |
| X09 | #365 | `SettingsGuidance` (Core): eleven strings that said "Settings ▸ Providers" or "in Settings" now name the settings file on Linux; `linkReadingOff` and `imagesNotSent` name the setting's key. macOS wording unchanged. |
| X11, X14, X39, X81 | #366 | The unconfigured state is built from parts (a line per problem, the path with **Copy path**, one sentence on keys), stays under a first failure, and shows the command to bind with **Copy command** where no shortcut is installed. Overlaps #339 (readiness caching). |
| X22, X33, X36, X41, X82 | #367 | A `GtkHeaderBar` as the title bar with GNOME's window controls, Back while History is up, the thread title as subtitle, one 16 px gutter. Overlaps #349. Remaining: icon buttons (needs #357), Alt+Left for Back. |
| X34, X35 | #368 | The composer border takes the theme's focus colour, a three-line minimum height, Ask is a suggested action while it reads Ask. Remaining: a Stop icon. Overlaps #349. |
| X60 | #370 | Window actions with Ctrl+N, Ctrl+H, Ctrl+. and Ctrl+W, named in `/help`. See A24 for the Ctrl+. conflict with #320. The Escape handler in #328 uses a separate key. |
| X38, X69 | #372 | The window is a drop target as well as the composer; a hairline opens every turn after the first. |
| X67, X68 | #373 | `vervellum.1` in the deb and rpm; the AppStream description no longer says "at the edge of the screen". Overlaps MF05 and L12. |

### Overlap with other open Linux PRs

These were read from the sections above, not from the PRs. Whoever merges first
makes the others redundant or needs a rebase; none was closed by this pass.

- Scheme-aware colours: #356 (this pass) and #345 (DeepSeek 4.1 Flash 3) cover the
  same ground. #356 also carries the markup polish (headings, sources rows, code
  background, hidden duration).
- Header bar, composer focus, suggested Ask: #367 and #368 (this pass) and #349.
- A deleted thread's attachments: #364 (this pass) and #351 (DSF01). #364 removes by
  name at once, which the reachability sweep's grace window prevented.
- Linux copy that names the settings file: #365 (this pass) and #353. #353 says the
  settings require a restart; #362 makes "the next question reads the new values"
  true. Reconcile the sentence with whichever lands.
- Positional CLI arguments: #363 (this pass), #288 and #325 (LR02). Three parsers
  for one rule; keep one.
- Level selector: #361 (this pass) and DSF02 (no PR listed).
- The empty state: #366 (this pass) and #339 (readiness caching, L12).
- Accessible names on remove buttons and the non-selectable title: #357 and #359
  (this pass) and #328.

### Remaining findings

### X101 · `--install-shortcut` resets a customised accelerator

Bugs — nice-to-have. Not implemented.

`ShortcutInstaller.install` finds the slot Vervellum owns by name and rewrites its
binding with the default accelerator. The desktop action "Set Up Keyboard Shortcut"
sits in the app icon's context menu, so a binding the reader changed in GNOME
Settings is silently replaced if they press it. `installOnFirstRun` documents the
once-only rule for exactly this reason; the explicit path does not honour it.

Suggested fix: when the existing slot already holds a binding, keep it and report
that binding; set the default only for a slot that has none.

Accept: a second `--install-shortcut` after a hand-made change leaves the change in
place and says which keys are bound; a fresh slot gets the default.

Where: Sources/VervellumKit/Linux/ShortcutInstaller.swift, `install(accelerator:execute:)`.
Effort: S.

### X102 · `--ask` decodes a thread library it never uses

Performance — nice-to-have. Not implemented.

Measured on the release build, this VM, mean of five: `--ask` until the
not-configured exit takes 15 to 33 ms with no library file, 23 ms with 200 threads
and 88 ms with 2000 threads (19 MB file). `LinuxEnvironment` builds the archive and
runs the attachment sweep in the headless path, and `--ask` neither reads nor saves
history.

Suggested fix: give the headless path an environment that skips the archive load
when no page reading of the library is needed, or construct `ThreadArchive` lazily.
Keep the history-off erase, which the setting promises.

Accept: `--ask` startup does not grow with the library; a `historyEnabled: false`
file is still erased on the way past.

Where: Sources/VervellumKit/Linux/LinuxApp.swift, `runHeadless`;
Sources/VervellumKit/Linux/LinuxEnvironment.swift. Effort: S.

### X103 · History is a stack of bordered buttons

Visual issues and layout problems — nice-to-have. Partly addressed by #357 and #367.

Each thread is a bordered button with a separate delete button beside it; the rows
are 76 px tall when the title wraps and there is no hover or selection affordance
beyond the button's own. #357 made the delete button a compact icon; the rows are
still boxes.

Suggested fix: a `GtkListBox` with `GtkListBoxRow`s: native separators, hover,
arrow keys and Return, and a focus model the list does not have to implement. Rows
keep the two-line label (title, "N turns · age") and the delete button; #337 adds a
search entry that fits the same list.

Accept: 200 and 2000 threads open and scroll; arrows and Return open a thread;
Escape and Back return to the composer with the scroll position kept.

Where: Sources/VervellumKit/Linux/LinuxPanel.swift, `renderHistory`. Effort: M.

### X104 · Window size is not remembered

Usability: speed, convenience, clarity — nice-to-have. Not implemented.

`gtk_window_set_default_size(560, 680)` on every launch; libadwaita's automatic
geometry saving is not available without a dependency. A reader who widens the
window for tables gets 560 again next time.

Suggested fix: store width and height through `CorePreferences` (a `rawDouble`
escape hatch beside `rawBool`) on close-request and unmap, and apply them before the
first show; clamp to the monitor. Keep the ~383 px minimum the level row sets.

Accept: a resized window reopens at that size; a size larger than the monitor is
clamped; history off changes nothing here (geometry is not conversation).

Where: Sources/VervellumKit/Linux/LinuxPanel.swift, `init`, `toggle`, `show`.
Effort: S.

### X105 · Every structural snapshot rebuilds the whole thread

Performance — nice-to-have. Not implemented. A20 tracks the same work.

A stage change, a landing source or a notice re-parses the markup of every turn,
re-runs `CitationValidator` per turn, and destroys any text selection the reader
made in an earlier turn. The in-place path covers 10 Hz growth only.

Suggested fix: keep one widget per turn and rebuild only turns whose `ResearchTurn`
changed (the comparison `render()` already makes for the in-place path extends to
all turns); insert with `gtk_box_insert_child_after`. Measure a 50-turn thread with
tables and code before and after.

Accept: a selection in an earlier turn survives a streaming run; the final text is
identical; `Try again` and the draft toggle still work on rebuilt turns.

Where: Sources/VervellumKit/Linux/LinuxPanel.swift, `render`, `turnView`. Effort: M.

### X106 · History builds every row at once

Performance — nice-to-have. Not implemented; latency not measured.

Up to 2000 rows (three widgets each) are built synchronously on entry; the default
limit is 200. A `GtkListView` over a list model recycles rows and is the native fix;
X103 improves the look, not this.

Suggested fix: measure first with a 2000-thread library (the harness in this pass
could not time it reliably), then move to `GtkListView` if the first frame exceeds
about 100 ms on a slow machine.

Accept: opening History over 2000 threads is under 100 ms to first row on the CI
machine; keyboard navigation unchanged. Effort: M.

### X107 · Running threads are invisible from another thread

Missing features — nice-to-have. Not implemented. A36e is the notification half.

After New, a detached run shows nothing: no badge, no marker in History, and
nothing when it completes. The history row shows the archive's age, not "running".

Suggested fix: in the History row, show "running" in place of the age when
`sessions[thread.id]?.isRunning`, and a count of running threads beside the window
title when one is detached. The ticker already runs; it can repaint the row.

Accept: a detached run is visible from History within a second; opening its thread
shows the stream; nothing animates when no run is in flight.

Where: Sources/VervellumKit/Linux/LinuxPanel.swift, `renderHistory`,
`refreshTitleBar` (after #367). Effort: S.

### X108 · No activity cue in the thread while streaming

Novel, delightful, or quirky ideas worth trying — nice-to-have. Not implemented.

The status line ticks once a second and the answer grows, but the thread itself
shows no caret or motion; the `isAnswerGrowth` comment mentions a caret widget
that does not exist.

Suggested fix: append a `▍` to the live answer's markup while the stage is
`.answering`, toggled by the existing 1 Hz ticker, and omit it under the
accessibility setting for reduced motion (GTK exposes it through
`gtk-enable-animations`). Never animate per token.

Accept: the caret appears only while streaming and leaves no trace in the final
text or the transcript; with animations disabled the answer is static.

Where: Sources/VervellumKit/Linux/LinuxPanel.swift, `render`, `tickStatusLine`.
Effort: S.

### X109 · Links in labels cannot be reached by keyboard

Accessibility — nice-to-have. Not implemented. LR03 tracks the same gap.

Pango links in a `GtkLabel` are not focusable: sources and follow-ups are
pointer-only. Every selectable label is a Tab stop, so traversing a long thread
passes through every paragraph to reach the header.

Suggested fix: render follow-ups as `GtkLinkButton`s (a real button carrying the
`vervellum-ask:` URI) and the source list as rows with an Open button; keep the
citations in prose as they are (the sources list is their keyboard path).

Accept: every follow-up and source opens from the keyboard with a visible focus
ring; Tab from the composer reaches the last turn's actions before the thread's
labels. Effort: M.

### X110 · An unreadable settings file looks like an unconfigured panel

Bugs — nice-to-have. Not implemented. A18c is the umbrella.

`JSONFileSettingsStore` reads a file that will not parse as empty and says nothing
in the panel; the empty state then lists every problem as if nothing were set.

Suggested fix: have the store record `readFailure` (file present, would not parse)
and show it first in the unconfigured state, in Vervellum's words, with the path;
keep refusing to write over the file as the setters already do.

Accept: a damaged file shows one line saying so and nothing is overwritten; fixing
the file and asking again recovers without a relaunch (after #362). Effort: S.

- X111 · Turn feedback for commands lives in the thread. See [L15](#l15--keep-short-command-feedback-out-of-the-conversation-transcript).

### X112 · Tab inserts a tab in the composer

Usability: speed, convenience, clarity — nice-to-have. Not implemented. A65 is the
macOS design; #328 changes Tab on Linux.

Observed: Tab in the composer inserts a tab character; Shift-Tab moves focus.
Every visible action after the composer is one Tab away (Ask, then the level
buttons), but there is no designed order and no hint.

Suggested fix: after #328 lands, verify the order Ask, level buttons, header, and
document it in the legend; decide whether Tab in a non-empty composer should move
focus instead of inserting.

Accept: Tab from an empty composer reaches Ask; the order is in `/help`; no
editing key is lost. Effort: S.

### X113 · Slash-command completion on Linux

Missing features — nice-to-have. Not implemented here. #358 (another pass) adds a
palette; `ComposerCommand.offeredRowIndex` is the rule it must grow.

The composer is a `GtkTextView` with no completion; `/help` is the only discovery.
A bare `/` shows nothing.

Suggested fix: a `GtkPopover` under the composer listing `ComposerCommand.catalogue`
matches, highlight and Return per `offeredRowIndex`, arrows per `moveSelection`.

Accept: `/de` and Return finishes the word; Escape closes; IME composition is not
disturbed. Effort: M.

### X114 · Up and Down do not recall earlier questions

Usability: speed, convenience, clarity — nice-to-have. Not implemented. A23a.

`hasRecall: false` on Linux. The composer is the only place a follow-up is typed,
and a question retyped is the common case after a failed run.

Suggested fix: Up in an empty composer walks this thread's questions newest first
(a pure `ComposerCommand`-style rule in Core so macOS shares it), Down returns to
the draft; stop at the ends; never send.

Accept: recall never submits; an edited recalled question ends the walk; a draft
with attachments is not replaced. Effort: S.

### X115 · `--ask` cannot read the question from standard input

Missing features — nice-to-have. Not implemented. OP05 is the same idea.

Suggested fix: `vervellum --ask -` reads the question from stdin up to the context
budget; `-` after a level flag behaves the same.

Accept: piped input is trimmed as typed input is; an empty stdin is the usage error;
binary input is refused with exit 2. Effort: S.

### X116 · Window geometry and the level row's minimum width

Visual issues and layout problems — nice-to-have. Not implemented. G01 verified.

The level row's natural width sets a ~383 px minimum for the window. After #361
the groups wrap, so a smaller minimum is possible: `gtk_widget_set_size_request`
to about 320 px would let a reader keep the panel beside a full editor.

Suggested fix: set a minimum size that fits the header bar and the composer at
140% text; verify at 320 px that nothing clips and the level groups wrap.

Accept: the window can be narrowed to 320 px with every control reachable. Effort: S.

### X117 · Per-block widgets for the answer

Visual issues and layout problems — nice-to-have. Not implemented. A60h and A29 are the
slices, and so is the rule stub below.

One `GtkLabel` per answer gives no hanging indent for wrapped bullets, no bar for
quotations, a ten-character rule stub for `---` and no horizontal scroll for
code. The by-name fixes (#356) made each readable; none is a layout.

Suggested fix: when X105's per-turn widgets land, give code blocks a horizontally
scrolling monospace label with a copy button, `---` a `GtkSeparator`, and bullets
their own rows with an indent. Measure before: the in-place streaming path must
keep updating only the live block.

Accept: long lines in code scroll, copied code is exact, a wrapped bullet keeps its
indent, streaming stays at the in-place path's cost. Effort: L.

### X118 · Keyboard scrolling of the thread

Usability: speed, convenience, clarity — nice-to-have. Not implemented.

Page keys scroll the thread only when it has focus; with the caret in the composer
they move the caret. F14 and the macOS scroll keys (A65) have no Linux counterpart.

Suggested fix: Ctrl+Up and Ctrl+Down (or PageUp/PageDown when the composer is
empty) scroll the thread by a page, through the same window actions #370 added.

Accept: a reader reads a long answer without touching the pointer; the composer
keeps its caret. Effort: S.

### X119 · Running feedback in the title

Novel, delightful, or quirky ideas worth trying — nice-to-have. Not implemented.

With #367 the title bar names the thread. A running turn could prefix the window
title with its stage ("Searching the web · Thread title"), which is what the
window list and the GNOME top bar show while the panel is behind the editor.

Suggested fix: `refreshTitleBar` takes the stage from the running turn; the
ticker's 1 Hz repaint already runs.

Accept: the title shows the stage within a second of a change and the plain title
within a second of the run's end; no answer text ever reaches the title.
Effort: S.

### X120 · A one-line verdict tally on finished turns

Novel, delightful, or quirky ideas worth trying — nice-to-have. Not implemented.
A60b is the distribution bar.

Suggested fix: under the trail, "5 claims: 1 supported, 1 contradicted, 1 mixed,
1 not established, 1 opinion", each count in its verdict colour with the glyph, so
the state of the evidence is glanceable without scrolling to Claims.

Accept: the tally is derived from `findings` only, carries no truth claim beyond
the words, and is omitted when there are no findings. Effort: S.

### X121 · The time of day on each turn

Novel, delightful, or quirky ideas worth trying — nice-to-have. Not implemented.
macOS has #216.

Suggested fix: the trail opens with `askedAt` as a local time; `DateFormatter` per
use on Linux (not thread-safe).

Accept: the trail reads "14:32 · 3 searches · …"; history-off changes nothing (the
time is already on the stored turn). Effort: S.

### X122 · AppStream screenshots and validation

Documentation — nice-to-have. Not implemented. MF05 and L12 are adjacent.

The metainfo carries no screenshots, so a software center shows an empty gallery.
The repository's screenshot is of the macOS panel.

Suggested fix: capture the Linux window in a real GNOME session in light and dark
and reference them from the metainfo by URL; run `appstreamcli validate` in the
Flatpak job.

Accept: the Flatpak job fails on invalid metainfo; the screenshots show the Linux
window. Effort: S, needs a GNOME session.

### X123 · First-run keyring prompt on a locked keyring

Performance problems, stuttering, and jank — nice-to-have. Not implemented. A17
is the umbrella; observed in code, not reproduced.

The first render of an empty panel calls `ProviderReadiness.problems`, which asks
the secret store for the search key; on a locked login keyring that is an unlock
dialog before the reader has done anything, and a synchronous `secret-tool` up to
two seconds.

Suggested fix: show the window first and resolve readiness on a worker, publishing
the empty state when it answers (the shape #339 gives the caching); or skip the
keyring probe until the first question when the key is not in the environment.

Accept: the window appears within one frame of the shortcut; an unlock prompt,
if any, follows the first question rather than the launch. Effort: M.

- X124 · The composer has no placeholder. See [DSF04](#dsf04--give-the-empty-gtk-composer-a-visible-target).

- X125 · A verdict's citations open nothing. See [MF02](#mf02--make-finding-citations-open-their-evidence).

### X126 · Settings file edits and `textScale`

General issues — nice-to-have. Not implemented. The rest of A18c.

After #362, a `textScale` edit is read before the next question but the stylesheet
is applied once at construction, so the thread does not rescale until relaunch.

Suggested fix: re-apply the stylesheet when `preferences.reload()` changes
`textScale` (the provider path already notifies through `onChange`).

Accept: editing `textScale` to 1.2 rescales the thread on the next render; a bad
value is clamped as before. Effort: S.

## SWE 2.1 Linux pass (2027-01-02)

This pass reviewed the Linux GTK application, CLI, packaging and the shared Core at
`e38090a`. It was a static review: the host had no Linux GUI and no working Docker
daemon, so observations below are source-verified unless marked as needing a rendered
or live-system check. The full `tmp.md` working document is intentionally not
committed; this section keeps its durable implementation boundaries and cross-references.

### Open implementation index

Check these overlaps before integrating the Linux changes.

- Use one Quit route for #371 and #295. Test with and without a running
  instance, and keep Hide distinct from Quit.
- Preserve the accessible names from #375 when choosing the icon buttons
  in #357. Check the queue and History actions with Orca.
- Reconcile #376 with #351 and #364 under DSF01. Test rollback after a
  failed write and recovery from a backup before erasing attachment bytes.
- Choose one confirmation for deleting a thread across #381, #287, #294,
  #303, #329, #331, #337 and #351. Preserve Cancel as the default and verify
  the target thread again on confirmation. Test Delete all separately.

| Existing backlog item or finding | Open PR | Scope and remaining boundary |
| --- | --- | --- |
| MF01 | #369 | Render each sent attachment's kind, name and size beneath its Linux question. This is the simpler record-only implementation; it does not sample storage state or add previews. Compare with #302 before merging either. Shared transcript export still omits attachment names. |
| A76, part of A40 and L06 | #371 | Add `vervellum --quit`, expose the matching desktop action, rename the in-window Close button Hide, validate the action contract in CI, and scope README feature claims. A visible in-app/native Quit menu command and first-run shortcut recovery remain open. |
| A63 | #374 | Read text paste explicitly, redact through shared `SecretRedactor`, insert the result and show the redaction count. The load-bearing GTK boundary is the `paste-clipboard` keybinding signal: when redaction is on, it must be claimed for every clipboard flavour, because GTK's default handler would otherwise insert the text flavour before the asynchronous redacted read finishes. Compare with #338 before merging either. |
| LX05 and A28 accessibility slices | #375 | Name icon-only history-delete and queue-remove controls through shared compact-button helpers. This does not settle target size, symbolic icons, composer labelling or level checked-state semantics. |
| L09/F01 | #376 | Flush the archive deletion synchronously, then sweep only newly unreferenced attachment bytes when the trust/read-only/erase-failure gates allow it. This implements immediate erasure, but DSF01's backup-recovery policy is still not settled: the rotated `.bak` can still name the deleted thread after its bytes are gone. Do not treat this as the final retention design. |
| SW01 below | #377 | Truncate queued questions honestly: the ellipsis counts inside the visible character budget and the full question is the row tooltip. Other clipping sites remain part of SW01. |
| A30a freshness slice | #378 | Subscribe the panel to archive changes, hop through `GTK.onMainLoop`, and rebuild visible History only when row-visible metadata changes. This is not search, virtualization, focus preservation or a relative-date ticker. Compare with #318/#331 before merging. |
| A40 release-gate slice | #379 | Copy the pull-request Linux verification steps into the tag workflow: release build, tests, fixtures, dependency discovery, Xvfb GTK checks, desktop validation, package/install checks and Flatpak smoke coverage. The workflow is tag-triggered, so PR CI cannot prove the edited path end to end. |
| A17 responsiveness slice | #380 | Construct the research environment inside the research task rather than on the asking/GTK thread, and read each selected credential account once instead of once as a scalar and again through its fallback chain. Locked-keyring UX, deletion reporting, backend reporting and fully asynchronous secret-service acquisition remain A17. |
| A13/A28/L09 privacy slice | #381 | Use native `GtkAlertDialog` confirmation with Cancel as both Escape and Return default before deleting one thread; add a visible Delete all control that erases the thread library first and attachments only after that succeeds, then reports partial failure in History. It discards live sessions so detached runs stop. It uses existing `AttachmentStore.removeAll` semantics, so N23 remains; per-thread backup policy remains DSF01. |

### Cross-references rather than duplicates

The rest of the pass's findings were already present in the backlog and should be
consolidated there rather than copied into new entries:

- Linux history search, keyboard navigation, eager row construction and scan cost:
  A30a, R06, X103, X106 and DFL02. Any implementation must avoid a synchronous
  full-library scan on every GTK keypress.
- Settings fragility, malformed-file visibility, native setup, keyring onboarding and
  `textScale` reload: A18c, A30, X110, X123 and X126. These are architectural UI work,
  not documentation-only fixes.
- Stop keyboard control and IME confirmation: A24. Do not consume Return or add a Stop
  chord before the GTK input-method route is verified.
- Slash completion and command discovery: A23a, L06 and X113.
- Automation-shaped CLI output and stdin: A44, OP05 and X115. JSON needs a versioned
  success/failure/partial-output contract, not an ad-hoc transcript wrapper.
- Visual density, theme-contrast risk, symbolic icon treatment, level wrapping, table
  shape and per-block layout: A27, A60h, G01, G03, G04, X116 and X117. In particular,
  hard-coded secondary/verdict colours must be measured in rendered light, dark and
  high-contrast Adwaita rather than adjusted by taste.
- Full-thread rebuild cost, focus/selection loss and markup reparse cost: A20, C07 and
  X105. Measure long synthetic threads before redesigning.
- Resident-process memory and retained sessions/queued attachment bytes: A83 and A83a.
  This needs a lifetime audit, not a quick eviction patch.
- Synchronous attachment-byte writes at turn creation: C04. The ordering contract is
  real: bytes must exist before a persisted turn can name them, so do not casually make
  the write asynchronous.
- Linux stderr/logging documentation, release documentation drift and secret-tool
  onboarding: A40 and A30.
- Duplicate-question reuse, thread export, completion notification, native GNOME search
  and cost transparency: L08, A46, A36e, A30a and MF06. These remain delight/product
  ideas rather than defects.

Positive design to preserve: reverse-DNS desktop/D-Bus/WM-class identity is consistent;
desktop action identifiers are deliberately matched to GAction names; validation is in
CI; shortcut installation distinguishes a failed `gsettings` read from an empty list;
and first-run installation does not overwrite a customised binding. Do not “fix” the
ordinary Wayland window into a fake always-on-top overlay.

### SW01 · Audit Linux text clipping for honesty

Usability — nice-to-have. Queue rows are covered by open #377; the broader audit is not
implemented.

Queued questions used `prefix(90)` with no ellipsis or expansion path, making a
copied question look shorter without saying so. The same rule applies wherever Linux
clips or truncates user/evidence text: the ellipsis must be inside the visible budget,
the full text must be reachable through a tooltip, detail view or copy action, and
evidence must never be silently discarded.

Suggested fix: audit `prefix`, fixed-width labels, Pango ellipsization and manual
truncation in `LinuxPanel`/`PangoMarkup`. Prefer toolkit ellipsization for layout, and
use explicit plain-string truncation only where markup boundaries make it necessary.
Keep `PangoMarkup.truncated` as the pure tested rule for the manual case.

Accept: synthetic long questions, attachment names, source titles and queue rows never
look complete when they are not; full content remains available without opening a
browser; markup-shaped text cannot break Pango escaping. Effort: S.

### Verification gaps specific to this pass

No claim in the open implementation index has been visually exercised on a real Linux
desktop. In particular, verify `GtkAlertDialog` presentation and keyboard defaults,
the redacted-paste boundary with Ctrl+V/Shift+Insert/context-menu paste, History row
focus after refreshes, attachment row wrapping at long names, the Delete all outcome
copy, and release workflow behavior on an actual tag. Almost all CI/review jobs were
still queued at handoff because of infrastructure congestion; queued is not passed.
