import Foundation

/// Decisions that prevent background browser activity, hover panels, and silent updates from
/// raising Niche's windows or activating the app over other macOS applications.
public enum WindowActivationPolicy {
    /// Grace period after opening the command bar during which Niche reclaims key focus if a
    /// freshly embedded page view steals it on the same run-loop turn.
    public static let commandBarFocusGrace: TimeInterval = 0.6

    /// Whether a Chromium `Niche.activate` request (from an extension's `tabs.update` or a page's
    /// `window.focus()` / JS dialog) may activate the app over other applications.
    /// Background tabs must never jump Niche in front of whatever app the user is working in.
    public static func shouldActivateApp(appActive: Bool, byPage: Bool, backgroundTest: Bool) -> Bool {
        false
    }

    /// Whether a `Niche.activate` request may bring the target Niche window to the front.
    /// Only allowed while Niche is already the active app and not running as a background test.
    public static func shouldRaiseWindow(appActive: Bool, byPage: Bool, backgroundTest: Bool) -> Bool {
        appActive && !backgroundTest
    }

    /// Whether a hidden tab reporting `OnGotFocus` (for example during a Picture-in-Picture
    /// transition) may select its tab and raise its window.
    public static func shouldRaiseForHiddenFocus(appActive: Bool, backgroundTest: Bool) -> Bool {
        appActive && !backgroundTest
    }

    /// Whether hover-driven floating overlays (folder previews, tooltips, meeting reminders) may
    /// present above the host window.
    public static func shouldPresentHoverOverlay(appActive: Bool, hostWindowVisible: Bool) -> Bool {
        appActive && hostWindowVisible
    }

    /// Whether a command bar that just resigned key should immediately reclaim key status.
    /// When the user switched to another app (`!appActive`), let the command bar close instead of
    /// pulling focus back.
    public static func shouldReclaimCommandBarFocus(appActive: Bool, isOpen: Bool, elapsed: TimeInterval) -> Bool {
        appActive && isOpen && elapsed < commandBarFocusGrace
    }

    /// Whether background hidden-page fetches (such as LiveCalendarClient's periodic Google
    /// Calendar scrape) should spawn a Chromium browser right now rather than deferring until
    /// Niche becomes active again.
    public static func shouldRunBackgroundHiddenFetch(appActive: Bool, backgroundTest: Bool) -> Bool {
        appActive && !backgroundTest
    }

    /// Whether Niche should activate itself on launch. Background tests and silent Sparkle
    /// auto-update relaunches leave the user's frontmost application undisturbed.
    public static func shouldActivateOnLaunch(backgroundTest: Bool, launchedByAutoUpdate: Bool) -> Bool {
        !backgroundTest && !launchedByAutoUpdate
    }
}
