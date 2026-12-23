# Developing Niche

Notes for working on the code. How to send a change is in
[CONTRIBUTING.md](../CONTRIBUTING.md); the layer rules are in
[architecture.md](architecture.md).

## Build

    scripts/build.sh          # fetches CEF on first run, builds build/Niche.app
    scripts/build.sh debug    # debug build
    scripts/run.sh            # build if needed, then open; --rebuild [debug] forces a build
    scripts/dev.sh            # dev loop: debug NicheDev.app, rebuilds + relaunches on save (~4 s)
    scripts/dev.sh --once     # build and launch NicheDev.app once, logs in this terminal

`just` lists all of the scripts below with what each does (`brew install just`; the
[justfile](../justfile) is one recipe per script). A recipe passes its arguments on, so
`just build debug` runs `scripts/build.sh debug`. CI calls the scripts directly, and so can
you.

Requirements: macOS 14+ on Apple silicon, Xcode 16+, CMake (`brew install cmake`) and
[rustup](https://rustup.rs) for the filter engine. `scripts/build.sh` builds for this Mac;
releases are universal (`NICHE_UNIVERSAL=1`, see [release.md](release.md)).

`scripts/fetch-cef.sh` pins the CEF version and downloads it into `vendor/cef` (not
committed). It fetches Niche's own CEF build, made by `scripts/build-cef.sh` with H.264/AAC
and the patches in `scripts/cef-patches` and published as a `cef-*` release by
`scripts/publish-cef.sh`; `CEF_URL` points it at Spotify's stock build instead. A daily workflow (`.github/workflows/cef-updates.yml`) opens an
issue when a newer stable CEF is out; `scripts/update-cef.sh` moves the pin.

## Layout

- `Sources/Niche` — the app: `App` (delegate, key bindings), `Services` (sidebar store,
  persistence, import, updates, extensions, live folders), `UI` (sidebar, command bar, split
  view, windows, settings, onboarding), `Perf` (the recorder, [performance.md](performance.md))
- `Sources/NicheCEF` — Objective-C++ bridge between Swift and CEF
- `Sources/NicheHelper` — Chromium subprocess executable
- `Sources/NicheShields` — Rust: the filter engine ([shields.md](shields.md))
- `Sources/Niche/Services/WebKit` — the WebKit page that DRM services open in
  ([protected-media.md](protected-media.md))
- `Packages/NicheCore` — models and decisions with no AppKit or Chromium (the sidebar model,
  settings and the other data-folder files, Air Traffic Control, live folder data, key chords,
  space themes, Arc theme import, the favorites grid), visible in every `Sources/Niche` file.
  The layer rules are in [architecture.md](architecture.md)
- `Tests/` — the harnesses that compile production files against fakes, and the smoke test
- `resources/` — app icon, brand PNGs, licence notices, the list of filter lists Shields is built from (`shields/lists.json`)
- `scripts/` — build, release, CEF and test tooling
- `docs/arc-reverse-engineering.md` — measurements of Arc that some of Niche's numbers come from
- `docs/release.md` — signing, notarization and the release workflow
- `vendor/cef` — CEF binary distribution (fetched, not committed)

Data lives in `~/Library/Application Support/Niche`: the sidebar and archive as JSON,
`keybindings.json`, cached favicons, the logs and a Chromium profile folder. Delete it to
start over.

`niche.log` is Niche's own log: each tab's page opening, showing, loading, failing to load (with
the net error and the extension that set the proxy) and closing, and three seconds after a tab
comes on screen and its page has loaded, what the page holds (`blank`, `visibility`, element
and body child counts, `painted` for a first contentful paint, `frameRate` for the animation
frames it got in half a second, `video` for the first video's dropped/total frames) and where Niche put it (view size, `window=covered` when another
window hides it, `display=` the refresh rate of the display it is on). A visible page with
`frameRate=0` was never asked to draw; frames without `painted` never reached the screen. `chromium.log` holds Chromium's warnings,
failed page loads and crashed renderers. Each launch keeps the last one's as `*.previous.log`.
Logs name sites by host only. Help ▸ Export Diagnostics… zips both with the GPU report,
the displays and their refresh rates, whether Stage Manager is on, the on-screen pages' state, settings, extensions and the last week's crash reports, with
addresses cut to their host; `niche://debug?exportDiagnostics=<path>` does the same without
the save panel.

## Tests

    scripts/test.sh                  # everything below except the smoke test, in seconds
    scripts/test.sh core             # only Packages/NicheCore
    scripts/test-folder-glyph.sh      # folder emblems: layer projection, colors and Retina resolution
    Tests/smoke-launch.sh            # launches build/Niche.app three times, about 30 s
    scripts/scenario.sh all          # user journeys in build/Niche.app, about 6 minutes
    scripts/scenario.sh sleep-tabs   # one of them (Tests/Scenarios/<name>.scenario)
    scripts/coverage.py              # line coverage, and the changed-lines gate against origin/main
    scripts/coverage.py --base <ref> # the same against another base (CI passes the PR's)
    scripts/fuzz.sh                  # mutated importer fixtures under AddressSanitizer
    scripts/mutate.py [word]         # mutation testing of the pure code, about an hour; a word limits it

[testing.md](testing.md) has the rules, the layers, the gates and how to write a scenario.

CI runs the same tests on every pull request and push to main (no CEF download), once, through
`scripts/coverage.py` plus `scripts/lint.py`, and the smoke test on the app it builds. A change
to Markdown or `docs/` alone runs nothing.

- `Packages/NicheCore` (`swift test --package-path Packages/NicheCore`): a package of its own, so
  its tests build without `vendor/cef`. Code that decides something without a window or a
  page belongs here, with a test: a layout rule, a mapping from Arc's or Chromium's files,
  a policy. An expected value that was measured rather than chosen says where it was measured
  (`docs/arc-reverse-engineering.md`); fixtures hold Arc's own JSON, trimmed to what is read.
  `Fixtures/Model` holds data-folder files, current and older shapes, each with what Niche
  saved after loading it (recorded before the model moved here, #51).
- `Tests/test-browser-manager.sh`, `scripts/test-floating-sidebar.sh`,
  `scripts/test-extension-popup-candidate.sh`, `scripts/test-extension-state.sh`: compile a
  few production files with `swiftc` against fakes (`Tests/BrowserManagerSupport` stands in
  for NicheCEF and the rest of the app). When the manager calls something new from the app, add
  a stub to `AppServices.swift`.
- `scripts/test-store.sh`: the real `SidebarStore`, `AppComposition` and importers on a
  `ManualScheduler`, against the made-up Arc and Chromium profiles in `Tests/Fixtures`.
- `scripts/test-policies.sh`: the decisions pulled out of the window controllers
  (`ExtensionLaunch`, `DevToolsToggle`, `FeatureFlags`).
- `scripts/test-folder-glyph.sh`: the standalone folder component's real AppKit layers and image
  pixels: emblems follow the front panel's perspective, keep their colors and proportions, and
  update at 1x/Retina. No CEF or visible window; coverage uses the same harness as `scripts/test.sh`.
- `scripts/test-perf.sh`: the performance recorder on a real main run loop: injected stalls,
  hang files with a `sample` stack, the session marker, ownership, the recording switch
  ([performance.md](performance.md)).
- `scripts/lint.py`: Niche's own rules (testing.md), checked by `scripts/test.sh`.
- `Tests/smoke-launch.sh [app]`: starts the app on a throwaway data folder with no pages,
  with a page opened, then with it restored, and quits it like ⌘Q after a settings write.
  It fails on a crash, a hang, an error exit or a new crash report, which is how a `CHECK`
  inside Chromium shows up. Its own data folder lets it run next to your daily Niche.

What none of these see: compositing (the sidebar blur), fullscreen spaces, and how real sites
behave. Check those by hand, and say how in the PR.

Scenario hooks for a command file (`niche://debug?…`): `checkStore=1` logs a fault per broken
sidebar link, `pageJS=<js>` runs script in the focused page, `installExtension=<folder>` and
`removeExtension=<id>`, `extensionAction=<id>`, `fullscreen=1|0`, `appActive=1|0` (the sidebar drawn as if
Niche were in front or behind, e.g. the download bin's dimming), `windowSize=1280x800`,
`snapshot=<ViewClass[,n]>&out=<png>`, `sleepTabs=<seconds>` (the 10 tabs used last too), `memoryPressure=warning|critical` (one
memory-pressure sweep at that level, if Settings ▸ Tabs has it on), `stall=<ms>` (blocks the main
thread), `perfReport=<path>` (the recorder's perf.json now), `systemAppearance=light|dark|system`
(the appearance Auto space themes follow, without changing the Mac's), `themeEditor=1` (Edit
Theme Color… for the focused space), `sidebarShown=<label>` (whether the window shows its sidebar,
and the View menu's Hide/Show Sidebar row: its title and the key it answers to, an App Shortcut's
when one names it), `relaunch=1`, `quit=1`, and `nowPlaying=state|toggle|next|previous|pip|dismiss` (the sidebar player's
newest card, then a `Niche nowPlaying[<label>] <host> playing=… prev=… next=… video=… pip=…` line per card
on stdout; `&label=` tells checks apart).

## Running a test instance

`scripts/dev.sh` builds a separate `NicheDev.app`, including Sparkle, without a production
update feed or URL registrations. The script runs it on `build/dev-data` (set `NICHE_DATA_DIR`
for another profile); opened directly from Finder, NicheDev uses `~/Library/Application
Support/NicheDev`, never the installed Niche's profile. Ad-hoc development builds use a mock
encryption key for fresh profiles; use test data and do not copy a daily browser profile
or real credentials into them.

On 13 Nov 2026 pages stayed blank (`painted=0 frameRate=0` in `niche.log`) whenever the dev
profile was on an external volume, the same profile copied to the internal disk painted. Until
that is understood, keep `NICHE_DATA_DIR` on the internal disk when the checkout is on an
external one: `NICHE_DATA_DIR="$HOME/Library/Application Support/NicheDev" scripts/dev.sh`.

The dev bundle records the CEF download source and Sparkle version. Changing either
pin refreshes the bundled frameworks, including an engine rebuild with the same CEF
version but a new release suffix. The watcher notices changes to both fetch scripts.
Compilation happens before the running dev instance stops; bundle replacement happens
only after it has quit. Quit any separately launched NicheDev before starting another dev
script, so it cannot overwrite a framework still in use.

Niche is single-instance and the installed copy receives every `niche://` URL, so test a
build next to your daily Niche with its own data folder and a command file:

    NICHE_DATA_DIR=/tmp/niche-test NICHE_COMMAND_FILE=/tmp/niche-test.cmd build/Niche.app/Contents/MacOS/Niche &
    echo "niche://action/newTab" >> /tmp/niche-test.cmd

Every line appended to `NICHE_COMMAND_FILE` is handled like a `niche://` URL, including the
scripting hosts below.

To measure smoothness, add `NICHE_HITCH_LOG=/tmp/niche-hitch.log`: every main-thread stall of
8 ms or more is logged (`<seconds> stall <ms>`), with each command-file line as a
`mark` between them. The main thread is also Chromium's browser UI thread, so a stall
there delays input and scrolling too. Compare builds by running the same command
script against each.

`NICHE_TEST_BACKGROUND=1` keeps a test instance behind whatever you are using: its windows
open at the back and it ignores every request to activate (Chromium's included). Launch it
with `open -g -n --env …` so macOS doesn't bring it forward either. Two command-file hooks
drive the sidebar without touching the pointer: `niche://debug?swipe=-14,22` plays a space
swipe (22 trackpad samples of 14 pt) and `niche://debug?scroll=30,30,150,700` scrolls the
scroll view at x 150, y 700 of the window (from its top left) 30 pt a frame for 30 frames.
Measure them with `sample <pid> 6 1` and compare the main thread's busy time between builds.

Tidy Tabs needs Apple Intelligence. `NICHE_TIDY_FAKE_MODEL=1` stands in a model that groups by
site (after a 1.6 s pause), so a test instance on any Mac shows the button, the squiggle and the
groups, Tidy Tab Titles names a pinned tab after its title's first part and Tidy Downloads tidies a
download's file name by hand; `NICHE_TIDY_FAKE_MODEL=off` (or `preparing`, `ineligible`) shows Settings ▸ Intelligence as a Mac
without Apple Intelligence would. `niche://debug?tidy=1` runs Tidy on the window's space without
hovering the divider, `niche://debug?undoTidy=1` is ⌘Z's undo and `niche://debug?settingsPane=max`
opens Settings on a pane (`max` is Intelligence). `settingsSearch=<text>` types in its search
field and `settingsFind=<words>` opens the best match and lights its row; in a background test copy
the window opens without taking the keyboard.

Bars and windows: `barColor=<label>` logs the page bar's colour (`bar[<label>] #RRGGBB`), and
`littles=<label>` each Little Window as `framed` (its page in its own frame, the window in front),
`behind` a browser window, or `adrift` with what is out of place.

Downloads and privacy: `downloads=1|0` opens the downloads tray, `downloadsHover=<row>` shows a
row's buttons as the pointer would (0 is the top row, -1 none), `downloadAction=<DownloadAction>&row=<n>`
runs a row's action, `downloadsClear=1` is the tray's Clear and `downloadsList=<label>` logs the
rows by state. `privacyPanel=1|0` opens or closes the privacy panel (`light`/`dark` draw it in that
appearance), `privacy=<label>` logs what Niche has recorded for the page on screen (panel open
or not: every page is recorded), and
`privacyRule=<choice>&party=<id>`, `privacyProtection=off|on` and
`privacyMode=off|basic|optimal|complete` do what its buttons and its filtering slider do
([privacy.md](privacy.md)); `filteringMode=basic|optimal|complete` is Settings ▸ Privacy's slider
for every site and `shieldsExtra=<id>&on=1|0` a switch of "More lists" (Filter lists ▸ Manage…). `shields=<label>&url=…&page=…&type=script` logs what the filter engine
says about a request, and without `url` how much is loaded ([shields.md](shields.md)). A test
instance takes its filter lists from `NICHE_SHIELDS_SOURCE` (a `file://` folder, or `off`), never
the network. A test site with third parties is the run's own server under other
names: `--host-resolver-rules="MAP *.test 127.0.0.1"` on Niche's command line.

Tabs on top: `niche://debug?windowLayout=top|sidebar` sets where the tabs are, as Settings ▸
Appearance does; `tabStrip=<label>` and `bookmarksBar=<label>` log what the strip and the bar
show (counts, the selected index, a tab's width, whether titles show and the run scrolls, the
chrome's height, whether the traffic lights and the sidebar show). `newSpace=<title>&preset=<n>`
adds a space in one of the preset themes and puts it in front, and `onboardingStep=cover|privacy|
personalization|outro` opens the onboarding at that step.

`niche://debug?dragEnd=<text>` ends a drag of the window's tab whose URL holds the text, let go
with nothing taking it, the way a drag out of the sidebar ends: outside every Niche window it opens
in a new Blank Window (`&at=x,y` picks the point, from the screen's top left).
`niche://debug?blankMoveTo=<n>` picks the nth space in the Blank Window's "Move to…".
`niche://debug?browserWindows=<label>` logs each browser window's kind (normal, blank, incognito),
space, tabs, open tab and frame; niche.log gets the kinds and counts only.

`niche://debug?menuAt=315,24` opens the menu a click at that window point would open (the
developer-mode ⌄ here), and `&button=right` the context menu, a tab row's for instance.
`&target=little` aims at the newest Little Window instead (its profile chip, for one).
Posted mouse events don't reach Niche's views and the rows have no AX menu action, so this is
the way to check a menu without the pointer. The menu shows up on screen. While it's open,
it is an AXMenu child of the app: each item's `AXMenuItemCmdChar`, `AXMenuItemCmdModifiers`
and `AXMenuItemMarkChar` give its shortcut and checkmark, and AXCancel closes it (a posted
Esc doesn't). The first menu after a launch can close before AX sees it, so open it again.

The sidebar's tab list and space pager are AppKit (`UI/Sidebar/List`): rows are plain
layer-backed views rebuilt from the store when it changes, a swipe moves the pager's layers
and the window tint (`PagedGradientView`) in Core Animation, and SwiftUI keeps the favorites,
space header, top bar and dock.

Pages are embedded in their pane cards (`EmbeddedPages.swift`), in browser windows and
Little Windows (a Peek is one) alike: Chromium's page views move from their Chrome window into the card, and the Chrome
window stays behind empty, click-through and never key. A page laid over a window instead of in it
could end up above the window's own frame, which hid a Little Window's traffic lights and took its
clicks. Pages go back into their window while DevTools is open.
`NICHE_EMBED_PAGES=0` (or `defaults write com.niche.browser embedPages -bool NO`) keeps pages in
their own child windows, for comparing the two.

A page's Chrome window is made 10 pt wide. A tab opened in the background is given the size of the
page in front as it is made (`BrowserManager.sizeNewPage`), so sites lay themselves out once and for
the right width. A Little Window's DevTools never dock: they float (`FloatingDevTools`), as a tab's
do once undocked.

A hidden Chrome window must have nothing to do. Anything Chromium shows in it (a pinned extension's
button in its toolbar, say) lays it out again on every frame, for every open page, and the main
thread is Chromium's UI thread too: pages stop answering. The `idle-cost` scenario watches for it.

### Cleaning up after test copies

A renamed test copy leaves files outside its own folder: a 300 MB–1 GB code sign clone in
the per-user temp folder when it's killed instead of quit, plus caches, preferences and
LaunchServices entries under its bundle id. Dozens of them filled a 460 GB disk. Give a
copy a bundle id starting with `com.niche.browser.test.` (or another `com.niche.browser`,
`com.niche.test.`, `app.nichebrowser.` or `dev.niche.` id), quit it through its menu rather
than killing it, and delete it when you're done.

`scripts/clean-test-leftovers.sh` removes what's left: clones no process has open, the data
of test bundle ids that aren't running, Claude Code scratchpads of this repo that haven't
changed for a day, and LaunchServices entries of deleted Niche bundles. It never touches
the installed Niche's ids, NicheClip, a running app or anything changed in the last hour. Use
`--dry-run` to see what it would do. In Claude Code it runs in the background at most every
30 minutes as a Stop hook (`.claude/settings.json`), and the log of the last run is
`$(getconf DARWIN_USER_TEMP_DIR)niche-clean-test-leftovers.log`.

## Scripting hooks

Niche registers the `niche://` scheme so it can be driven from a shell:

    open "niche://action/newTab"              # any action id from KeyBindings.swift
    open "niche://commandbar?query=github"    # open the command bar with text
    open "niche://open?url=https://example.com&background=1"
    open "niche://open?url=https://example.com&little=1"   # in a Little Window
    open "niche://open?url=https://example.com&space=<space id>"   # in that space (its id in sidebar.json)
    open "niche://import?source=arc&archive=1&settings=1"  # headless import
    open "niche://dismiss"                    # close sheets, command bar, find bar

Links from other apps and browsers only reach `commandbar`, `dismiss` and `open` with an
http(s) URL; pages inside Niche reach none of them. The rest (`action`, `navigate`, `key`,
`import`, `debug`) run scripts and DevTools Protocol commands, so they need either
`defaults write com.niche.browser scriptingURLs -bool YES` or a test instance's
`NICHE_COMMAND_FILE`. See `AppDelegate.isUserFacing` before adding a host.

## Rendering calibration

`open "niche://debug?lift=0&liftInactive=0.75&alpha=1&material=13&state=follows&appearance=dark"`
changes the vibrancy parameters live (see `Sources/Niche/UI/Tuning.swift`). `material` is the
raw `NSVisualEffectView.Material` value, `alpha` scales the gradient opacity.

## Brand assets

Logo sources are in `brand/` (see `brand/README.md`). `swift scripts/make-brand.swift` renders
all of them: `resources/brand/*.png` (used by `BrandMark`), the App Icon choices in
`resources/app-icons`, and `resources/AppIcon.icns`. The marketing site lives in a separate private repository.

## Releasing

`scripts/release.sh` builds, signs with a Developer ID, notarizes, and packages a DMG and
zip into `build/dist`. Pushing a `v*` tag runs the same through GitHub Actions and
publishes a release. See [release.md](release.md) for the
one-time certificate setup.
