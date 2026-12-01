import AppKit

/// The whole left column in AppKit, laid out like Arc: traffic lights + sidebar toggle with the
/// nav buttons at the right of the top row, the space pager (favorites, header, tab list), the
/// update banner and the dock. The Library takes the column over while it is open.
@MainActor
final class SidebarView: NSView {
    private let store: SidebarStore
    private let ui: SidebarUIState
    private let actions: SidebarActions
    private let favicons: FaviconCache
    private let tabs = FlippedView()
    private let topBar: SidebarTopBarView

    /// The URL field's sliders button (screen rect), nil while the toolbar has it.
    var siteControlsButtonFrameOnScreen: NSRect? { topBar.siteControlsButtonFrameOnScreen }
    /// Scenario hooks (#226): the URL field as if the pointer were over the header, and a press on
    /// one of its buttons. nil while the toolbar has the address.
    func debugURLFieldHover(_ on: Bool) -> [ToolbarComposition.Item]? { topBar.debugURLFieldHover(on) }
    func debugURLFieldPress(_ item: ToolbarComposition.Item) -> Bool { topBar.debugURLFieldPress(item) }
    private let pager: SpacePagerView
    private let trayHost: DownloadsTrayView
    private let player: NowPlayingTrayView
    private let trayMask = CAGradientLayer()
    private let bannerHost = UpdateBannerView()
    private let dock: SpaceDockView
    private var libraryHost: LibraryView?
    /// The palette drawn now; the theme-shown scenario hook reads it (#155).
    private(set) var palette: SpacePalette
    private var lastSpaceID: UUID?
    private var shownTheme: SpaceTheme?
    private var shownLibrary: LibraryPage?

    init(store: SidebarStore, ui: SidebarUIState, actions: SidebarActions, favicons: FaviconCache) {
        self.store = store
        self.ui = ui
        self.actions = actions
        self.favicons = favicons
        palette = store.focusedSpace(window: ui.windowID).theme.palette
        topBar = SidebarTopBarView(store: store, ui: ui, actions: actions)
        pager = SpacePagerView(store: store, ui: ui, actions: actions, favicons: favicons)
        trayHost = DownloadsTrayView(ui: ui, showAll: { actions.showLibrary(.downloads) })
        player = NowPlayingTrayView(store: store, ui: ui, favicons: favicons)
        dock = SpaceDockView(store: store, ui: ui, actions: actions)
        super.init(frame: .zero)
        wantsLayer = true
        pager.wantsLayer = true
        trayMask.startPoint = CGPoint(x: 0.5, y: 0)
        trayMask.endPoint = CGPoint(x: 0.5, y: 1)
        for v in [topBar, pager, player, trayHost, bannerHost, dock] as [NSView] { tabs.addSubview(v) }
        addSubview(tabs)
        player.onCountChange = { [weak self] in self?.needsLayout = true }
        ui.observeLibraryReveal { [weak self] in self?.applyLibraryReveal() }
        observe()
        observeRenameCard()
    }

    // MARK: Tidy Downloads' card

    private var renameCard: DownloadRenameCard?

    /// The card for a download this window renamed: in over the bin, out after 8 s or a click.
    private func observeRenameCard() {
        let window = ui.windowID
        observeChanges(of: { TidyDownloadsService.shared.card.flatMap { $0.window == window ? $0 : nil } }) { [weak self] card in
            self?.showRenameCard(card)
        }
    }

    private func showRenameCard(_ mine: TidyDownloadsService.Rename?) {
        guard mine?.id != renameCard?.rename.id else { return }
        if let old = renameCard {
            renameCard = nil
            old.disappear { old.removeFromSuperview() }
        }
        guard let r = mine else { return }
        let v = DownloadRenameCard(rename: r, colors: SidebarColors(palette))
        let service = TidyDownloadsService.shared
        let toast = actions.showToast
        let ui = self.ui
        v.onClose = { service.dismiss() }
        v.onHover = { service.hold($0) }
        v.onOpen = { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: r.newPath)]) }
        v.onRevert = {
            let ok = service.revert(r) { _, back in
                if var recent = ui.recentDownload, recent.id == r.download {
                    recent.path = back
                    ui.recentDownload = recent
                }
            }
            if ok { toast("Download name reverted!") }
        }
        tabs.addSubview(v)
        renameCard = v
        layoutRenameCard()
        v.appear()
    }

    private func layoutRenameCard() {
        guard let v = renameCard, let anchor = ui.libraryAnchor as? LibraryButtonView else { return }
        let bin = anchor.convert(anchor.binFrame, to: tabs)
        // Arc: the tail's tip ends 1 pt above the bin's 38 pt box, ~4 pt above its 32 pt thumbnail.
        let w = tabs.bounds.width - 16
        v.frame = NSRect(x: 8, y: bin.minY - 4 - DownloadRenameCard.height, width: w, height: DownloadRenameCard.height)
        v.tailX = bin.midX - 8
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    private func observe() {
        var bannerHeight: CGFloat = 0
        // The list's state and rows are read only to relay the column when they change.
        let (space, library, _, _) = withObservationTracking {
            let space = store.focusedSpace(window: ui.windowID)
            _ = SystemAppearance.shared.isDark
            bannerHeight = UpdateBannerView.preferredHeight
            return (space, ui.libraryPage, ui.downloadsListOpen, DownloadHistory.shared.recent.count)
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
        let paletteChanged = lastSpaceID == nil || space.theme.shown != shownTheme || space.id != lastSpaceID
        shownTheme = space.theme.shown
        if space.id != lastSpaceID {
            // A drag that hovered another space's icon carries the picks there; its end clears them.
            if lastSpaceID != nil, ui.draggingID == nil { ui.clearPicks() }
            lastSpaceID = space.id
        }
        if paletteChanged || palette.isDark != space.theme.palette.isDark {
            palette = space.theme.palette
            let colors = SidebarColors(palette)
            trayHost.colors = colors
            bannerHost.colors = colors
            let shown = space.theme.shown
            bannerHost.themeColor = shown.accent ?? shown.colors.first
            // A dark card takes the sidebar's own colour: an accent of another hue made a
            // teal-black card on a slate sidebar (Nov 2026). Light cards keep Arc's accent tint.
            player.setTheme(palette.isDark ? (shown.colors.first ?? shown.accent) : (shown.accent ?? shown.colors.first), dark: palette.isDark)
            libraryHost?.palette = palette
        }
        self.bannerHeight = bannerHeight
        // layout() redraws the mask from the list's new frame (needsLayout below).
        showLibrary(library)
        needsLayout = true
    }

    private var bannerHeight: CGFloat = 0

    /// `niche://debug?downloadsHover=<row>` (DownloadsTrayView.debugHover).
    func debugHoverDownload(row: Int) { trayHost.debugHover(row: row) }

    /// DownloadsTrayMask: the tab list is hidden from 3 pt under the top of the downloads list's view
    /// and fades back in over the 170 pt above that.
    private func updateTrayMask(open: Bool, rows: Int) {
        let h = max(pager.bounds.height, 1)
        // The list opens over the player's resting cards (SidebarBottom), so it can reach below the tab list.
        let clearTop = min(h, max(0, trayHost.frame.minY - pager.frame.minY + DownloadsTrayMetrics.maskLead))
        let fadeTop = max(0, clearTop - DownloadsTrayMetrics.fade)
        CATransaction.begin()
        CATransaction.setAnimationDuration(open ? Design.Motion.standard : Design.Motion.fast)
        if !open { CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut)) }
        trayMask.frame = pager.bounds
        trayMask.locations = [0, NSNumber(value: Double(fadeTop / h)), NSNumber(value: Double(clearTop / h)), 1]
        let opaque = NSColor.black.cgColor, clear = NSColor.clear.cgColor
        trayMask.colors = open ? [opaque, opaque, clear, clear] : [opaque, opaque, opaque, opaque]
        CATransaction.commit()
        if pager.layer?.mask !== trayMask { pager.layer?.mask = trayMask }
        trayHost.isHidden = rows == 0
    }

    /// The Library's arrival, as short as Arc's.
    private static let libraryIn: TimeInterval = 0.05

    /// The Library takes over the column: in from a little to the left, out to the left past its
    /// rail while the tab list fades back in.
    private func showLibrary(_ page: LibraryPage?) {
        guard page != shownLibrary, ui.libraryReveal == nil else { return }
        let opening = shownLibrary == nil && page != nil
        shownLibrary = page
        if let page {
            let host = libraryHost ?? makeLibraryHost(page)
            host.page = page
            host.frame = bounds
            if opening {
                host.alphaValue = 0
                host.frame = bounds.offsetBy(dx: -24, dy: 0)
            }
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = Design.Motion.duration(Self.libraryIn)
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                host.animator().alphaValue = 1
                host.animator().frame = bounds
                tabs.animator().alphaValue = 0
            }
            // Faded out isn't gone: the favorites' tracking areas would still show their tooltips and
            // preview cards through the Library. Hidden once the fade is over (a timer, as an
            // animation's completion can wait while the window is off screen).
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.libraryIn + 0.01) { [weak self] in
                guard let self, self.shownLibrary != nil, self.ui.libraryReveal == nil else { return }
                self.tabs.isHidden = true
                NicheLog.note("library covers the tab list")
            }
        } else if let host = libraryHost {
            libraryHost = nil
            tabs.isHidden = false
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = Design.Motion.duration(Design.Motion.fast)
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                host.animator().alphaValue = 0
                host.animator().frame = bounds.offsetBy(dx: -LibraryMetrics.rail, dy: 0)
                tabs.animator().alphaValue = 1
            } completionHandler: {
                host.removeFromSuperview()
            }
        }
    }

    private func makeLibraryHost(_ page: LibraryPage) -> LibraryView {
        let h = LibraryView(page: page, palette: palette, store: store, ui: ui, actions: actions, favicons: favicons)
        addSubview(h)
        libraryHost = h
        return h
    }

    /// A swipe's reveal `r` (SidebarUIState.libraryReveal): the Library is the page before the
    /// first space and the two slide side by side like space pages while the sidebar widens under
    /// them (LibrarySwipe). Each keeps its own width, so neither lays out again as it moves. Once
    /// the swipe has landed the window controller has set the page, and the column takes that state.
    private func applyLibraryReveal() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        guard let r = ui.libraryReveal else {
            layer?.masksToBounds = false
            tabs.setFrameOrigin(.zero)
            if let page = ui.libraryPage {
                let host = libraryHost ?? makeLibraryHost(page)
                host.page = page
                host.alphaValue = 1
                host.frame = bounds
                tabs.alphaValue = 0
                tabs.isHidden = true
                if shownLibrary != page { host.focusSearch() }
                shownLibrary = page
            } else {
                libraryHost?.removeFromSuperview()
                libraryHost = nil
                tabs.alphaValue = 1
                tabs.isHidden = false
                shownLibrary = nil
            }
            return
        }
        let page = ui.libraryPage ?? ui.libraryRevealPage
        let host = libraryHost ?? makeLibraryHost(page)
        host.page = page
        host.alphaValue = 1
        tabs.alphaValue = 1
        tabs.isHidden = false
        // Neither page shows outside the column, under the card's inset.
        layer?.masksToBounds = true
        let base = ui.libraryRevealBase, library = ui.libraryRevealWidth
        host.frame = NSRect(x: LibrarySwipe.libraryX(reveal: r, base: base, library: library), y: 0, width: library, height: bounds.height)
        tabs.frame = NSRect(x: LibrarySwipe.spaceX(reveal: r, base: base, library: library), y: 0, width: base, height: bounds.height)
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        if let host = libraryHost {
            // `point` is in the superview's space; the host sits in this (flipped) view's.
            let p = convert(point, from: superview)
            return host.hitTest(p) ?? (bounds.contains(p) ? self : nil)
        }
        return super.hitTest(point)
    }

    override func layout() {
        super.layout()
        if ui.libraryReveal == nil {
            tabs.frame = bounds
            libraryHost?.frame = bounds
        } else {
            applyLibraryReveal()
        }
        // The column's own size: during a Library swipe it keeps the sidebar's width as that widens.
        let b = tabs.bounds
        let th = topBar.preferredHeight
        topBar.frame = NSRect(x: 0, y: 0, width: b.width, height: th)
        // Arc's list viewport ends 50 pt above the window bottom; the dock sits centred in that band.
        let dockH: CGFloat = 36
        dock.frame = NSRect(x: 10, y: b.height - 6 - dockH, width: b.width - 20, height: dockH)
        let bannerTop = b.height - 6 - dockH - 8 - bannerHeight
        bannerHost.frame = NSRect(x: 0, y: bannerTop, width: b.width, height: bannerHeight)
        // The player rests where the list ends and takes that room from it; opened, it grows over the list.
        // The downloads list opens over the player's place and the player gives way (SidebarBottom).
        let rows = DownloadHistory.shared.recent.count
        let trayH = rows == 0 ? 0 : DownloadsTrayMetrics.listHeight(rows: rows) + DownloadsTrayMetrics.overhang
        let bottom = SidebarBottom(areaBottom: bannerTop, playerRest: NowPlayingMetrics.restHeight(cards: player.shownCount),
                                   trayHeight: trayH, trayOpen: ui.downloadsListOpen,
                                   buttonTop: dock.frame.minY + (dockH - SpaceDockView.librarySide) / 2)
        player.frame = NSRect(x: 0, y: th, width: b.width, height: max(0, bannerTop - th))
        player.givesWay = bottom.playerGivesWay
        pager.frame = NSRect(x: 0, y: th, width: b.width, height: max(0, bottom.listBottom - th))
        // The view reaches down to the Library button, so the gap under the list keeps the pointer.
        trayHost.listHeight = trayH
        trayHost.frame = NSRect(x: 0, y: bottom.trayTop, width: b.width, height: bottom.trayHoverBottom - bottom.trayTop)
        updateTrayMask(open: ui.downloadsListOpen, rows: rows)
        if renameCard?.layer?.animationKeys()?.isEmpty ?? true { layoutRenameCard() }
    }
}

