# Release checklist

Most closed issues are pinned by a locked test (rule 8 in [testing.md](testing.md),
`Tests/promises.lock`). This page covers the rest: what only a person can check in a real
window (a real site, the GPU, full-screen Spaces, how something feels), and the issues still
waiting for a hook or a move into NicheCore before a test can pin them.

Before tagging a release, run through the checks for every area the release touched, on the
built release app with a test profile. Note anything that fails in the release's issue or PR.

## Manual checks

### Themes and window chrome

- **#155:** a space on Auto, with one colour or two, changes look when macOS switches between
  light and dark. A space on Light or Dark doesn't.
- **#37:** over scrolling text, the sidebar stays blurred in every frame, with no hover.
- **#83, #132:** activating the window shows a flat fill for a moment, never a sharp unblurred
  frame. In full screen a solid space sits on the wallpaper tint, not near-black.
- **#156:** with Reduce transparency on, the sidebar is one flat colour across activations and
  swipes. With it off, a Dock restore and Stage Manager show no matte frame, and a ⌃←/⌃→
  full-screen round trip doesn't step.
- **#46:** waking a slept tab in dark mode shows a black page area, not white.
- **#6:** a new window's empty card has rounded corners.
- **#24:** edge to edge, there is no margin and the card is square, with the sidebar shown and
  hidden.
- **#10:** neighbouring tab highlights keep a 5 pt gap.
- **#11:** the Library glyph is centred in its hover square.
- **#39:** the header chevron is about 12.5 pt and points right when the pinned tabs are
  collapsed.
- **#31, #48:** the tab-list scroller shows a 4 pt knob 3 pt from the edge with "When
  scrolling", and a 5 pt knob with "Always".
- **#189:** colour swatches grow on hover and shrink when pressed; "Back to Pinned URL" slides
  in over 0.16 s.
- **#88:** importing from Arc copies its Show Full URL setting.

### Sidebar, tabs and the command bar

- **#196:** hover a Today tab and move onto its ✕ several times. The ✕ never vanishes before
  the click.
- **#7:** click a tab while moving the pointer a few points on a trackpad. It opens.
- **#3, #208:** a middle click on a sidebar tab row closes it; one in a page never does. ⇧⌘J
  opens Downloads in the sidebar; Esc or the back arrow closes the Library.
- **#233:** with a real mouse, its back button over the sidebar goes to the previous space and
  forward to the next, docked and in the hidden sidebar (⌘S); over a page they still go back and
  forward in the tab's history. The scenario hands the button to the window's handler, so only a
  real mouse proves the monitor sees it.
- **#12:** a two-finger swipe in the hidden sidebar (⌘S) switches spaces, and the next space
  draws mid-swipe. There is one link bubble only, and the dashed ring shows only on a
  cross-space keyboard switch.
- **#28:** the speaker sits between favicon and title, a click mutes, and it doesn't blink
  between tracks.
- **#47:** ⌘T highlights the New Tab row; the list scrolls only enough to show the active row.
- **#85:** ⌘Return keeps the bar open; the "New Tab Created" toast shows only while the sidebar
  is hidden.
- **#92:** in a Little Window, ⌃⌘2 sends the page to the window already on space 2.
- **#174:** with a page text field focused, ⌘Space switches input source and ⌘` switches
  windows.
- **#194:** in Google Docs, ⇧⌘C copies the URL instead of opening Word count; DevTools still
  gets ⇧⌘C.
- **#192:** in a page's rich text field, ⇧⌘V pastes plain text and Edit ▸ Paste and Match Style
  is enabled.
- **#33:** hover the player stack: check the volume slider, the Picture in Picture button, and
  the light card in a light space.

### Peek, Little Window, Picture in Picture, split view, Capture

- Open a link in a Little Window: the page meets the bar with square top corners from the first frame, and its bottom corners follow the window's (macOS 27 shapes Chromium's page window from its frame view's radii; `ChromiumWindowCorners`).
- **PR #221:** opening a Peek fades the page behind and draws it back a little, its margins widening
  while the sidebar stays still, and closing brings it back in one smooth motion with no jump at the
  end. With "Pages fill the window edge to edge" on, the page only fades. (The values are checked
  by the peek-backdrop scenario; this is the motion.)
