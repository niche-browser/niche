import AppKit
import UniformTypeIdentifiers

/// The downloads list: resting on the Library button brings up a card with the recent downloads,
/// newest at the bottom beside the pointer, over the end of the tab list. It rises a little as it
/// fades in, and closes a moment after the pointer leaves.
enum DownloadsTrayMetrics {
    /// The card's distance from the sidebar's edges: the player's, whose place it takes.
    static let inset = NowPlayingMetrics.inset
    static let rowPitch: CGFloat = 52
    static let thumbnail: CGFloat = 36
    /// How far into a hover it opens and how soon after it closes.
    static let openDelay: TimeInterval = 0.2
    static let closeDelay: TimeInterval = 0.07
    /// How far the card travels as it comes and goes.
    static let rise: CGFloat = 8
    /// A file with no thumbnail yet: a white tile.
    static let placeholder = NSColor.white.withAlphaComponent(0.9)
    /// The card's ground: opaque and neutral, as the command bar's, so it sits on any space's colour.
    static let groundDark = NSColor(srgbRed: 0.16, green: 0.165, blue: 0.175, alpha: 1)
    static let groundLight = NSColor(white: 0.99, alpha: 1)
    /// The line over the rows: "Downloads" and Clear.
    static let header: CGFloat = 36
    /// The card's edge to the plates in it, and a plate's to what is on it.
    static let plateInset: CGFloat = 6
    static let plateTextInset: CGFloat = 8
    /// A thumbnail to its row's text.
    static let textGap: CGFloat = 10
    /// The gap between two rows' plates, half on each.
    static let plateGap: CGFloat = 1
    /// The bar under a running download's two lines.
    static let progressHeight: CGFloat = 3
    /// What the bar shows of a download with no size: a third of the track, crossing it.
    static let sweepShare: CGFloat = 0.3
    static let sweep: TimeInterval = 1.2
    /// The track under the bar's fill, as a share of the ink.
    static let trackAlpha: CGFloat = 0.14
    /// How long a list opened for a held download stays up untouched (as long as the rename card).
    static let attentionTime: TimeInterval = 8
    static func listHeight(rows: Int) -> CGFloat { rows == 0 ? 0 : header + CGFloat(rows) * rowPitch + plateInset }
}

extension SidebarUIState {
    /// A download Chromium held for a decision (DownloadDanger): the list opens on its own, as
    /// Chrome's bubble does, and closes like a hovered one once the pointer has been and gone, or
    /// after `attentionTime` untouched.
    func showDownloadsListForAttention() {
        downloadsListWork?.cancel()
        downloadsListOpen = true
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.libraryHovered, !self.downloadsListHovered else { return }
                if DownloadSafetyPolicy.preventsAutoClose(hasHeldDownload: DownloadHistory.shared.live.contains(where: \.awaitingDecision)) { return }
                self.downloadsListOpen = false
            }
        }
        downloadsListWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + DownloadsTrayMetrics.attentionTime, execute: work)
    }

    func downloadsHoverChanged() {
        downloadsListWork?.cancel()
        let open = (libraryHovered || downloadsListHovered) && !DownloadHistory.shared.recent.isEmpty
        guard open != downloadsListOpen else { return }
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.downloadsListOpen = open } }
        downloadsListWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (open ? DownloadsTrayMetrics.openDelay : DownloadsTrayMetrics.closeDelay), execute: work)
    }
}

/// The card itself, pinned to the bottom of the tab list's area.
@MainActor
final class DownloadsTrayView: NSView {
    private let ui: SidebarUIState
    var colors = SidebarColors() { didSet { if colors != oldValue { for r in rows { r.colors = colors }; header.colors = colors; paintCard() } } }
    private let card = FlippedView()
    private var rows: [DownloadsTrayRowView] = []
    private var shownOpen = false
    private var ticker: Timer?
    private let header: DownloadsTrayHeaderView