/// A container that lays its subviews out from the top.
final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

// MARK: - Top bar

/// Row 1: traffic lights, the sidebar toggle right after them, nav buttons right-aligned. When
/// the toolbar is hidden the URL pill moves into the sidebar on a second row.
///
/// Toolbar hidden, measured on Arc 1.170 (window capture and AX tree, 26 Oct): toggle and
/// ← → ↻ are 32 pt buttons centred 1 pt above the traffic lights, the nav buttons 2 pt apart
/// and 6 pt from the sidebar edge, no ⌄ menu. The URL pill spans the sidebar 8 pt in from each
/// side, 36 pt tall, 2 pt under the title area, radius 10, the bare host in 13 pt at 12 pt in.
/// Its accessories (pinned extensions, copy link, site controls) show while the header is hovered.
/// Pins that would crowd the address out move to a grid over the favorites instead, as in Arc
/// 1.171 (PinnedExtensionGrid.fitsInURLField, FavoritesGridView; 4 Nov).
final class SidebarTopBarView: NSView {
    private let store: SidebarStore
    private let ui: SidebarUIState
    private let actions: SidebarActions
    private var colors = SidebarColors()
    private var compact = false
    private var devNav = false
    private var fullscreen = false
    private var buttons: [String: SidebarGlyphButton] = [:]
    private var rowButtons: [SidebarGlyphButton] = []
    private var chevron: NSView?
    private let pill = SidebarURLPill()
    /// The space's name by the traffic lights, a menu of the spaces, while the toolbar carries the
    /// sidebar toggle and this row would otherwise be empty.
    private var switcher: SidebarSpaceSwitcher?

    /// Where the URL field's sliders button is or appears on hover (screen rect): its last
    /// accessory, 28 pt ending 5 pt in. nil while the field isn't shown (the toolbar has it).
    var siteControlsButtonFrameOnScreen: NSRect? {
        guard !pill.isHiddenOrHasHiddenAncestor, let window else { return nil }
        let f = window.convertToScreen(pill.convert(pill.bounds, to: nil))
        return NSRect(x: f.maxX - 5 - 28, y: f.minY + (f.height - 28) / 2, width: 28, height: 28)
    }
    private var hoverHeader = false { didSet { if hoverHeader != oldValue { pill.showAccessories = hoverHeader } } }

    func debugURLFieldHover(_ on: Bool) -> [ToolbarComposition.Item]? {
        hoverHeader = on
        layoutSubtreeIfNeeded()
        return pill.isHidden ? nil : pill.shownItems
    }

    func debugURLFieldPress(_ item: ToolbarComposition.Item) -> Bool { !pill.isHidden && pill.debugPress(item) }
    private var syncQueued = false

    var preferredHeight: CGFloat { NicheMetrics.titleAreaHeight + (compact ? 2 + 36 + 8 : 0) }

    init(store: SidebarStore, ui: SidebarUIState, actions: SidebarActions) {
        self.store = store
        self.ui = ui
        self.actions = actions
        super.init(frame: .zero)
        pill.actions = actions
        addSubview(pill)
        sync()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    // The floating panel and the window place the toggle differently in fullscreen.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        needsLayout = true
    }