- **#195:** in a Peek and a Little Window, click in the page, then Back, Forward, Refresh, the
  address and "Open in": each works on the first click. Capture and scroll: the page moves and
  the grey picture and the lens follow. With another app full screen, ⌥⌘N opens a Little
  Window over it, and doesn't when Settings ▸ Tabs & Spaces ▸ "Open links from other apps in a Little Window" is off.
- **#202:** in a Peek, ⌘-click a `target=_blank` link: a background tab opens and the Peek
  stays. A plain click on it takes the Peek away and selects the new tab below the source tab.
- **#242:** Peek a link from a pinned tab, scroll the Peek, click a `target=_blank` link in it: the
  new tab shows with no Peek and the pinned row keeps the peeked page's favicon. Click the pinned
  row: the same Peek is back at the same scroll, the page behind faded, and clicks in it work.
  With the Peek shown, click another tab's row: that tab opens (the Peek waits); a click on the
  faded page beside the card closes it. (Which Peek shows when is the peek-per-tab scenario;
  this is the look, the scroll and the real clicks.)
- **PR #222:** with a Peek open, the browser window keeps its full shadow and coloured traffic
  lights, also after a click in the Peek, as in Arc. A drag from every edge and corner resizes the
  window with the Peek open and the card follows; a click on the background 4 pt or more inside
  the window closes it.
- **#186:** send a link from a full-screen app. The Little Window opens centred on that Space
  with no switch to the desktop, and a video in it can still go full screen.
- **#231:** with Keep Niche in the menu bar on, the C shows in the menu bar in light and dark.
  ⌘Q takes the windows and the Dock icon away, and focus goes to the app behind. A full-screen
  window leaves its Space first. ⌥⌘N from another app opens a Little Window at once, with the
  Dock icon. Closing it takes the icon away again. New Window in the item's menu brings the
  windows back, and Quit Niche there quits.
- Sign in to a site in one space, then File ▸ New Space…: "Share data with current space" is
  off, and the new space opens that site signed out. Make another with the switch on: it opens
  the site signed in, with its own tabs and favorites.
- **#172:** with a space on its own profile, a Little Window from that space and a Peek from its
  tab see that profile's cookies. The chip names the profile; switching it reloads the page in
  the other profile.
- **#206:** a video's PiP and Meet's PiP stay on top over a full-screen app, and clicking or
  dragging them doesn't bring Niche forward.
- **#198:** in a Meet call with automatic picture-in-picture on, leaving the tab opens Meet's
  PiP and coming back closes it. The tab shows the recording dot and doesn't sleep.
- **#134:** with another app in front, the PiP edges show resize cursors, and a click on play
  doesn't move the window.
- **#246:** a YouTube video's PiP shows no Chrome strip (site icon, host, dark top band) at any
  point, also in the first seconds; with the pointer away it is the bare video. On hover: Back to
  Tab on the left (with its words from 400 pt wide), the host centred and whole, Close on the
  right, one even dim layer.
- Start a large download and hover its row in the tray over the Library button: pause holds it
  (the file stops growing, the bar turns grey), resume carries on, ✕ cancels and the row says
  "Cancelled" with its name; Try Again on it starts over, and on a failed one (pull the network
  mid-download) carries on from the bytes it has. A long name ends short of the sidebar's edge.
  Right-click a finished row: Move to Trash, Show in Finder, Copy Download Link; Clear empties
  the list and leaves the files.