    /// `showAll` opens Library ▸ Downloads.
    init(ui: SidebarUIState, showAll: @escaping () -> Void = {}) {
        self.ui = ui
        header = DownloadsTrayHeaderView(showAll: showAll)
        super.init(frame: .zero)
        wantsLayer = true
        card.wantsLayer = true
        card.layer?.cornerRadius = Design.Radius.card
        card.layer?.cornerCurve = .continuous
        card.layer?.borderWidth = Design.Space.hair
        card.shadow = NSShadow()
        card.layer?.shadowOpacity = 1
        card.layer?.shadowColor = Design.Shadow.cardColor.cgColor
        card.layer?.shadowRadius = Design.Shadow.cardRadius
        card.layer?.shadowOffset = CGSize(width: 0, height: -Design.Shadow.cardOffset)
        card.alphaValue = 0
        card.addSubview(header)
        addSubview(card)
        observe()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    private func paintCard() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        card.layer?.backgroundColor = (colors.isDark ? DownloadsTrayMetrics.groundDark : DownloadsTrayMetrics.groundLight).cgColor
        card.layer?.borderColor = colors.rule.cgColor
        CATransaction.commit()
    }

    private func observe() {
        let (entries, open, _) = withObservationTracking {
            (DownloadHistory.shared.recent, ui.downloadsListOpen, DownloadHistory.shared.thumbnails.count)
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
        while rows.count < entries.count {
            let r = DownloadsTrayRowView()
            r.colors = colors
            rows.append(r)
            card.addSubview(r)
        }
        while rows.count > entries.count { rows.removeLast().removeFromSuperview() }
        // The last row went under the pointer (Clear, Remove): a hidden view gets no mouseExited.
        if entries.isEmpty { setHovered(false) }
        for (r, e) in zip(rows, entries) { r.show(e) }
        header.canClear = DownloadHistory.shared.canClear
        refreshAges()
        if open != shownOpen {
            animate(open: open)
            // The pointer may already rest where a row has just come up.
            let point = window.map { convert($0.mouseLocationOutsideOfEventStream, from: nil) }
            if open, let point, shownPartContains(point) { pointer(at: point) } else { for r in rows { r.hovering = false } }
        }
        // TimelineView(.periodic(by: 1)): the ages tick while the list is up.
        if open, ticker == nil {
            ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshAges() }
            }
        } else if !open {
            ticker?.invalidate()
            ticker = nil
        }
        needsLayout = true
    }

    private func refreshAges() {
        let now = Date()
        for r in rows { r.now = now }
    }

    /// The card rises as it fades in and sinks back faster, from wherever it is: under Reduce motion
    /// it fades in place.
    private func animate(open: Bool) {
        shownOpen = open
        guard let layer = card.layer else { return }
        let from = layer.presentation() ?? layer
        let low = Design.Motion.reduced ? 0 : DownloadsTrayMetrics.rise
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = from.opacity
        fade.toValue = open ? 1 : 0
        let move = CABasicAnimation(keyPath: "transform.translation.y")
        move.fromValue = layer.animation(forKey: Self.travelKey) == nil ? (open ? low : 0) : from.value(forKeyPath: "transform.translation.y")
        move.toValue = open ? 0 : low
        let both = CAAnimationGroup()
        both.animations = [fade, move]
        both.duration = open ? Design.Motion.standard : Design.Motion.fast
        both.timingFunction = Design.Motion.curve
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        card.alphaValue = open ? 1 : 0
        layer.add(both, forKey: Self.travelKey)
        CATransaction.commit()
    }

    private static let travelKey = "openClose"

    override func layout() {
        super.layout()
        let m = DownloadsTrayMetrics.self
        card.frame = NSRect(x: m.inset, y: 0, width: max(0, bounds.width - 2 * m.inset), height: m.listHeight(rows: rows.count))
        card.layer?.shadowPath = CGPath(roundedRect: card.bounds, cornerWidth: Design.Radius.card, cornerHeight: Design.Radius.card, transform: nil)
        header.frame = NSRect(x: 0, y: 0, width: card.bounds.width, height: m.header)
        for (i, r) in rows.enumerated() {
            r.frame = NSRect(x: 0, y: m.header + CGFloat(i) * m.rowPitch, width: card.bounds.width, height: m.rowPitch)
        }
    }

    // MARK: Pointer

    /// The list's own height: the view reaches further down, to the Library button, only to keep
    /// the pointer (SidebarBottom.trayHoverBottom); a click there goes to what is under it.
    var listHeight: CGFloat = 0

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard shownOpen else { return nil }
        // `point` is in the superview's coordinates; the list's part is its top `listHeight`.
        guard convert(point, from: superview).y < listHeight else { return nil }
        return super.hitTest(point)
    }

    /// One tracking area for the tray: it says which row the pointer is on. Rows change under the
    /// pointer (their buttons come and go), which re-makes tracking areas; an area made under a
    /// resting pointer gets no mouseEntered, so it is told the pointer is inside.
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas where t.owner === self { removeTrackingArea(t) }
        let point = window.map { convert($0.mouseLocationOutsideOfEventStream, from: nil) }
        let inside = point.map { shownPartContains($0) } ?? false
        var options: NSTrackingArea.Options = [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect]
        if inside { options.insert(.assumeInside) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: options, owner: self, userInfo: nil))
        pointer(at: inside ? point : nil)
    }

    override func mouseEntered(with event: NSEvent) { pointer(at: convert(event.locationInWindow, from: nil)) }
    override func mouseMoved(with event: NSEvent) { pointer(at: convert(event.locationInWindow, from: nil)) }
    override func mouseExited(with event: NSEvent) { pointer(at: nil) }

    /// The row under the pointer shows its plate and buttons; nil when the pointer is off the tray.
    private func pointer(at point: NSPoint?) {
        let open = ui.downloadsListOpen
        let inCard = point.map { card.convert($0, from: self) }
        for r in rows { r.hovering = open && inCard.map { r.frame.contains($0) } ?? false }
        setHovered(open && point != nil)
    }

    /// `niche://debug?downloadsHover=<row>`: the row (0 is the top one) as the pointer would have
    /// it, for a check that can't move the pointer; -1 for none.
    func debugHover(row: Int) {
        for (i, r) in rows.enumerated() { r.hovering = i == row }
    }

    private func setHovered(_ h: Bool) {
        guard ui.downloadsListHovered != h else { return }
        ui.downloadsListHovered = h
        ui.downloadsHoverChanged()
    }
}

