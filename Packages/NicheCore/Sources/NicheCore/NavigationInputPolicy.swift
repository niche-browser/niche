import CoreGraphics
import Foundation

/// Decisions for Niche's local key fallback monitor and unhandled-key routing so web pages,
/// embedded text inputs, sidebar rename fields, and disabled menu actions behave consistently.
public enum KeyFallbackPolicy {
    /// Whether the local `.keyDown` fallback monitor should intercept a shortcut before the key
    /// reaches AppKit's responder chain.
    ///
    /// Embedded Chromium (`RenderWidgetHostViewCocoa` / `WebContentsViewCocoa`), WebKit pages, and
    /// `NSText` fields must receive non-reserved keys first; disabled menu actions must never fire.
    public static func shouldIntercept(isPageFirstResponder: Bool, isTextResponder: Bool, menuItemEnabled: Bool) -> Bool {
        !isPageFirstResponder && !isTextResponder && menuItemEnabled
    }

    /// Whether an action returned unhandled by Chromium (`OnKeyEvent`) may execute while an editable
    /// input in the page has focus (`textInputType != 0`).
    /// `⌘←` / `⌘→` (`goBack` / `goForward`) move the cursor to line start/end in text inputs and
    /// must not navigate the page away.
    public static func shouldRunUnhandled(actionID: String, isEditableInPage: Bool) -> Bool {
        if isEditableInPage && (actionID == "goBack" || actionID == "goForward") { return false }
        return true
    }

    /// Whether `⌘Z` should undo a closed tab or Tidy Tabs instead of undoing inside the focused
    /// control or web page.
    public static func shouldUndoClosedTab(isTextResponder: Bool, isEditableInPage: Bool,
                                           isWebKitPage: Bool, isChromiumPage: Bool,
                                           fromFallbackMonitor: Bool) -> Bool {
        if isTextResponder || isEditableInPage || isWebKitPage { return false }
        if fromFallbackMonitor && isChromiumPage { return false }
        return true
    }
}

/// Pure state machine for two-finger horizontal trackpad swipe Back/Forward over Chromium pages.
public struct PageSwipeNavigation: Sendable {
    public enum Axis: Equatable, Sendable { case idle, undecided, vertical, horizontal }
    public enum Direction: Equatable, Sendable { case back, forward }
    public enum Step: Equatable, Sendable { case passThrough, tracking(progress: CGFloat, direction: Direction) }
    public enum Outcome: Equatable, Sendable { case none, goBack, goForward }

    /// Horizontal travel in points required before a swipe locks or triggers navigation.
    public static let lockThreshold: CGFloat = 10
    public static let threshold: CGFloat = 64

    public private(set) var axis: Axis = .idle
    public private(set) var accumulatedX: CGFloat = 0
    public private(set) var accumulatedY: CGFloat = 0
    public private(set) var direction: Direction?

    public init() {}

    public mutating func begin() {
        axis = .undecided
        accumulatedX = 0
        accumulatedY = 0
        direction = nil
    }

    public mutating func reset() {
        axis = .idle
        accumulatedX = 0
        accumulatedY = 0
        direction = nil
    }

    /// Feeds one precise trackpad scroll event. `inverted` is `NSEvent.isDirectionInvertedFromDevice`
    /// (natural scrolling). When natural scrolling is on, a physical swipe right yields `dx > 0`
    /// (Go Back); when natural scrolling is off, a physical swipe right yields `dx < 0`, so we
    /// normalize to physical swipe direction (`physicalDX > 0` means swipe right -> Back).
    public mutating func change(dx: CGFloat, dy: CGFloat, inverted: Bool,
                                canGoBack: Bool, canGoForward: Bool) -> Step {
        let physicalDX = inverted ? dx : -dx
        switch axis {
        case .idle, .vertical:
            return .passThrough
        case .undecided:
            accumulatedX += physicalDX
            accumulatedY += dy
            guard max(abs(accumulatedX), abs(accumulatedY)) >= Self.lockThreshold else { return .passThrough }
            guard abs(accumulatedX) > abs(accumulatedY) * 1.5 else {
                axis = .vertical
                return .passThrough
            }
            let dir: Direction = accumulatedX > 0 ? .back : .forward
            let allowed = dir == .back ? canGoBack : canGoForward
            guard allowed else {
                axis = .vertical
                return .passThrough
            }
            axis = .horizontal
            direction = dir
            return .tracking(progress: min(1, abs(accumulatedX) / Self.threshold), direction: dir)
        case .horizontal:
            accumulatedX += physicalDX
            guard let dir = direction else { return .passThrough }
            let signed = dir == .back ? accumulatedX : -accumulatedX
            let progress = max(0, min(1, signed / Self.threshold))
            return .tracking(progress: progress, direction: dir)
        }
    }

    public mutating func end() -> Outcome {
        defer { reset() }
        guard axis == .horizontal, let dir = direction else { return .none }
        let signed = dir == .back ? accumulatedX : -accumulatedX
        guard signed >= Self.threshold else { return .none }
        return dir == .back ? .goBack : .goForward
    }
}

/// Filtering rules for browser URL/title callbacks and SPA history recording.
public enum NavigationURLFilter {
    /// Internal error pages and data-URI error documents must not overwrite the tab's real URL.
    public static func shouldPersistChangedURL(_ url: String) -> Bool {
        guard !url.isEmpty else { return false }
        if url.hasPrefix("data:text/html;base64,") || url.hasPrefix("chrome-error://") { return false }
        return true
    }

    /// Avoids flashing a tab's title to empty during in-flight navigation transitions.
    public static func shouldApplyTitle(_ newTitle: String, replacing existingTitle: String) -> Bool {
        !newTitle.isEmpty || existingTitle.isEmpty
    }

    /// Single-page apps update the address via `history.pushState` without a full `didFinishLoadingURL`;
    /// record those visits in History once the document has committed.
    public static func shouldRecordSPAVisit(previousURL: String, newURL: String,
                                            hasCommittedLoad: Bool, isIncognito: Bool) -> Bool {
        guard hasCommittedLoad, !isIncognito, previousURL != newURL else { return false }
        return newURL.hasPrefix("http://") || newURL.hasPrefix("https://")
    }
}

/// Hardware mouse side buttons (3 = Back, 4 = Forward) outside the sidebar.
public enum MouseNavigationButton {
    public enum Action: Equatable, Sendable { case goBack, goForward }

    public static func action(for buttonNumber: Int) -> Action? {
        switch buttonNumber {
        case 3: .goBack
        case 4: .goForward
        default: nil
        }
    }
}