    private func sync() {
        syncQueued = false
        withObservationTracking { apply() } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, !self.syncQueued else { return }
                self.syncQueued = true
                self.sync()
            }
        }
    }

    private func button(_ key: String, symbol: String, help: String, size: CGFloat, height: CGFloat, iconSize: CGFloat,
                        weight: NSFont.Weight = Design.Icon.weight, active: Bool?, enabled: Bool = true, animated: Bool = false,
                        action: @escaping () -> Void) -> SidebarGlyphButton {
        let b = buttons[key] ?? {
            let b = SidebarGlyphButton(symbol: symbol, size: size, height: height, iconSize: iconSize, weight: weight, help: help, colors: colors, action: action)
            buttons[key] = b
            addSubview(b)
            return b
        }()
        b.setSymbol(symbol, iconSize: iconSize, weight: weight, help: help, animated: animated)
        b.colors = colors
        b.active = active
        b.enabled = enabled
        b.action = action
        return b
    }

    private func apply() {
        let wasCompact = compact
        compact = !store.settings.toolbarShown
        colors = SidebarColors(store.focusedSpace(window: ui.windowID).theme.palette)
        let tab = store.selectedTab(window: ui.windowID)
        devNav = !compact && (tab?.tab.map { store.settings.isDeveloperMode(url: $0.url) } ?? false)
        let active = ui.appActive
        let reloadSymbol = ui.isLoading ? "xmark" : "arrow.clockwise"
        fullscreen = ui.windowFullscreen
        // The toolbar carries the sidebar toggle while it can (ToolbarComposition.barCarriesToggle);
        // the header has it otherwise: no toolbar, a split's bars, an empty pane, developer mode.
        let help = store.window(ui.windowID).sidebarVisible ? "Hide Sidebar (⌘S)" : "Show Sidebar (⌘S)"
        let barKind: ToolbarComposition.Kind = tab == nil ? .noTab : (tab?.isEmptyTab == true ? .emptyPane : (devNav ? .developer : .normal))
        var shown: [SidebarGlyphButton] = []
        let headerHasToggle = ToolbarComposition.sidebarHeaderHasToggle(toolbarShown: !compact, kind: barKind, inSplit: ui.splitPaneIDs.count > 1)
        if headerHasToggle {
            shown.append(button("toggle", symbol: "sidebar.left", help: help, size: 32, height: 32, iconSize: Design.Icon.bar, active: active) { [weak self] in self?.actions.toggleSidebar() })
        }
        // The space is named once: here while the toolbar is shown, as in Dia, and the list's own
        // space header steps aside; else in the list.
        let space = store.focusedSpace(window: ui.windowID)
        if ToolbarComposition.sidebarHeaderNamesSpace(titleRowNamesSpace: store.namesSpaceInTitleRow(space.id), headerHasToggle: headerHasToggle,
                                                      standaloneWindow: store.isStandalone(window: ui.windowID),
                                                      singleSpaceHeaderHidden: store.hidesSingleSpaceHeader(space.id)) {
            let sw = switcher ?? {
                let v = SidebarSpaceSwitcher(store: store, ui: ui, actions: actions)
                addSubview(v)
                switcher = v
                return v
            }()
            sw.show(space: space, colors: colors, active: active)
        } else if let sw = switcher {
            sw.removeFromSuperview()
            switcher = nil
        }
        let reloadHelp = ui.isLoading ? "Stop Loading (⌘.)" : "Refresh (⌘R)"
        if compact {
            shown.append(button("back", symbol: "chevron.left", help: "Go Back (⌘[)", size: 32, height: 32, iconSize: Design.Icon.bar, active: active, enabled: ui.canGoBack) { [weak self] in self?.actions.goBack() })
            shown.append(button("forward", symbol: "chevron.right", help: "Go Forward (⌘])", size: 32, height: 32, iconSize: Design.Icon.bar, active: active, enabled: ui.canGoForward) { [weak self] in self?.actions.goForward() })
            shown.append(button("reload", symbol: reloadSymbol, help: tab != nil ? reloadHelp : "", size: 32, height: 32, iconSize: Design.Icon.bar, active: active, enabled: tab != nil, animated: tab != nil) { [weak self] in self?.actions.reload() })
        } else if devNav {
            shown.append(button("dback", symbol: "chevron.left", help: "Go Back (⌘[)", size: 34, height: 28, iconSize: Design.Icon.bar, active: nil, enabled: ui.canGoBack) { [weak self] in self?.actions.goBack() })
            shown.append(button("dforward", symbol: "chevron.right", help: "Go Forward (⌘])", size: 34, height: 28, iconSize: Design.Icon.bar, active: nil, enabled: ui.canGoForward) { [weak self] in self?.actions.goForward() })
            shown.append(button("dreload", symbol: reloadSymbol, help: reloadHelp, size: 24, height: 24, iconSize: Design.Icon.bar, active: nil, animated: true) { [weak self] in self?.actions.reload() })
        }
        for (k, b) in buttons where !shown.contains(where: { $0 === b }) {
            b.removeFromSuperview()
            buttons[k] = nil
        }
        rowButtons = shown
        if devNav, chevron == nil {
            let c = DevMenuChevron(actions: actions)
            addSubview(c)
            chevron = c
        } else if !devNav, let c = chevron {
            c.removeFromSuperview()
            chevron = nil
        }
        (chevron as? DevMenuChevron)?.tint = colors.textTertiary
        pill.isHidden = !compact
        if compact {
            let url = tab?.tab?.url ?? ""
            let host = URL(string: url)?.host ?? ""
            let text = tab == nil ? "Search or Enter URL…" : (host.isEmpty ? SuggestionEngine.humanURL(url) : host.replacingOccurrences(of: "www.", with: ""))
            let ext = ExtensionStore.shared
            let profile = tab.map { store.profileDirectoryName(item: $0.id) }
                ?? store.profileDirectoryName(space: store.focusedSpaceID(window: ui.windowID))
            let entries = ext.entries(inProfile: profile)
            let pinned = ext.pinnedIDs(inProfile: profile).compactMap { id in
                entries.first { $0.extensionID == id }.map {
                    (id, $0.name, ext.badged(ext.toolbarIcon(for: $0, profile: profile, tab: tab?.id),
                                             ext.badge(for: $0, profile: profile, tab: tab?.id), tint: colors.textSecondary))
                }
            }
            pill.show(text: text, url: url, hasTab: tab != nil, colors: colors, active: active,
                      pinned: pinned, protectedMedia: tab.flatMap { ui.navState(for: $0.id).protectedMedia },
                      blocked: tab.map { PrivacyMonitor.shared.blocked(tab: $0.id, pageURL: url) } ?? 0, privacyOpen: ui.privacyPanelOpen)
        }
        needsLayout = true
        if wasCompact != compact { superview?.superview?.needsLayout = true }
    }

    override func layout() {
        super.layout()
        let w = bounds.width
        // Row 1: 71 pt for the traffic lights, then the toggle. In fullscreen the lights are gone and
        // Arc draws it from 20 pt in (glyph 20–38.5 pt); the floating panel draws stand-in lights.
        let lights = !fullscreen || window?.parent != nil
        let start: CGFloat = lights ? 6 + 71 + 2 : 13
        let toggle = buttons["toggle"]
        if let t = rowButtons.first { t.frame = NSRect(x: start, y: NicheMetrics.titleRowCenter - 17, width: 32, height: 32) }
        // The space's name comes after the toggle when the header has both, and ends before
        // whatever stands at the row's far end (developer mode's buttons).
        var switcherEnd = w - 8
        defer {
            if let sw = switcher {
                let x = toggle == nil ? start : start + 32 + 2
                sw.frame = NSRect(x: x, y: NicheMetrics.titleRowCenter - SidebarSpaceSwitcher.height / 2,
                                  width: min(sw.idealWidth, max(0, switcherEnd - x)), height: SidebarSpaceSwitcher.height)
            }
        }
        if compact {
            // ← → ↻ 2 pt apart, 6 pt from the edge.
            let y = NicheMetrics.titleRowCenter - 17
            var x = w - 6
            for b in rowButtons.dropFirst().reversed() {
                x -= 32
                b.frame = NSRect(x: x, y: y, width: 32, height: 32)
                x -= 2
            }
            pill.frame = NSRect(x: 8, y: NicheMetrics.titleAreaHeight + 2, width: w - 16, height: 36)
        } else if devNav {
            let y = NicheMetrics.titleRowCenter - 14
            var x = w - 6
            if let c = chevron {
                x -= 12
                c.frame = NSRect(x: x, y: y, width: 12, height: 28)
            }
            for b in rowButtons.dropFirst().reversed() {
                x -= b.size.width
                b.frame = NSRect(x: x, y: y + (28 - b.size.height) / 2, width: b.size.width, height: b.size.height)
            }
            switcherEnd = x - 4
        }
    }

    // A double click on the empty strip does the title bar's double-click action; a drag moves
    // the window (from the floating sidebar too, without tearing its panel off).
    override var mouseDownCanMoveWindow: Bool { false }
    private var press = WindowDragGesture()
    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2, convert(event.locationInWindow, from: nil).y < NicheMetrics.titleAreaHeight {
            _ = press.finish()
            actions.titleBarDoubleClick()
            return
        }
        press.begin(event)
    }
    override func mouseDragged(with event: NSEvent) { press.drag(event) }
    override func mouseUp(with event: NSEvent) { _ = press.finish() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas where t.owner === self { removeTrackingArea(t) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }
    override func mouseEntered(with event: NSEvent) { hoverHeader = true }
    override func mouseExited(with event: NSEvent) { hoverHeader = false }
}

