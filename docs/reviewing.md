# Reviewing a pull request

What a review of a change to Niche checks, in the order to check it, and what decides whether it
gets in. It applies to contributors' PRs and to our own work alike. The rules come from
[CONTRIBUTING.md](../CONTRIBUTING.md), [architecture.md](architecture.md) (the layers) and
[testing.md](testing.md). This page says how to check them.

A review ends with one of four verdicts: **merge**, **merge with a fixup** (we push the small
fix to the branch ourselves), **changes requested**, or **close**. Each verdict says which items
below passed, which failed, and how each was checked.

## 1. Fit

- **One thing.** A PR that also refactors, renames or reformats around its change is split, or
  the extra part is dropped.
- **In scope.** No cloud AI, no account, no server, no telemetry: nothing leaves the Mac
  (CONTRIBUTING.md has the one exception, Tidy Tabs on Apple Intelligence). A feature bigger
  than a bug fix had an issue or a discussion first.
- **Off-limits unless it's the point:** the release pipeline, signing, the CEF pin in
  `scripts/fetch-cef.sh`, `scripts/cef-patches`. A change that needs a new CEF patch is
  discussed before it's written; the maintainer builds CEF.
- **No secrets** in code, fixtures or test data, and no real browsing data in `Tests/Fixtures`.

## 2. Design

Niche began by matching Arc, feature by feature. That is done: [design.md](design.md) is the spec
now, and what Niche already does is the baseline.

- **It uses the parts there are.** Colours, type, radii, spacing, icon sizes and timings come from
  `Design`; rows, cards, menus and dialogs from the components the rest of the app uses. A new look
  for something that already has one is a request for changes.
- **It reads without explanation.** The title says what a control does. A sentence under it is for a
  question the title leaves open.
- **It answers at once.** Hover, press and selection show in the same frame; motion follows
  design.md's timings and stands still under Reduce motion.
- **The PR shows before and after**, in light and dark, at 1x and 2x (a glyph that matches at 2x can
  land between pixels on a 1x display), and a clip for motion. Judge an animation from a
  recording, frame by frame, not from watching it.
- **A measured number stays measured.** Some timings and sizes were measured from Arc and say so in
  a comment; the measurements are in [arc-reverse-engineering.md](arc-reverse-engineering.md) and
  [arc-parity.md](arc-parity.md). They can change for something better, on purpose and with the
  comment updated, never by accident.

## 3. Native and fast

Niche is AppKit and Core Animation wherever speed shows. When the sidebar list, space pager,
pane toolbar and command bar rows moved from SwiftUI to AppKit, the time the main thread
spent on six space swipes went from about 1900 ms to 440 ms. Keep it that way.

- **AppKit for anything repeated, scrolled or animated:** sidebar rows, lists, toolbars, glyphs,
  anything that moves with a gesture. Rows are layer-backed views reused by key. SwiftUI is fine
  for forms and one-off panels (Settings, onboarding, import, the space editor, the Library)
  where nothing runs per frame. A new SwiftUI view inside the sidebar list, or an
  `NSViewRepresentable` per row, is a request for changes.
- **Layers over views** for the parts of a glyph or row: `CAShapeLayer`, `CAGradientLayer`, a
  `CALayer` with `contents`. No `NSImageView` or extra subviews where a layer does.
- **Nothing expensive per frame or per update.** Rasterize an image once and cache it, keyed on
  what changes it (image, colour, size, backing scale). Guard model updates with equality before
  touching views. No layout passes, path rebuilds or image draws on animation frames or scroll.
- **Core Animation hygiene.** A colour or opacity change on a layer we own runs in a
  `CATransaction` with actions disabled, or it animates for 0.25 s (lint:
  `layer-colour-outside-transaction`). An animation that should animate says so explicitly.
- **Pixel-aligned at 1x.** Sizes and positions land on whole pixels (`px()` rounding as in
  `FolderGlyphView`). Fractional SF Symbol sizes and drawing-handler images drawn into an
  `NSImageView` look thin and off-centre at 1x.