/// The line over the tray's rows: "Downloads", which opens Library ▸ Downloads, and Clear.
@MainActor
private final class DownloadsTrayHeaderView: NSView {
    var colors = SidebarColors() { didSet { refresh() } }
    var canClear = false { didSet { if canClear != oldValue { refresh() } } }
    private let title = TrayTextButton(title: "Downloads", chevron: true, help: "Show All Downloads")
    private let clear = TrayTextButton(title: "Clear", chevron: false, help: "Clear Downloads")

    init(showAll: @escaping () -> Void) {
        super.init(frame: .zero)
        wantsLayer = true
        title.action = showAll
        clear.action = { DownloadHistory.shared.clear() }
        addSubview(title)
        addSubview(clear)
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    private func refresh() {
        title.colors = colors
        clear.colors = colors
        clear.isHidden = !canClear
    }

    override func layout() {
        super.layout()
        let m = DownloadsTrayMetrics.self
        let h = Design.Space.controlCompact
        let y = (bounds.height - h) / 2
        // Its word starts where the rows' thumbnails do.
        title.frame = NSRect(x: m.plateInset, y: y, width: title.fittingWidth, height: h)
        let w = clear.fittingWidth
        clear.frame = NSRect(x: bounds.width - m.plateInset - w, y: y, width: w, height: h)
    }
}

/// A word in the tray's header that is a button: a hover plate under it, a chevron after it when
/// it leads somewhere.
@MainActor
private final class TrayTextButton: NSView {
    var action: () -> Void = {}
    var colors = SidebarColors() { didSet { refresh() } }
    private let label = NSTextField.sidebarLabel(size: Design.TextSize.caption.rawValue, weight: .semibold)
    private let chevron = NSImageView()
    private var hovering = false { didSet { if hovering != oldValue { refresh() } } }

    init(title: String, chevron shows: Bool, help: String) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = Design.Radius.inset
        layer?.cornerCurve = .continuous
        label.stringValue = title
        addSubview(label)
        chevron.image = Design.Icon.symbol("chevron.right", size: Design.Icon.tiny, weight: .bold)
        chevron.isHidden = !shows
        addSubview(chevron)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(help)
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    var fittingWidth: CGFloat {
        let text = ceil(label.intrinsicContentSize.width)
        return Design.Space.m + text + (chevron.isHidden ? 0 : Design.Space.xs + Design.Icon.tiny) + Design.Space.m
    }