- While a download runs, Finder shows it as `name.crdownload` (or `Unconfirmed <n>.crdownload` for
  a .dmg, .zip or .pkg while Chromium checks it) with a progress bar, and so does the Downloads
  stack in the Dock. A file downloaded twice gets a free name ("big (1).zip"); with "Ask where to
  save", choosing an existing file and Replace replaces it. A `.dmg` started by a page without a click (a first visit to the site)
  is held: the list opens by itself with the row in the danger colour ("This kind of file can harm
  your Mac") and Keep / Delete; Keep finishes it under its own name, Delete leaves nothing behind.
  A file over plain `http://` says "Insecure download" the same way (Chromium 158 holds every
  one). With tabs on top or the sidebar hidden, a held download shows a toast whose Show opens
  Library ▸ Downloads.
- Browse to a news site with the privacy panel closed, then click the shield in the address
  field: the panel has the whole page at once (companies, "On this page", "Who is here") and asks
  for no reload. Go to another page and Back: each page shows its own record. In a window about
  1000 pt wide the panel still shows; in a narrower one the window grows. On youtube.com Google is
  "This site", not a tracker. Click a link from one site to another where you are signed in: you
  arrive signed in. In an incognito window block a company, close the window, and check
  privacy.json and privacy-stats.json did not change.
- Tabs on top (Settings ▸ Appearance, or View ▸ Show Tabs on Top): the strip comes down as the
  sidebar slides away, with the traffic lights on the tabs' centre line. Click a tab: the
  selection's plate travels to it. Close three tabs in a row without moving the pointer: each
  next close button is under it, and the tabs widen only when the pointer leaves the strip. Drag a
  tab along the strip: it follows the hand, its neighbours step aside, and the window stays put;
  drop it and drag the same tab again without moving off it: still the tab, not the window. Drag a
  tab left of the rule: it becomes a favorite's tile and lands where the slot opened; drag a
  favorite among the others (it changes places) and right of the rule (a tab again); in a space
  with no favorite, drag a tab to the very start. Click Downloads at the end of the strip, and
  click it again: the Library opens and closes.
  Drag it down onto the bookmarks bar (it is pinned), onto a folder there (it goes in), a bookmark
  up into the strip (unpinned), a tab out over the desktop (a window of its own). Open twenty
  tabs in a narrow window: icons only, the run scrolls and fades at its edges, New Tab stays.
  Double-click a tab and rename it. Two fingers up and down over the strip change space. Add a
  split view: one bar, following the focused pane. ⌘S brings the sidebar out beside the page and
  the strip moves over. Full screen: the strip starts at the window's edge. An incognito window:
  its chip, no bookmarks bar. Light and dark spaces. Onboarding's "Make it yours": the two
  layouts, and the preview follows the pick.
- Shields: on a new profile the first launch gets the filter lists within seconds (Settings ▸
  Privacy says how many rules are loaded). A news site shows no ad slots and no cookie notice;
  womex.com opens without its notice (answered "essential only"). Switch Ads off in Settings: ads
  come back on the next load, and the level reads Custom. Pick Strict, then Balanced: the
  switches follow, and so does the Filtering slider (Basic, Optimal, Complete). "Update Now" in
  Filter lists ▸ Manage… reports nothing new on a second press. Onboarding's privacy step: the three cards, the shield
  filling with the level, and the chips struck out to match.
- YouTube, signed in, on the default settings: play five videos in a row. No ad, and no "ad
  blockers are not allowed" or "video player will be blocked" notice. (The notice shows for a
  signed-in account after a few videos; a fresh profile never gets it, so this needs an account.)
- Settings ▸ Privacy ▸ Filter lists ▸ Manage…, "More lists": the optional lists are all off. Switch AdGuard – Ads on: its
  row says "Getting the list…", then the rule count under Shields goes up; off, and it goes back.
- The privacy panel's "Filtering on this site": drag the thumb to Off (the hero goes grey, a
  reload brings the ads back), to Complete, and press "Use My Setting": the thumb returns to the
  mode in Settings and the link goes.
- The panel lists the companies, the blocked ones in green outside the ring. Open one that "Sees you", press Block on
  This Site, Reload: it moves to Blocked and the page still reads. Undo, and move "Filtering on
  this site" to Off and back. Check it in light and dark, and with the toolbar shown (View ▸ Show
  Toolbar): the shield sits before the sliders. Sign in to a site with an embedded login or
  comments (third-party cookies are blocked by default): what breaks is worth an issue.
- **#178:** in a split, the focused pane's ring shows (also over docked DevTools), and so does
  the card shadow.