/// The window's space by the traffic lights: its name and a small chevron on a plate that shows on
/// hover, and a menu of the spaces under it (the one shown ticked, then New Space…). There while
/// nothing else names the space (`ToolbarComposition.sidebarHeaderNamesSpace`).
final class SidebarSpaceSwitcher: NSView {
    static let height: CGFloat = 26
    private let store: SidebarStore
    private let ui: SidebarUIState
    private let actions: SidebarActions
    private let label = NSTextField.sidebarLabel(size: Design.TextSize.body.rawValue, weight: .semibold)
    private let chevron = NSImageView()
    /// The chevron after the name: smaller than any glyph of the scale, so bold to stay legible.
    private static let chevronSize: CGFloat = 9
    private var colors = SidebarColors()
    private var hovering = false { didSet { if hovering != oldValue { refreshFill() } } }
    private var menuOpen = false { didSet { if menuOpen != oldValue { refreshFill() } } }

    init(store: SidebarStore, ui: SidebarUIState, actions: SidebarActions) {
        self.store = store
        self.ui = ui
        self.actions = actions
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = Design.Radius.inset
        layer?.cornerCurve = .continuous
        chevron.image = SidebarSymbols.image("chevron.down", size: Self.chevronSize, weight: .bold)
        chevron.imageScaling = .scaleNone
        addSubview(label)
        addSubview(chevron)
        setAccessibilityElement(true)
        setAccessibilityRole(.popUpButton)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    /// 8 pt in, the name, 5 pt, the chevron, 8 pt.
    var idealWidth: CGFloat { 8 + ceil(label.intrinsicContentSize.width) + 5 + 10 + 8 }

    func show(space: Space, colors c: SidebarColors, active: Bool) {
        colors = c
        if label.stringValue != space.labeled {
            label.stringValue = space.labeled
            superview?.needsLayout = true
        }
        // Like the header's buttons, the name steps back while Niche is behind another app.
        label.textColor = active ? c.textPrimary : c.textPrimary.withAlphaComponent(c.textPrimary.alphaComponent * Design.Opacity.dimmed)
        chevron.contentTintColor = c.textTertiary
        setAccessibilityLabel("Space")
        setAccessibilityValue(space.title)
        refreshFill()
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let h = label.intrinsicContentSize.height
        let textWidth = max(0, bounds.width - 8 - 5 - 10 - 8)
        label.frame = NSRect(x: 8 - SidebarText.inset, y: (bounds.height - h) / 2, width: textWidth + 2 * SidebarText.inset, height: h)
        label.fadeTail(width: 16)
        chevron.frame = NSRect(x: bounds.width - 8 - 10, y: (bounds.height - 10) / 2 + 0.5, width: 10, height: 10)
    }

    private func refreshFill() {
        guard let layer else { return }
        let fill = hovering || menuOpen ? colors.hoverFill : NSColor.clear
        let old = layer.presentation()?.backgroundColor ?? layer.backgroundColor
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.backgroundColor = fill.cgColor
        CATransaction.commit()
        layer.fadeOutFill(from: old, to: fill)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas where t.owner === self { removeTrackingArea(t) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        setPressedLook(true)
        openMenu()
        setPressedLook(false)
    }

    override func accessibilityPerformPress() -> Bool { openMenu(); return true }
    override func accessibilityPerformShowMenu() -> Bool { openMenu(); return true }

    /// The spaces in the sidebar's order, the window's ticked, then New Space…; opens under the name.
    private func openMenu() {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let focused = store.focusedSpaceID(window: ui.windowID)
        for space in store.orderedSpaces {
            MenuItems.add(menu, space.labeled, on: space.id == focused) { [store, ui] in
                if space.id != focused { store.focusSpace(space.id, window: ui.windowID) }
            }
        }
        menu.addItem(.separator())
        MenuItems.add(menu, "New Space…") { [actions] in actions.editSpace(nil) }
        // What the list's space header offers while it steps aside for this name.
        if let space = store.space(focused) {
            MenuItems.add(menu, "Edit Space…") { [actions] in actions.editSpace(space) }
            MenuItems.add(menu, "Edit Theme Color…") { [actions] in actions.editSpaceTheme(space) }
        }
        MenuItems.add(menu, "Manage Spaces…") { [actions] in actions.manageSpaces() }
        menuOpen = true
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: bounds.height + 4), in: self)
        menuOpen = false
        // The pointer may have left while the menu had the mouse.
        hovering = window.map { bounds.contains(convert($0.mouseLocationOutsideOfEventStream, from: nil)) } ?? false
    }
}

/// The ⌄ after the developer-mode nav buttons: page actions in a menu.
private final class DevMenuChevron: NSView {
    private let actions: SidebarActions
    private let image = NSImageView()
    /// The ⌄ itself: smaller than any glyph of the scale, so bold to stay legible.
    private static let size: CGFloat = 8
    var tint: NSColor = .tertiaryLabelColor { didSet { image.contentTintColor = tint } }

    init(actions: SidebarActions) {
        self.actions = actions
        super.init(frame: .zero)
        image.image = SidebarSymbols.image("chevron.down", size: Self.size, weight: .bold)
        image.imageScaling = .scaleNone
        image.autoresizingMask = [.width, .height]
        addSubview(image)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var mouseDownCanMoveWindow: Bool { false }
    override func layout() {
        super.layout()
        image.frame = bounds
    }

    override func mouseDown(with event: NSEvent) {
        let m = NSMenu()
        m.autoenablesItems = false
        let a = actions
        // Arc's menu (Reload ✓ ⌘R, Refresh (Ignore Cache) ⇧⌘R | Clear Cookies and Refresh) in the
        // registry's words, with Clear Cache beside Clear Cookies and Niche's developer items under
        // them (#89).
        for group in [["reload", "hardReload"], ["clearCookies", "clearCache"], ["viewSource", "devTools"]] {
            if m.numberOfItems > 0 { m.addItem(.separator()) }
            for id in group { MenuItems.add(m, action: id, on: id == "reload" ? true : nil) { a.performAction(id) } }
        }
        m.popUp(positioning: nil, at: NSPoint(x: 0, y: -4), in: self)
    }
}

/// The URL pill on the sidebar's second row while the toolbar is hidden.
final class SidebarURLPill: NSView {
    var actions: SidebarActions?
    var showAccessories = false { didSet { if showAccessories != oldValue { refreshAccessories(animated: true) } } }
    private let label = NSTextField.sidebarLabel(size: Design.TextSize.body.rawValue)
    private let tip: ArcTooltipAnchorView
    private var accessories: [NSView] = []
    private var accessoryViews: [String: NSView] = [:]
    /// What each of `accessories` is, in order.
    private(set) var shownItems: [ToolbarComposition.Item] = []
    private var hovering = false { didSet { if hovering != oldValue { refreshFill() } } }
    private var colors = SidebarColors()
    private var hasTab = false
    private var model: (pinned: [(String, String, NSImage?)], active: Bool)?
    /// The shield with the page's blocked count (ToolbarPrivacyChip): there, hovered or not, while
    /// the page has blocked requests to count or the privacy panel is open. It is the way into the
    /// panel with the toolbar hidden, and not one of Arc's accessories.
    private let privacyChip = ToolbarPrivacyChip()
    private var showsPrivacyChip = false