    private func refresh() {
        label.textColor = colors.ink(.secondary)
        chevron.contentTintColor = colors.ink(.tertiary)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.backgroundColor = (hovering ? colors.plate(.hover) : .clear).cgColor
        CATransaction.commit()
    }

    override func layout() {
        super.layout()
        let text = ceil(label.intrinsicContentSize.width), h = ceil(label.intrinsicContentSize.height)
        label.frame = NSRect(x: Design.Space.m - SidebarText.inset, y: (bounds.height - h) / 2, width: text + 2 * SidebarText.inset, height: h)
        chevron.frame = NSRect(x: Design.Space.m + text + Design.Space.xs, y: (bounds.height - Design.Icon.tiny) / 2,
                               width: Design.Icon.tiny, height: Design.Icon.tiny)
    }

    override var mouseDownCanMoveWindow: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { !isHiddenOrHasHiddenAncestor && frame.contains(point) ? self : nil }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas where t.owner === self { removeTrackingArea(t) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func viewDidHide() { hovering = false }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { action() }
    }

    override func accessibilityPerformPress() -> Bool {
        guard !isHiddenOrHasHiddenAncestor else { return false }
        action()
        return true
    }
}

/// A download in the tray: its thumbnail, its name over what it is doing, a bar while it runs, and
/// under the pointer a plate with the two buttons its state calls for (`DownloadAction`). A
/// right-click has every action. A finished file opens on a click and drags out.
@MainActor
private final class DownloadsTrayRowView: NSView, NSDraggingSource {
    var colors = SidebarColors() { didSet { if colors != oldValue { refresh() } } }
    private var listed: DownloadHistory.Listed?
    /// The finished file this row stands for (live rows have nothing to open or drag yet).
    private var entry: DownloadHistory.Entry? {
        if case .finished(let e)? = listed { return e }
        return nil
    }
    var now = Date() { didSet { refreshAge() } }
    private let plate = CALayer()
    private let thumb = NSView()
    private let name = NSTextField.sidebarLabel(size: Design.TextSize.body.rawValue)
    private let age = NSTextField.sidebarLabel(size: Design.TextSize.detail.rawValue)
    private let progress = DownloadProgressBar()
    private var buttons: [SidebarGlyphButton] = []
    private var decisionButtons: [TrayDecisionButton] = []
    private var shownButtons: [DownloadAction] = []
    private var shownAsDecisionPills = false
    private var downAt: NSPoint?
    /// Set by the tray, which follows the pointer for all its rows.
    var hovering = false { didSet { if hovering != oldValue { refreshHover() } } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        plate.cornerRadius = Design.Radius.row
        plate.cornerCurve = .continuous
        plate.actions = ["backgroundColor": NSNull(), "bounds": NSNull(), "position": NSNull()]
        layer?.addSublayer(plate)
        thumb.wantsLayer = true
        thumb.layer?.cornerRadius = Design.Radius.inset
        thumb.layer?.cornerCurve = .continuous
        thumb.layer?.masksToBounds = true
        thumb.layer?.contentsGravity = .resizeAspectFill
        addSubview(thumb)
        name.lineBreakMode = .byTruncatingMiddle
        addSubview(name)
        age.font = Design.Font.digits(.detail)
        addSubview(age)
        addSubview(progress)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    /// Also when only a thumbnail arrived, and on every progress report.
    func show(_ l: DownloadHistory.Listed) {
        listed = l
        refresh()
    }

    private func refresh() {
        name.textColor = colors.ink(.primary)
        guard let listed else { return }
        var image: NSImage?
        switch listed {
        case .finished(let e):
            name.stringValue = (e.path as NSString).lastPathComponent
            image = DownloadHistory.shared.thumbnail(for: e.path)
        case .live(let l):
            // Still running, failed or cancelled: the file type's icon, as in the bin before it lands.
            name.stringValue = l.name
            image = NSWorkspace.shared.icon(for: UTType(filenameExtension: (l.name as NSString).pathExtension) ?? .data)
        }
        if let image {
            // .aspectRatio(contentMode: .fill): the layer fills and crops.
            let scale = window?.backingScaleFactor ?? 2
            var rect = NSRect(x: 0, y: 0, width: DownloadsTrayMetrics.thumbnail, height: DownloadsTrayMetrics.thumbnail)
            thumb.layer?.contents = image.cgImage(forProposedRect: &rect, context: nil, hints: [.ctm: AffineTransform(scale: scale)])
            thumb.layer?.contentsScale = scale
            thumb.layer?.backgroundColor = nil
        } else {
            thumb.layer?.contents = nil
            thumb.layer?.backgroundColor = DownloadsTrayMetrics.placeholder.cgColor
        }
        progress.colors = colors
        switch listed.state {
        case .downloading:
            if case .live(let l) = listed { progress.show(.running(l.fraction)) }
        case .paused:
            if case .live(let l) = listed { progress.show(.paused(l.fraction ?? 0)) }
        case .failed, .cancelled, .held, .blocked, .finished:
            progress.show(nil)
        }
        setButtons(DownloadAction.buttons(for: listed.state))
        refreshAge()
        refreshHover()
        needsLayout = true
    }

    private var alwaysShowsActions: Bool {
        listed.map { DownloadSafetyPolicy.alwaysShowsActions(for: $0.state) } ?? false
    }

    private var showsActionControls: Bool {
        hovering || alwaysShowsActions
    }

    /// "1.2 MB · 6 minutes ago"; progress and time left, "Paused", "Failed to Download" or
    /// "Cancelled" (DownloadRow).
    private func refreshAge() {
        guard let listed else { return }
        let s = DownloadRow.subtitle(listed.state, now: now, detail: showsActionControls ? .brief : .compact,
                                     size: entry.flatMap { DownloadHistory.shared.size(of: $0.path) })
        if age.stringValue != s { age.stringValue = s }
        age.textColor = listed.state.isWarning ? Design.dangerNS : colors.ink(.secondary)
        setAccessibilityLabel(listed.name + ", " + s)
    }

    private func setButtons(_ actions: [DownloadAction]) {
        let usePills = alwaysShowsActions
        guard actions != shownButtons || usePills != shownAsDecisionPills else {
            for b in buttons { b.colors = colors; b.tint = colors.ink(.secondary) }
            for b in decisionButtons { b.colors = colors }
            return
        }
        shownButtons = actions
        shownAsDecisionPills = usePills
        buttons.forEach { $0.removeFromSuperview() }
        buttons = []
        decisionButtons.forEach { $0.removeFromSuperview() }
        decisionButtons = []
        if usePills {
            decisionButtons = actions.map { action in
                let b = TrayDecisionButton(title: action.title, destructive: action == .discard, colors: colors) { [weak self] in
                    guard let self, let listed = self.listed else { return }
                    DownloadHistory.shared.perform(action, on: listed)
                }
                addSubview(b)
                return b
            }
        } else {
            buttons = actions.map { action in
                let b = SidebarGlyphButton(symbol: action.symbol, size: Design.Space.controlCompact, iconSize: Design.Icon.small, weight: .semibold,
                                           help: action.title, colors: colors) { [weak self] in
                    guard let self, let listed = self.listed else { return }
                    DownloadHistory.shared.perform(action, on: listed)
                }
                b.tint = colors.ink(.secondary)
                b.isHidden = !showsActionControls
                addSubview(b)
                return b
            }
        }
    }

    private func refreshHover() {
        let showPlate = hovering || alwaysShowsActions
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        plate.backgroundColor = (showPlate ? colors.plate(.hover) : .clear).cgColor
        CATransaction.commit()
        for b in buttons { b.isHidden = !showsActionControls }
        for b in decisionButtons { b.isHidden = false }
        refreshAge()
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let m = DownloadsTrayMetrics.self
        let t = m.thumbnail
        plate.frame = bounds.insetBy(dx: m.plateInset, dy: m.plateGap)
        thumb.frame = NSRect(x: m.plateInset + m.plateTextInset, y: (bounds.height - t) / 2, width: t, height: t)
        // Buttons sit at the plate's right; the text ends short of them, or of the plate's edge.
        var right = bounds.width - m.plateInset - m.plateTextInset
        let side = Design.Space.controlCompact
        var bx = bounds.width - m.plateInset - Design.Space.s
        if !decisionButtons.isEmpty {
            for b in decisionButtons.reversed() {
                let w = b.fittingWidth
                bx -= w
                b.frame = NSRect(x: bx, y: (bounds.height - side) / 2, width: w, height: side)
                bx -= Design.Space.xs
            }
            if let first = decisionButtons.first { right = first.frame.minX - Design.Space.s }
        } else {
            for b in buttons.reversed() {
                bx -= side
                b.frame = NSRect(x: bx, y: (bounds.height - side) / 2, width: side, height: side)
                bx -= Design.Space.xxs
            }
            if showsActionControls, let first = buttons.first { right = first.frame.minX - Design.Space.s }
        }
        // Lines of 17 + 15 a point into each other, centred on the thumbnail; with a bar they move up
        // to leave it room under them.
        let x = thumb.frame.maxX + m.textGap, w = max(0, right - x)
        let bar = !progress.isHidden
        let top = thumb.frame.minY + (t - 32) / 2 + 1 - (bar ? m.progressHeight : 0)
        name.frame = NSRect(x: x - SidebarText.inset, y: top, width: w + 2 * SidebarText.inset, height: 17)
        age.frame = NSRect(x: x - SidebarText.inset, y: top + 16, width: w + 2 * SidebarText.inset, height: 15)
        progress.frame = NSRect(x: x, y: top + 16 + 15 + Design.Space.xs, width: w, height: m.progressHeight)
    }

    // MARK: Menu and VoiceOver

    override func menu(for event: NSEvent) -> NSMenu? { listed.map(DownloadMenu.make) }

    override func accessibilityCustomActions() -> [NSAccessibilityCustomAction]? {
        guard let listed else { return nil }
        return DownloadAction.menu(for: listed.state, hasLink: listed.link != nil).joined().map { action in
            NSAccessibilityCustomAction(name: action.title) {
                DownloadHistory.shared.perform(action, on: listed)
                return true
            }
        }
    }

    // MARK: Click and drag

    override var mouseDownCanMoveWindow: Bool { false }

    override func mouseDown(with event: NSEvent) { downAt = event.locationInWindow }

    override func mouseDragged(with event: NSEvent) {
        guard let start = downAt, let entry else { return }
        let p = event.locationInWindow
        guard hypot(p.x - start.x, p.y - start.y) > 3 else { return }
        downAt = nil
        let item = NSDraggingItem(pasteboardWriter: URL(fileURLWithPath: entry.path) as NSURL)
        let image = DownloadHistory.shared.thumbnail(for: entry.path) ?? NSWorkspace.shared.icon(forFile: entry.path)
        item.setDraggingFrame(thumb.frame, contents: image)
        beginDraggingSession(with: [item], event: event, source: self)
    }

    override func mouseUp(with event: NSEvent) {
        defer { downAt = nil }
        guard downAt != nil, let entry, bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: entry.path))
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? [.copy, .generic] : .copy
    }
}