- Add Split View (⌃⇧=) on a tab, then pick a favorite in the bar: its page opens in the new
  pane beside the tab and the favorite stays a tile. Again with an open Today tab: that tab's
  row leaves the list and its page is the new pane (`SplitPaneFill` holds the rule; this is
  the real pages).
- **#90:** Capture on a second display and behind other windows isn't blank. It goes to the
  clipboard with the "Screenshot Copied to Clipboard" toast, and Save offers Downloads.
  Full-page capture shows "Capture in Progress" first. Share keeps the control center open. On
  an https page with a certificate error the lock reads "Not Secure" and opens the certificate
  sheet.

### Extensions and developer mode

- **#203:** import a store extension from Arc, open a page, then reload the extension in
  `chrome://extensions`: it stays on and shows as from the Web Store. "Add to Chrome" puts
  nothing in `~/Downloads` and shows no save panel.
- With the window in the middle of the screen, and again against the screen's left edge, install
  an extension from the Chrome Web Store: "Add …?" stays centred, then Niche's "Added <name>"
  toast shows at the window's top right with Pin, and nothing shows in the screen's top-left
  corner (niche.log: `bubble … closed`; Chromium's "… has been added to Chromium" bubble opened
  there, half off the screen). Remove it with the store's Remove from Niche: "Remove …?" opens
  whole at the page's top right (niche.log: `bubble … placed`).
- Open an extension's page on the Chrome Web Store: the button says "Add to Niche" (and "Remove
  from Niche" once installed), with no "Switch to Chrome?" card (since 13 Nov 2026 a frame named
  `callout` in Google's header bar) and no "Switch to Chrome to install" banner. Google renames its page's parts now and then; this is where it shows. Do it
  three ways: a tab you type the address into, the "Chrome Web Store" link on
  `chrome://extensions` (the store writes a new document over the first one there), and another
  item clicked inside the store.
- In the Library, drag the sidebar's edge: it widens and narrows (never below the tab sidebar),
  the page under it doesn't reflow, and the width is the same after closing and reopening it.
  With several spaces, go Spaces, Boosts, Spaces, Media: the page never zooms in or out
  (scenario `library-pages-keep-page-size` counts its resizes; this is the eye check).
- **#43:** Load unpacked in `chrome://extensions`. The extension shows in the open Extensions
  popover within about 1 s, and so does an on/off switch.
- **#41:** on a test copy, `Extensions.triggerAction` on a turned-off extension answers "No
  enabled extension…" instead of crashing.