    override init(frame: NSRect) {
        tip = ArcTooltipAnchorView(frame: .zero)
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = Design.Radius.control
        layer?.cornerCurve = .continuous
        label.lineBreakMode = .byTruncatingMiddle
        addSubview(label)
        tip.followsCursor = true
        tip.autoresizingMask = [.width, .height]
        addSubview(tip)
        privacyChip.isHidden = true
        privacyChip.action = { [weak self] in self?.actions?.performAction("togglePrivacyPanel") }
        addSubview(privacyChip)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    func show(text: String, url: String, hasTab: Bool, colors: SidebarColors, active: Bool,
              pinned: [(String, String, NSImage?)], protectedMedia: String? = nil, blocked: Int = 0, privacyOpen: Bool = false) {
        // On every website, counting or not: the way into the privacy panel is always in the same place.
        showsPrivacyChip = hasTab && protectedMedia == nil && (blocked > 0 || privacyOpen || PrivacySite.site(ofURL: url) != nil)
        privacyChip.show(blocked: blocked, lit: privacyOpen, ink: colors.textSecondary, hover: colors.plate(.hover))
        self.protectedMedia = protectedMedia
        self.colors = colors
        self.hasTab = hasTab
        tip.text = url
        label.stringValue = text
        label.textColor = hasTab ? colors.textPrimary : colors.textTertiary
        model = (pinned, active)
        refreshAccessories(animated: false)
        refreshFill()
        needsLayout = true
    }

    private func refreshFill() {
        layer?.backgroundColor = (hovering ? colors.selectedFill : colors.pillFill).cgColor
    }

    /// Whether the pins go in this field (else in the grid over the favorites), for its width.
    private var pinsInField = true
    /// A WebKit page's service: the pins dim and say why (docs/protected-media.md).
    private var protectedMedia: String?

    /// Arc's URL-bar accessories (ToolbarComposition.urlFieldAccessories): pinned extensions
    /// (while they leave the address room), Copy Link, then the Site Control Center's sliders,
    /// which show with no extension installed too (#226).
    private func refreshAccessories(animated: Bool) {
        guard showAccessories, hasTab, let m = model, let actions else {
            for v in accessories { v.removeFromSuperview() }
            accessories = []
            accessoryViews = [:]
            shownItems = []
            needsLayout = true
            return
        }
        pinsInField = PinnedExtensionGrid.fitsInURLField(count: m.pinned.count, fieldWidth: bounds.width)
        let icons = Dictionary(m.pinned.map { ($0.0, $0.2) }, uniquingKeysWith: { a, _ in a })
        var nextViews: [NSView] = []
        var nextItems: [ToolbarComposition.Item] = []
        var keptKeys: Set<String> = []
        var addedViews: [NSView] = []
        for item in ToolbarComposition.urlFieldAccessories(pinnedExtensions: m.pinned.map(\.0), fieldWidth: bounds.width) {
            switch item {
            case .pinnedExtension(let id):
                let key = "ext:" + id
                keptKeys.insert(key)
                let b: ToolbarGlyphButton
                if let existing = accessoryViews[key] as? ToolbarGlyphButton {
                    b = existing
                } else {
                    b = ToolbarGlyphButton()
                    accessoryViews[key] = b
                    addSubview(b)
                    addedViews.append(b)
                }
                // Arc's pinned extension buttons have no tooltip (#106), unless they can't run here.
                b.configure(symbol: nil, image: icons[id] ?? nil, help: protectedMedia.map(ExtensionStore.offOnProtectedMedia) ?? "",
                            enabled: protectedMedia == nil, width: 28, iconSize: Design.Icon.image, tint: colors.textSecondary,
                            hover: colors.plate(.hover))
                b.action = { actions.runExtension(id) }
                b.menuProvider = { ExtensionStore.shared.entries.first { $0.extensionID == id }.map(ExtensionsMenu.iconMenu) }
                nextViews.append(b)
            case .copyURL:
                let key = "copy"
                keptKeys.insert(key)
                let copy: SidebarGlyphButton
                if let existing = accessoryViews[key] as? SidebarGlyphButton {
                    copy = existing
                    copy.colors = colors
                } else {
                    copy = SidebarGlyphButton(symbol: "link", size: 28, height: 28, iconSize: Design.Icon.bar, help: "Copy URL (⇧⌘C)", colors: colors) { actions.performAction("copyURL") }
                    accessoryViews[key] = copy
                    addSubview(copy)
                    addedViews.append(copy)
                }
                copy.action = { actions.performAction("copyURL") }
                copy.active = m.active
                nextViews.append(copy)
            case .extensions:
                let key = "extensions"
                keptKeys.insert(key)
                let e: SidebarGlyphButton
                if let existing = accessoryViews[key] as? SidebarGlyphButton {
                    e = existing
                    e.colors = colors
                } else {
                    e = SidebarGlyphButton(symbol: "slider.horizontal.2.square", size: 28, height: 28, iconSize: Design.Icon.bar, help: "Extensions", colors: colors) { actions.showExtensionsMenu() }
                    accessoryViews[key] = e
                    addSubview(e)
                    addedViews.append(e)
                }
                e.action = { actions.showExtensionsMenu() }
                e.active = m.active
                nextViews.append(e)
            default:
                continue
            }
            nextItems.append(item)
        }
        for (k, v) in accessoryViews where !keptKeys.contains(k) {
            v.removeFromSuperview()
            accessoryViews[k] = nil
        }
        accessories = nextViews
        shownItems = nextItems
        if animated {
            for v in addedViews {
                v.alphaValue = 0
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = Design.Motion.fast
                    v.animator().alphaValue = 1
                }
            }
        }
        needsLayout = true
    }

    /// The accessories' hover fill is the sidebar's, not the toolbar's.
    override func layout() {
        super.layout()
        if let m = model, showAccessories, PinnedExtensionGrid.fitsInURLField(count: m.pinned.count, fieldWidth: bounds.width) != pinsInField {
            refreshAccessories(animated: false)
        }
        let h = bounds.height
        // Arc 1.171 (4 Nov): one every 28 pt, the last centred 19 pt in from the end.
        var right = bounds.width - 5
        for v in accessories.reversed() {
            right -= 28
            v.frame = NSRect(x: right, y: (h - 28) / 2, width: 28, height: 28)
        }
        // The shield, before the accessories; a field too narrow for an address beside it goes without.
        let cw = privacyChip.fittingWidth
        let chip = showsPrivacyChip && right - cw - Design.Space.xxs > ToolbarPrivacyChip.addressMinimum
        privacyChip.isHidden = !chip
        if chip {
            right -= cw + (accessories.isEmpty ? 0 : Design.Space.xxs)
            privacyChip.frame = NSRect(x: right, y: (h - Design.Space.controlCompact) / 2, width: cw, height: Design.Space.controlCompact)
        }
        let x: CGFloat = 12
        let lh = label.intrinsicContentSize.height
        label.frame = NSRect(x: x - SidebarText.inset, y: (h - lh) / 2, width: max(0, right - x) + 2 * SidebarText.inset, height: lh)
        tip.frame = NSRect(x: 0, y: 0, width: right, height: h)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas where t.owner === self { removeTrackingArea(t) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        actions?.openCommandBar(hasTab ? .editURL : .newTab)
    }

    /// Runs the shown button's own action, as a click on it would (scenario hook, #226).
    func debugPress(_ item: ToolbarComposition.Item) -> Bool {
        guard let i = shownItems.firstIndex(of: item) else { return false }
        switch accessories[i] {
        case let b as SidebarGlyphButton: b.action()
        case let b as ToolbarGlyphButton: b.action()
        default: return false
        }
        return true
    }
}

// MARK: - Dock

/// Bottom row like Arc's: the Library at the left, tiny space icons in the middle (inactive ones
/// dimmed, icon-less ones dots), "+" at the right. Arc 1.170 (SidebarDock, an NSCollectionView):
/// 34×32 pt cells side by side with no gap, so a press anywhere between two icons still lands on a
/// space. Widths and what each cell draws come from NicheCore's SpaceDock.
final class SpaceDockView: NSView {
    static let cell = CGSize(width: 34, height: 32)
    /// The Library button, centred in the dock's height.
    static let librarySide: CGFloat = 28
    private let store: SidebarStore
    private let ui: SidebarUIState
    private let actions: SidebarActions
    private let library: LibraryButtonView
    private let plus: SidebarGlyphButton
    private var cells: [UUID: SpaceCellView] = [:]
    private var order: [UUID] = []
    private var focused: UUID?
    private var incognito = false
    private var colors = SidebarColors()
    private var hovered: UUID? { didSet { if hovered != oldValue { refreshCells() } } }
    private var reorder: (id: UUID, from: Int, to: Int, start: NSPoint, moved: Bool)?
    private var syncQueued = false

    init(store: SidebarStore, ui: SidebarUIState, actions: SidebarActions) {
        self.store = store
        self.ui = ui
        self.actions = actions
        library = LibraryButtonView(ui: ui, actions: actions)
        // Arc 1.172: a Blank Window's + shows but does nothing.
        plus = SidebarGlyphButton(symbol: "plus", size: 28, iconSize: Design.Icon.regular, help: "New Space", colors: SidebarColors()) { [store, ui] in
            guard !store.isBlank(window: ui.windowID) else { return }
            actions.editSpace(nil)
        }
        super.init(frame: .zero)
        addSubview(library)
        addSubview(plus)
        sync()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    private func sync() {
        syncQueued = false
        var spaces: [Space] = []
        withObservationTracking {
            colors = SidebarColors(store.focusedSpace(window: ui.windowID).theme.palette)
            incognito = store.window(ui.windowID).isIncognito
            let f = store.focusedSpaceID(window: ui.windowID)
            focused = f
            // Arc's single-space mode drops the lone space icon along with the header; incognito and
            // Blank Windows show no space icons (Arc 1.172 keeps the + in a Blank Window).
            spaces = store.isStandalone(window: ui.windowID) || store.hidesSingleSpaceHeader(f) ? [] : store.orderedSpaces
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, !self.syncQueued else { return }
                self.syncQueued = true
                self.sync()
            }
        }
        library.colors = colors
        plus.colors = colors
        plus.isHidden = incognito
        let ids = spaces.map(\.id)
        for (id, c) in cells where !ids.contains(id) {
            c.removeFromSuperview()
            cells[id] = nil
        }
        for s in spaces {
            let c = cells[s.id] ?? {
                let c = SpaceCellView(spaceID: s.id, store: store, ui: ui)
                cells[s.id] = c
                addSubview(c)
                return c
            }()
            c.show(icon: s.icon, title: s.title)
        }
        order = ids
        refreshCells()
        needsLayout = true
    }

    private func refreshCells() {
        let squeezed = SpaceDock.isSqueezed(count: order.count, room: room)
        for (id, c) in cells {
            c.setState(selected: id == focused, hovered: hovered == id && reorder == nil, pressed: reorder?.id == id,
                       squeezed: squeezed, colors: colors)
        }
    }