/// A download's row menu, in the tray and on Library ▸ Downloads: every action its state offers
/// (`DownloadAction.menu`), then Clear Downloads.
@MainActor
enum DownloadMenu {
    static func make(for listed: DownloadHistory.Listed) -> NSMenu {
        let menu = NSMenu()
        // Niche's own rows only: macOS adds its services ("Ask Siri") to a view's menu otherwise.
        menu.allowsContextMenuPlugIns = false
        fill(menu, for: listed)
        return menu
    }

    static func fill(_ menu: NSMenu, for listed: DownloadHistory.Listed) {
        for (i, group) in DownloadAction.menu(for: listed.state, hasLink: listed.link != nil).enumerated() {
            if i > 0 { menu.addItem(.separator()) }
            for action in group {
                MenuItems.add(menu, action.title) { DownloadHistory.shared.perform(action, on: listed) }
            }
        }
        menu.addItem(.separator())
        MenuItems.add(menu, "Clear Downloads", enabled: DownloadHistory.shared.canClear) { DownloadHistory.shared.clear() }
    }
}

/// The bar under a running download's two lines: the accent over a faint track, as far along as
/// the download is; a download with no size gets a short piece crossing the track (still, and
/// full, under Reduce motion); a paused one keeps its place in the ink's colour.
@MainActor
final class DownloadProgressBar: NSView {
    enum Shown: Equatable {
        case running(Double?)
        case paused(Double)
    }