- **#8:** a Bitwarden popup opens in under 0.5 s and hangs from the button's right edge, whole
  inside the browser window (also with the window against the screen's left edge). A dragged
  popup stays where it was dropped while it is open; the next one opens at its button again.
- **#38:** in full screen, SwitchyOmega's Options doesn't slide the Space away, and a second
  click selects the open options tab.
- **#42:** clicking the URL in the developer bar edits it in place with the whole URL selected
  (Return loads, Esc cancels). A long press on the Extensions button doesn't close and reopen
  the popover.
- **#9:** for a pinned extension, Monochrome, Symbol, Choose Image… and Original Icon each work
  and survive a restart.
- **#89:** in developer mode the ⌄ chevron lists Refresh ⌘R, Force Refresh ⇧⌘R, Clear Cookies
  and Refresh, Clear Cache and Refresh, View Source ⌥⌘U and Developer Tools ⌥⌘I. Tab row
  context menus show their shortcuts.

### Profiles, privacy, media and the engine

- **Engine update (0.1.11):** `scripts/update-from-release.sh` checks this on every PR with the mock
  Keychain; this is the same on the real one. On a test profile made with the previous release, sign in to a
  Google account and install a Web Store extension; quit, install the new build over it and
  open it. The account is still signed in, the extension is still in the toolbar and
  chrome://extensions, and the profile's `Secure Preferences` has no `prefs.preference_reset_time`.

- **#111:** reset Niche's camera access (`tccutil reset Camera <bundle id>`), open Meet, click "Use
  microphone and camera" and Allow. One Niche prompt shows, then macOS's own dialog, and nothing
  crashes.
- **#36:** on a new data folder, finish onboarding with an Arc import that brings extensions and
  passwords, so Niche relaunches. The quitting process leaves no crash report.
- **#5:** with Niche running, `ps -axo args | grep 'Niche Helper'`: the renderer, GPU, network,
  storage and audio helpers carry `--seatbelt-client`; only video capture runs without it.
- **#66:** signed in, a Disney+ title and a Prime Video title both play, in Safari's engine.
- **#167:** on a Mac whose first language is Simplified Chinese, niche.log says `chromium locale:
  zh-CN` and chrome://version shows `--lang=zh-CN`.
- **#133:** pick Google in Settings ▸ Privacy ▸ Secure DNS. Without a relaunch, niche.log says
  `secure dns: secure via dns.google` and chrome://settings/security shows the same choice.
- **#190:** with Ask Where to Save Each File on, the save panel is a sheet on Niche's window, and
  Cancel cancels the download.
- **PR #254:** with the release app as the default browser, open a page in Safari on an iPhone
  signed in to the same Apple Account and click the Handoff icon in the Dock. The page opens in
  Niche, in the space Air Traffic Control picks, and not in Safari.

## Not pinned yet

Each of these needs a change to production code before a test can pin it: a move into
NicheCore (rule 1 in [architecture.md](architecture.md#rules)), or a `niche://debug` hook a scenario can read. Do the one for an
issue when a change touches that code anyway.

| Issue | What would let a test pin it |
|---|---|
| #202 | Move where a link's tab lands (`BrowserManager.openLinkTab`) into NicheCore, e.g. a `LinkTabPlacement` value |
| #172 | Move the Little Window's profile order (opener's page, Peek's tab, target space) out of `LittleWindowController.init`; or a `littleProfile` hook logging its profile folder |
| #186 | `niche://open?…&little=1` honours `NICHE_TEST_BACKGROUND`, and `debug?windows=1` logs `collectionBehavior` |
| #178 | Split panes keep their bars with the toolbar hidden (`ShellView.barsShown`), and View ▸ Show Toolbar is disabled in a split: both in files no harness compiles |
| #191 | Move the drop-target rule (a tab over a row's middle splits, never into a folder) out of `SpaceListView` |
| #47 | Move `SpaceListView.revealActiveRow` (scroll the least that shows the row) |
| #139 | Move `navigatedAway` (pinned, URL differs from the saved one) out of `SpaceListView` |
| #3 #21 #86 #195 | Default bindings (⇧⌘J, ⌃⌘1–9, ⇧⌘T, ⌥⌘N) live in `App/KeyBindings.swift`, a known exception |
| #194 | `AppDelegate.reservedActions` must hold `copyURL` and `copyURLMarkdown`: a `reserved=<action>` hook or a move |
| #192 | A `validate=pasteAsPlainText` hook logging whether the item is enabled while a page has focus |
| #21 | An `undoKey` hook logging whether ⌘Z undoes typing or reopens a tab |
| #49 | `SuggestionEngine` (at most five rows, never the current tab), a known exception |
| #171 | `themeShown` also logs the window's appearance and effective appearance (menus and sheets follow it) |
| #187 | `themeShown` also logs the command bar's appearance and highlight colour |
| #152 | `spaceTip=<n>` logs the tip's text, profile pill and caps |
| #40 #170 | `spaceMenu=1` logs the space header menu's items in order, and the list's right-click menu too |
| #132 #156 | A `windowActive=0\|1` override, since a background scenario window is always "blur, active" |
| #22 | Move `ExtensionStore.Entry.isInstalled` and `isEnabled(inProfile:)` into NicheCore |
| #106 | Move the action icon fallback (`default_icon` as a dict or string, else `icons`) into NicheCore |
| #9 | Move `IconStyle` into NicheCore with a fixture; or `pinExtension` and `extensionIconStyle` hooks plus a toolbar snapshot |
| #89 | A `menuItemsAt=x,y` hook logging each item's title and shortcut |
| #137 | A niche.log line when the permission sheet shows (`permission sheet <host>: <kinds> (tab\|little)`), so a scenario can show a Little Window asks for notifications |
| #5 | A `processes` hook logging each helper's `--type=` and whether it runs under the sandbox |