    /// The room between the Library and + buttons: 217 pt in a 300 pt sidebar.
    private var room: CGFloat { max(0, bounds.width - 63) }

    /// SpaceDock's widths, Arc's: 34 pt each until the share drops under 22, then the open space
    /// keeps 22 and the others split the rest. The strip stays centred, so it never runs past the
    /// buttons.
    private var cellWidths: [CGFloat] {
        SpaceDock.widths(count: order.count, open: focused.flatMap { order.firstIndex(of: $0) }, room: room)
    }

    /// Left edges of the cells, in order.
    private var cellXs: [CGFloat] {
        let ws = cellWidths
        var x = (bounds.width - ws.reduce(0, +)) / 2
        return ws.map { w in defer { x += w }; return x }
    }

    /// The width a dragged space moves by per cell (the cells other than the open one).
    private var pitch: CGFloat { cellWidths.min() ?? Self.cell.width }

    override func layout() {
        super.layout()
        let h = bounds.height
        library.frame = NSRect(x: 0, y: (h - Self.librarySide) / 2, width: Self.librarySide, height: Self.librarySide)
        plus.frame = NSRect(x: bounds.width - 28, y: (h - 28) / 2, width: 28, height: 28)
        // A narrower sidebar can squeeze the dock into dots.
        refreshCells()
        placeCells(animated: false)
    }

    /// The dragged space follows the pointer; the ones it passes slide a cell the other way, like
    /// the gap Arc's collection view opens at the proposed drop index.
    private func placeCells(animated: Bool, dragX: CGFloat = 0) {
        let ws = cellWidths, xs = cellXs, step = pitch
        let y = (bounds.height - Self.cell.height) / 2
        for (i, id) in order.enumerated() {
            guard let c = cells[id] else { continue }
            var x = xs[i]
            if let r = reorder {
                if r.id == id { x += dragX } else if r.from < i && i <= r.to { x -= step } else if r.to <= i && i < r.from { x += step }
            }
            let f = NSRect(x: x, y: y, width: ws[i], height: Self.cell.height)
            if animated && reorder?.id != id { c.animator().frame = f } else { c.frame = f }
        }
        if let r = reorder, let c = cells[r.id] { c.removeFromSuperview(); addSubview(c) }
    }

    private func index(at p: NSPoint) -> Int? {
        guard p.y >= 0, p.y <= bounds.height else { return nil }
        let ws = cellWidths
        return cellXs.indices.first { p.x >= cellXs[$0] && p.x < cellXs[$0] + ws[$0] }
    }

    // Arc's dock items take the mouse themselves (SidebarDockItemView overrides mouseDown:/mouseUp:):
    // a press never moves the window, and every click counts.
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let p = convert(point, from: superview)
        if index(at: p) != nil { return self }
        return super.hitTest(point)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas where t.owner === self { removeTrackingArea(t) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }

    private func point(_ e: NSEvent) -> NSPoint { convert(e.locationInWindow, from: nil) }

    override func mouseMoved(with event: NSEvent) {
        guard reorder == nil else { return }
        let i = index(at: point(event))
        hovered = i.map { order[$0] }
        // The new cell first: its tip replaces the shown one in place. Leaving the old cell first
        // faded that tip out while the new one popped in, two tips for 60 ms (#152).
        if let i, let c = cells[order[i]] { ArcTooltipController.shared.mouseMoved(in: c) }
        for (j, id) in order.enumerated() where j != i { if let c = cells[id] { ArcTooltipController.shared.mouseExited(c) } }
    }
    override func mouseEntered(with event: NSEvent) { mouseMoved(with: event) }
    override func mouseExited(with event: NSEvent) {
        if reorder == nil { hovered = nil }
        for c in cells.values { ArcTooltipController.shared.mouseExited(c) }
    }

    override func mouseDown(with event: NSEvent) {
        let p = point(event)
        guard let i = index(at: p) else { return }
        reorder = (order[i], i, i, p, false)
        refreshCells()
    }

    override func mouseDragged(with event: NSEvent) {
        guard var r = reorder else { return }
        let p = point(event)
        let dx = p.x - r.start.x
        if !r.moved && abs(dx) < 3 && abs(p.y - r.start.y) < 3 { return }
        r.moved = true
        let w = pitch
        let clamped = min(max(dx, -CGFloat(r.from) * w), CGFloat(order.count - 1 - r.from) * w)
        let to = min(max(r.from + Int((clamped / w).rounded()), 0), order.count - 1)
        let changed = to != r.to
        r.to = to
        reorder = r
        if changed {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = Design.Motion.duration(Design.Motion.standard)
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                placeCells(animated: true, dragX: clamped)
            }
        } else {
            placeCells(animated: false, dragX: clamped)
        }
    }

    /// A release inside the pressed cell that didn't move the space switches to it, so a shaky
    /// click still counts; a moved space slides into its cell and the order is saved.
    override func mouseUp(with event: NSEvent) {
        guard let r = reorder else { return }
        let p = point(event)
        guard r.to != r.from else {
            reorder = nil
            if index(at: p) == r.from { store.focusSpace(r.id, window: ui.windowID) }
            hovered = index(at: p).map { order[$0] }
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = Design.Motion.duration(Design.Motion.fast)
                placeCells(animated: true)
            }
            refreshCells()
            return
        }
        // `moveSpace` indexes the full space order; land next to the space now in that cell.
        let target = store.spaceOrder.firstIndex(of: order[r.to]) ?? r.to
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = Design.Motion.duration(Design.Motion.fast)
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            placeCells(animated: true, dragX: CGFloat(r.to - r.from) * pitch)
            cells[r.id]?.animator().frame.origin.x = (cellXs.first ?? 0) + CGFloat(r.to) * pitch
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.reorder = nil
                self.store.moveSpace(r.id, to: target)
                self.refreshCells()
            }
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let i = index(at: point(event)), let space = store.space(order[i]) else { return nil }
        let store = self.store, ui = self.ui, actions = self.actions
        let m = NSMenu()
        m.autoenablesItems = false
        MenuItems.add(m, action: "editSpace") { actions.editSpace(space) }
        m.addItem(.separator())
        MenuItems.add(m, "Move Left") { if let i = store.spaceOrder.firstIndex(of: space.id) { store.moveSpace(space.id, to: max(0, i - 1)) } }
        MenuItems.add(m, "Move Right") { if let i = store.spaceOrder.firstIndex(of: space.id) { store.moveSpace(space.id, to: i + 1) } }
        m.addItem(.separator())
        MenuItems.add(m, action: "deleteSpace") {
            store.focusSpace(space.id, window: ui.windowID)
            actions.performAction("deleteSpace")
        }
        return m
    }
}

/// One space in the dock: its emoji or symbol, dimmed and desaturated unless selected, hovered or
/// pressed, or Arc's dot: for a space with no icon, and for every space but the open one when the
/// dock is squeezed (#252). A tab dragged onto it moves there; held over it, Arc switches to that
/// space so the tab can be carried into its list.
final class SpaceCellView: NSView, ArcTooltipTarget {
    private let spaceID: UUID
    private let store: SidebarStore
    private let ui: SidebarUIState
    private let emoji = NSTextField.sidebarLabel(size: Design.Icon.regular)
    private let emojiHolder = NSView()
    /// An Icon-tab glyph (Space.symbol) in the emoji's place.
    private let symbol = NSImageView()
    private var symbolName: String?
    private var symbolColored = false
    /// Arc's dot, outside `emojiHolder` so its own ink sets how faint it is.
    private let dot = CALayer()
    private var icon = SpaceIcon.none
    private var mark = SpaceDockMark.dot(diameter: SpaceDock.dotDiameter)
    private var title = ""
    private var selected = false
    private var colors = SidebarColors()
    private var state: (Bool, Bool, Bool)?
    private var targeted = false { didSet { if targeted != oldValue { refreshFill() } } }
    private var lit = false