    var colors = SidebarColors() { didSet { if colors != oldValue { paint() } } }
    private let fill = CALayer()
    private var shown: Shown?
    /// The track's width the crossing piece was last set off on.
    private var sweptWidth: CGFloat?
    private static let sweepKey = "sweep"

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
        fill.actions = ["backgroundColor": NSNull(), "bounds": NSNull(), "position": NSNull()]
        layer?.addSublayer(fill)
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(_ next: Shown?) {
        guard next != shown else { return }
        shown = next
        isHidden = next == nil
        paint()
        needsLayout = true
    }

    private func paint() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.backgroundColor = colors.ink(.primary).withAlphaComponent(DownloadsTrayMetrics.trackAlpha).cgColor
        if case .paused = shown { fill.backgroundColor = colors.ink(.secondary).cgColor } else { fill.backgroundColor = Design.accentNS.cgColor }
        CATransaction.commit()
    }

    override func layout() {
        super.layout()
        let h = bounds.height
        layer?.cornerRadius = Design.Radius.pill(h)
        fill.cornerRadius = Design.Radius.pill(h)
        var fraction: CGFloat = 0
        var sweeps = false
        switch shown {
        case .running(let f?): fraction = CGFloat(f)
        case .paused(let f): fraction = CGFloat(f)
        case .running(nil): sweeps = true
        case nil: break
        }
        guard sweeps else {
            fill.removeAnimation(forKey: Self.sweepKey)
            sweptWidth = nil
            // At least a dot, so a download that has just begun shows.
            fill.frame = NSRect(x: 0, y: 0, width: max(h, bounds.width * fraction), height: h)
            return
        }
        guard !Design.Motion.reduced else {
            fill.removeAnimation(forKey: Self.sweepKey)
            sweptWidth = nil
            fill.frame = bounds
            return
        }
        // Every progress report lays the row out again: the piece keeps crossing, it doesn't start over.
        guard sweptWidth != bounds.width || fill.animation(forKey: Self.sweepKey) == nil else { return }
        sweptWidth = bounds.width
        fill.removeAnimation(forKey: Self.sweepKey)
        let w = bounds.width * DownloadsTrayMetrics.sweepShare
        fill.frame = NSRect(x: 0, y: 0, width: w, height: h)
        let move = CABasicAnimation(keyPath: "position.x")
        move.fromValue = -w / 2
        move.toValue = bounds.width + w / 2
        move.duration = DownloadsTrayMetrics.sweep
        move.repeatCount = .infinity
        move.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        fill.add(move, forKey: Self.sweepKey)
    }
}