- **The main thread never waits** on disk, the network or a Chromium round trip. Timers go
  through the app's `Scheduler` (lint: `timer-outside-scheduler`).
- **Memory and process counts stay flat.** Closing tabs returns helper processes to baseline;
  scenarios check this. Anything that holds a page, a profile or a large image says when it
  lets go.

## 4. Code

- **Layers ([architecture.md](architecture.md)).** Decisions with no window or page go in NicheCore with a
  test; a type that needs AppKit for part of its job is split; a decoder reads only its own
  file; NicheCore never imports AppKit (lint: `core-platform-import`). A PR that touches one of
  the "known exceptions" may move that piece; it doesn't have to.
- **Data-folder formats.** A change that makes `sidebar.json`, `settings.json`,
  `windows.json` or the other files load differently updates the fixtures in
  `Packages/NicheCore/Tests/NicheCoreTests/Fixtures/Model` and says why in the PR. Old files must
  still load.
- **Matches the code around it.** Naming, structure, comment style. Doc comments say *why*,
  and an Arc-derived value says where it came from. No dead code, debug prints, commented-out
  code or leftover flags.
- **Correct in the cases that aren't the demo:** light and dark, every theme and the White and
  Black folder icon styles, 1x and 2x and moving between them, row reuse (a row taking a
  different item must drop the old one's state), empty and huge inputs, a window that isn't key.
- **Security.** Pages never reach `niche://` actions or native APIs they shouldn't
  ([SECURITY.md](../SECURITY.md)); nothing new is written outside the data folder; downloaded
  or imported data is treated as untrusted.
- **Small enough to read.** Moving code between files is fine when the PR says so, and the
  review diffs the moved code against the original rather than reading it as new.

## 5. Tests

- **A bug fix comes with a test that fails without it** ([testing.md](testing.md) rule 5).
  Don't take the PR's word for it: put the bug back (revert the fix, or re-create the defect in
  the new code) and run the test. It must fail with a message that names the bug.
- **The right layer.** A decision is a table test in NicheCore. A view's contract (its layer
  tree, geometry, pixels) can be a harness that compiles the production file on its own, like
  `scripts/test-folder-glyph.sh` or `scripts/test-peek-dim-panel.sh`. A journey is a scenario.
  No test hooks added to windows just to reach a decision (testing.md rule 2).
- **A new harness is wired in:** a `suite` line in `scripts/test.sh`, `NICHE_TEST_SWIFTC_FLAGS`
  and `NICHE_TEST_KEEP` in its script so the sanitizers and coverage see it, and a line in
  [development.md](development.md#tests).
- **Gates:** changed lines under test ≥ 70 %, NicheCore ≥ 85 % (`scripts/coverage.py`). No
  sleeps, no wall clock, no assertions on a fake's bookkeeping alone.
- **Issues are locked.** A fix for a GitHub issue tags its test `.bug(".../issues/<n>")` (or
  `// promise: #<n>`) and runs `scripts/promises.py --update`. A PR that changes a locked test
  is changing behaviour that shipped: stop and ask the maintainer (testing.md rule 8).
- **What no test can reach** (a real site, the GPU, a person's eye) is a line in
  [release-checklist.md](release-checklist.md), and the PR says so.

## 6. Run it

- **Merge it with current `main` locally and run `scripts/test.sh`.** A green CI on an old base
  isn't enough.
- **Build it and look at it** (`scripts/build.sh`, a test copy with its own `NICHE_DATA_DIR`).
  Check the change itself, the states around it (open and closed, hover, selected, light and
  dark, 1x and 2x). Tests passing is not validation.
- **Scenarios** for anything touching tabs, windows, the sidebar store or start-up:
  `scripts/scenario.sh <name>` on a release build.

## 7. Docs and follow-through

- New behaviour is described where people look: `docs/` for developers, the README for users.
- A UI change shows a before and after screenshot in the PR.
- When it merges: squash-merge with the author kept as author, reply on the PR (and the issue)
  saying what got in and any fixup we made, and credit the author by name in the release notes
  of the release that ships it.