    init(spaceID: UUID, store: SidebarStore, ui: SidebarUIState) {
        self.spaceID = spaceID
        self.store = store
        self.ui = ui
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = Design.Radius.inset
        layer?.cornerCurve = .continuous
        emojiHolder.wantsLayer = true
        emojiHolder.layerUsesCoreImageFilters = true
        emoji.alignment = .center
        emojiHolder.addSubview(emoji)
        addSubview(emojiHolder)
        dot.actions = ["bounds": NSNull(), "position": NSNull(), "backgroundColor": NSNull(), "hidden": NSNull(), "cornerRadius": NSNull()]
        layer?.addSublayer(dot)
        registerForDraggedTypes([.nicheSidebarItem])
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(icon: SpaceIcon, title: String) {
        self.icon = icon
        self.title = title
        setAccessibilityLabel(title)
        needsLayout = true
    }

    /// `squeezed`: the dock is too narrow for icons, so every space but the open one is a dot.
    func setState(selected: Bool, hovered: Bool, pressed: Bool, squeezed: Bool, colors: SidebarColors) {
        self.selected = selected
        self.colors = colors
        lit = selected || hovered || pressed
        let mark = SpaceDock.mark(for: icon, isOpen: selected, squeezed: squeezed)
        if mark != self.mark { self.mark = mark; needsLayout = true }
        switch mark {
        case .emoji(let e):
            emoji.stringValue = e
            showSymbol(nil)
        case .symbol(let name):
            emoji.stringValue = ""
            showSymbol(name)
        case .dot:
            emoji.stringValue = ""
            showSymbol(nil)
        }
        emojiHolder.isHidden = { if case .dot = mark { return true } else { return false } }()
        dot.isHidden = !emojiHolder.isHidden
        dot.backgroundColor = (colors.isDark ? NSColor.white : NSColor.black)
            .withAlphaComponent(SpaceDock.dotAlpha(dark: colors.isDark, lit: lit)).cgColor
        emojiHolder.alphaValue = lit ? 1 : 0.45
        symbol.contentTintColor = symbolColored ? nil : colors.textPrimary
        emojiHolder.layer?.filters = lit ? nil : [CIFilter(name: "CIColorControls", parameters: ["inputSaturation": 0.2])!]
        refreshFill(hovered || pressed)
    }

    private func showSymbol(_ name: String?) {
        guard symbolName != name else { return }
        symbolName = name
        let picture = name.map { SpaceIconCatalog.image($0) }
        symbol.image = picture?.image
        symbolColored = picture?.colored ?? false
        symbol.isHidden = name == nil
        if symbol.superview == nil { symbol.imageScaling = .scaleNone; emojiHolder.addSubview(symbol) }
    }

    /// The hovered or pressed cell, as in Arc: the hover plate, a glyph plate's corners.
    private func refreshFill(_ on: Bool? = nil) {
        let fill = colors.plate(.hover)
        let show = targeted || (on ?? (lit && !selected))
        layer?.backgroundColor = (show ? fill : .clear).cgColor
    }

    override func layout() {
        super.layout()
        emojiHolder.frame = bounds
        // An icon only shows in a cell of 22 pt or more (squeezed cells are dots), so it keeps its size.
        let size = Design.Icon.regular
        if emoji.font?.pointSize != size { emoji.font = .systemFont(ofSize: size) }
        let h = emoji.intrinsicContentSize.height
        emoji.frame = NSRect(x: 0, y: (bounds.height - h) / 2, width: bounds.width, height: h)
        symbol.frame = bounds
        symbol.symbolConfiguration = Design.Icon.configuration(Design.Icon.small)
        if case .dot(let d) = mark {
            dot.bounds = CGRect(x: 0, y: 0, width: d, height: d)
            dot.cornerRadius = Design.Radius.pill(d)
            dot.position = CGPoint(x: bounds.midX, y: bounds.midY)
        }
    }

    override func accessibilityPerformPress() -> Bool {
        store.focusSpace(spaceID, window: ui.windowID)
        return true
    }

    private func draggedID(_ info: NSDraggingInfo) -> UUID? {
        guard let data = info.draggingPasteboard.data(forType: .nicheSidebarItem),
              let d = try? JSONDecoder().decode(SidebarDragItem.self, from: data) else { return nil }
        return d.id
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard draggedID(sender) != nil else { return [] }
        targeted = true
        if !selected {
            let id = spaceID
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                guard let self, self.targeted else { return }
                self.store.focusSpace(id, window: self.ui.windowID)
            }
        }
        return sender.draggingSourceOperationMask.contains(.move) ? .move : .copy
    }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        draggedID(sender) == nil ? [] : (sender.draggingSourceOperationMask.contains(.move) ? .move : .copy)
    }
    override func draggingExited(_ sender: NSDraggingInfo?) { targeted = false }
    override func draggingEnded(_ sender: NSDraggingInfo) { targeted = false }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        targeted = false
        guard let id = draggedID(sender) else { return false }
        // A picked tab takes the other picks along, as a drop in the list does.
        store.moveTabs(ui.group(for: id, in: store), toSpace: spaceID)
        if store.focusedSpaceID(window: ui.windowID) != spaceID { ui.clearPicks() }
        return true
    }

    // Arc's tip: the space's name, its profile in a pill, then Go to Space N's keys for the
    // space's place in the order (⌃1–⌃9, the user's own if rebound; none past the ninth).
    var text: String { title }
    var keys: [String] {
        guard let i = store.spaceOrder.firstIndex(of: spaceID), i < 9 else { return [] }
        return KeyBindingRegistry.shared.action("space\(i + 1)")?.primary?.caps ?? []
    }
    var badge: String? { store.profile(store.space(spaceID)?.profileID)?.name ?? "Default" }
    // Arc 1.171: ~0.62 s after the pointer stops (two 120 Hz recordings, 3 Nov 2026), sooner
    // than a control's tip. Niche's panel takes ~0.07 s more to reach the screen.
    var idleDelay: TimeInterval { 0.55 }
    var placement: ArcTooltipPlacement { .above }
    var followsCursor: Bool { false }
    var subtitle: String? { nil }
    var optionText: String? { nil }
    var onShow: (() -> Void)? { nil }
    var screenFrame: NSRect { window?.convertToScreen(convert(bounds, to: nil)) ?? .zero }
    var hostWindow: NSWindow? { window }
}

/// Arc's Library button (a box with a confetti puff, drawn by LibraryGlyph) and, over it, the
/// latest download's "bin" (DownloadsUI.DownloadToLibrary): the file's thumbnail, 32 pt with
/// 8 pt corners, up and to the right of the glyph. It drops in from 6 pt above, overshoots 12 pt
/// below and settles (Arc 1.170 at 60 fps), and is faint while the window is in the background.
final class LibraryButtonView: NSView {
    /// The bin's drop, start to rest, in that capture.
    private static let dropTime: TimeInterval = 0.4
    private let ui: SidebarUIState
    private let actions: SidebarActions
    private let glyph = NSImageView()
    private let tip: ArcTooltipAnchorView
    private let bin = NSView()
    private let binImage = CALayer()
    private let binTip: ArcTooltipAnchorView
    private var shownDownload: UInt32?
    /// The ring round the glyph while files download (DownloadProgressRing): a faint track and
    /// the accent arc over it, filling as the bytes arrive or turning when the size isn't known.
    private let ring = NSView()
    private let ringTrack = CAShapeLayer()
    private let ringArc = CAShapeLayer()
    private var shownRing = DownloadProgressRing.hidden
    private enum Ring {
        /// Just inside the glyph's hover plate.
        static let diameter: CGFloat = Design.Icon.plate - Design.Space.xxs
        static let line: CGFloat = 2
        /// The arc that turns when a download has no size, and the least a filling ring shows,
        /// so a download that has just begun is already visible.
        static let turningArc: CGFloat = 0.28
        static let least: CGFloat = 0.04
        /// One turn of that arc.
        static let turn: TimeInterval = 0.9
        /// The thumbnail of a file still arriving: this faint, and the part received at full
        /// strength over it, from the bottom up. Without a size it breathes between the two.
        static let pending: Float = 0.3
        static let breath: TimeInterval = 0.8
    }
    /// The received part of the thumbnail: the same picture, masked from the bottom up.
    private let binFill = CALayer()
    private let binFillMask = CALayer()
    private var hovering = false { didSet { if hovering != oldValue { refresh() } } }
    var colors = SidebarColors() { didSet { if colors != oldValue { glyph.image = LibraryGlyph.image(dark: colors.isDark); refresh() } } }
    static let binOffset = CGSize(width: 9, height: -12)
    /// The download bin's frame, for Tidy Downloads' card to point at.
    var binFrame: NSRect { bin.frame }