/// Labeled Keep / Delete pill shown on held download rows so decisions never depend on hover-only icons.
@MainActor
private final class TrayDecisionButton: NSView {
    private let action: () -> Void
    private let destructive: Bool
    var colors = SidebarColors() { didSet { refresh() } }
    private let label = NSTextField.sidebarLabel(size: Design.TextSize.caption.rawValue, weight: .semibold)
    private var hovering = false { didSet { if hovering != oldValue { refresh() } } }

    init(title: String, destructive: Bool, colors: SidebarColors, action: @escaping () -> Void) {
        self.destructive = destructive
        self.colors = colors
        self.action = action
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = Design.Radius.inset
        layer?.cornerCurve = .continuous
        label.stringValue = title
        addSubview(label)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(title)
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    var fittingWidth: CGFloat {
        ceil(label.intrinsicContentSize.width) + 2 * Design.Space.m
    }

    private func refresh() {
        let baseFill = destructive
            ? Design.dangerNS.withAlphaComponent(hovering ? Design.Fill.hover.rawValue : Design.Fill.subtle.rawValue)
            : colors.plate(hovering ? .selected : .hover)
        label.textColor = destructive ? Design.dangerNS : colors.ink(.primary)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.backgroundColor = baseFill.cgColor
        CATransaction.commit()
    }

    override func layout() {
        super.layout()
        let text = ceil(label.intrinsicContentSize.width), h = ceil(label.intrinsicContentSize.height)
        label.frame = NSRect(x: Design.Space.m - SidebarText.inset, y: (bounds.height - h) / 2, width: text + 2 * SidebarText.inset, height: h)
    }

    override var mouseDownCanMoveWindow: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { !isHiddenOrHasHiddenAncestor && frame.contains(point) ? self : nil }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas where t.owner === self { removeTrackingArea(t) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func viewDidHide() { hovering = false }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { action() }
    }

    override func accessibilityPerformPress() -> Bool {
        guard !isHiddenOrHasHiddenAncestor else { return false }
        action()
        return true
    }
}