    init(ui: SidebarUIState, actions: SidebarActions) {
        self.ui = ui
        self.actions = actions
        tip = ArcTooltipAnchorView(frame: .zero)
        binTip = ArcTooltipAnchorView(frame: .zero)
        super.init(frame: .zero)
        wantsLayer = true
        // Round the glyph's hover fill. Rounding the button itself clips the overhanging thumbnail.
        glyph.wantsLayer = true
        glyph.layer?.cornerRadius = Design.Radius.inset
        glyph.layer?.cornerCurve = .continuous
        glyph.imageScaling = .scaleNone
        glyph.image = LibraryGlyph.image(dark: false)
        addSubview(glyph)
        (tip.text, tip.keys) = ArcTooltipLabel.split("View Library (⇧⌘L)")
        tip.placement = .trailing
        addSubview(tip)
        ring.wantsLayer = true
        ring.alphaValue = 0
        for arc in [ringTrack, ringArc] {
            arc.fillColor = nil
            arc.lineWidth = Ring.line
            arc.lineCap = .round
            arc.actions = ["strokeEnd": NSNull(), "strokeColor": NSNull(), "bounds": NSNull(), "position": NSNull(), "path": NSNull()]
            ring.layer?.addSublayer(arc)
        }
        ringArc.strokeEnd = 0
        addSubview(ring)
        bin.wantsLayer = true
        binImage.cornerRadius = Design.Radius.row
        binImage.cornerCurve = .continuous
        binImage.masksToBounds = true
        binImage.contentsGravity = .resizeAspectFill
        bin.layer?.addSublayer(binImage)
        binFill.cornerRadius = Design.Radius.row
        binFill.cornerCurve = .continuous
        binFill.masksToBounds = true
        binFill.contentsGravity = .resizeAspectFill
        binFill.isHidden = true
        binFillMask.backgroundColor = NSColor.black.cgColor
        binFill.mask = binFillMask
        bin.layer?.addSublayer(binFill)
        bin.addSubview(binTip)
        bin.isHidden = true
        addSubview(bin)
        ui.libraryAnchor = self
        refresh()
        observe()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    private func observe() {
        let (download, active, live, trayOpen) = withObservationTracking {
            (ui.recentDownload, ui.appActive, DownloadHistory.shared.live, ui.downloadsListOpen)
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
        let progress = DownloadProgressRing.ring(for: live)
        // The thumbnail carries the progress when there is one; the ring round the glyph otherwise.
        // With the list open the file is a row in it; its thumbnail steps aside so it doesn't sit
        // on the last row, and the ring carries the progress meanwhile.
        ring.isHidden = download != nil && !trayOpen
        show(progress)
        guard let download else { bin.isHidden = true; shownDownload = nil; return }
        bin.isHidden = trayOpen
        binImage.contents = download.image
        binFill.contents = download.image
        fillBin(progress)
        bin.alphaValue = active ? 1 : 0.4
        binTip.text = (download.path as NSString).lastPathComponent
        if shownDownload != download.id {
            shownDownload = download.id
            drop()
        }
    }

    private func drop() {
        // Under Reduce motion the thumbnail is simply there.
        guard !Design.Motion.reduced else { return }
        let y = CAKeyframeAnimation(keyPath: "transform.translation.y")
        // Flipped view: positive y is down on screen.
        y.values = [-6, 12, 12, -2, 0].map { NSNumber(value: Double($0) * (bin.layer?.isGeometryFlipped == true ? 1 : -1)) }
        y.keyTimes = [0, 0.15, 0.2, 0.33, 0.4].map { NSNumber(value: $0 / Self.dropTime) }
        y.timingFunctions = [CAMediaTimingFunction(name: .easeInEaseOut), CAMediaTimingFunction(name: .linear),
                             CAMediaTimingFunction(name: .easeInEaseOut), CAMediaTimingFunction(name: .easeInEaseOut)]
        y.duration = Self.dropTime
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        fade.duration = Design.Motion.exit
        bin.layer?.add(y, forKey: "drop")
        bin.layer?.add(fade, forKey: "fade")
    }

    /// The ring follows the downloads: it appears with the first byte, fills (or turns), and
    /// closes to a full circle before it fades when the last one ends.
    private func show(_ next: DownloadProgressRing) {
        guard next != shownRing else { return }
        let was = shownRing
        shownRing = next
        setAccessibilityValue(next.spoken)
        let from = ringArc.presentation()?.strokeEnd ?? ringArc.strokeEnd
        let reduced = Design.Motion.reduced
        func sweep(to end: CGFloat) {
            ringArc.strokeEnd = end
            guard !reduced else { return }
            let a = CABasicAnimation(keyPath: "strokeEnd")
            a.fromValue = from
            a.toValue = end
            a.duration = Design.Motion.standard
            a.timingFunction = Design.Motion.curve
            ringArc.add(a, forKey: "fill")
        }
        func fade(to alpha: CGFloat, over duration: TimeInterval) {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = Design.Motion.duration(duration)
                ring.animator().alphaValue = alpha
            }
        }
        switch next {
        case .hidden:
            ringArc.removeAnimation(forKey: "turn")
            // A ring that was filling closes first, so the last thing seen is a whole circle.
            if case .filled = was { sweep(to: 1) }
            fade(to: 0, over: Design.Motion.slow)
        case .turning:
            ringArc.removeAnimation(forKey: "fill")
            ringArc.strokeEnd = Ring.turningArc
            if !reduced, ringArc.animation(forKey: "turn") == nil {
                let turn = CABasicAnimation(keyPath: "transform.rotation.z")
                turn.fromValue = 0
                turn.toValue = 2 * Double.pi
                turn.duration = Ring.turn
                turn.repeatCount = .infinity
                ringArc.add(turn, forKey: "turn")
            }
            fade(to: 1, over: Design.Motion.fast)
        case .filled(let share):
            ringArc.removeAnimation(forKey: "turn")
            sweep(to: max(Ring.least, CGFloat(share)))
            fade(to: 1, over: Design.Motion.fast)
        }
    }

    /// The thumbnail fills from the bottom as the file arrives, and is whole when it has.
    private func fillBin(_ progress: DownloadProgressRing) {
        let side = bin.bounds.height
        CATransaction.begin()
        CATransaction.setAnimationDuration(Design.Motion.duration(Design.Motion.standard))
        switch progress {
        case .hidden:
            binImage.removeAnimation(forKey: "breath")
            binImage.opacity = 1
            binFill.isHidden = true
        case .turning:
            binFill.isHidden = true
            if Design.Motion.reduced {
                binImage.opacity = (1 + Ring.pending) / 2
            } else if binImage.animation(forKey: "breath") == nil {
                binImage.opacity = 1
                let breath = CABasicAnimation(keyPath: "opacity")
                breath.fromValue = Ring.pending
                breath.toValue = 1
                breath.duration = Ring.breath
                breath.autoreverses = true
                breath.repeatCount = .infinity
                breath.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                binImage.add(breath, forKey: "breath")
            }
        case .filled(let share):
            binImage.removeAnimation(forKey: "breath")
            binImage.opacity = Ring.pending
            binFill.isHidden = false
            let height = side * max(Ring.least, CGFloat(share))
            // From the thumbnail's bottom edge. A layer-backed view's sublayers measure y from the
            // top here (seen on screen, 13 Nov 2026), unless the layer says it is flipped.
            let fromTop = bin.layer?.isGeometryFlipped != true
            binFillMask.frame = CGRect(x: 0, y: fromTop ? side - height : 0, width: bin.bounds.width, height: height)
        }
        CATransaction.commit()
    }

    private func refresh() {
        glyph.layer?.backgroundColor = (hovering ? colors.hoverFill : .clear).cgColor
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ringTrack.strokeColor = colors.plate(.strong).cgColor
        ringArc.strokeColor = Design.accentNS.cgColor
        CATransaction.commit()
    }

    override func layout() {
        super.layout()
        glyph.frame = bounds
        tip.frame = bounds
        ring.frame = NSRect(x: bounds.midX - Ring.diameter / 2, y: bounds.midY - Ring.diameter / 2, width: Ring.diameter, height: Ring.diameter)
        // From twelve o'clock, clockwise (the view is flipped, so angles run that way round).
        let circle = CGMutablePath()
        circle.addArc(center: CGPoint(x: ring.bounds.midX, y: ring.bounds.midY), radius: (Ring.diameter - Ring.line) / 2,
                      startAngle: -.pi / 2, endAngle: 1.5 * .pi, clockwise: false)
        for arc in [ringTrack, ringArc] {
            arc.frame = ring.bounds
            arc.path = circle
        }
        let c = NSPoint(x: bounds.midX + Self.binOffset.width, y: bounds.midY + Self.binOffset.height)
        bin.frame = NSRect(x: c.x - 16, y: c.y - 16, width: 32, height: 32)
        binImage.frame = bin.bounds
        binFill.frame = bin.bounds
        binTip.frame = bin.bounds
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let p = convert(point, from: superview)
        if !bin.isHidden, bin.frame.contains(p) { return self }
        return bounds.contains(p) ? self : nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas where t.owner === self { removeTrackingArea(t) }
        // Rebuilt under a resting pointer (the downloads list opening relays the column): no
        // mouseEntered comes, and without assumeInside no mouseExited either, so the plate stuck.
        // Only a pointer over this window: another of Niche's windows can cover the sidebar's corner.
        let inside = pointerIsOnShownPart
            && window.map { NSWindow.windowNumber(at: NSEvent.mouseLocation, belowWindowWithWindowNumber: 0) == $0.windowNumber } == true
        var options: NSTrackingArea.Options = [.mouseEnteredAndExited, .activeAlways, .inVisibleRect]
        if inside { options.insert(.assumeInside) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: options, owner: self, userInfo: nil))
        if hovering != inside { setHovering(inside) }
    }
    override func mouseEntered(with event: NSEvent) { setHovering(true) }
    override func mouseExited(with event: NSEvent) { setHovering(false) }
    private func setHovering(_ on: Bool) {
        hovering = on
        ui.libraryHovered = on
        ui.downloadsHoverChanged()
    }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if !bin.isHidden, bin.frame.contains(p), let path = ui.recentDownload?.path {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
        } else if bounds.contains(p) {
            actions.toggleLibrary()
        }
    }
}
