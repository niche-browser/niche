import CoreGraphics
import NicheCore
import Testing

/// Pure decisions for keyboard fallback routing, two-finger page swipe Back/Forward,
/// URL/title/SPA history filtering, and split-toolbar state.
struct NavigationInputPolicyTests {
    @Test
    func keyFallbackYieldsToPagesTextFieldsAndDisabledMenuItems() {
        #expect(!KeyFallbackPolicy.shouldIntercept(isPageFirstResponder: true, isTextResponder: false, menuItemEnabled: true))
        #expect(!KeyFallbackPolicy.shouldIntercept(isPageFirstResponder: false, isTextResponder: true, menuItemEnabled: true))
        #expect(!KeyFallbackPolicy.shouldIntercept(isPageFirstResponder: false, isTextResponder: false, menuItemEnabled: false))
        #expect(KeyFallbackPolicy.shouldIntercept(isPageFirstResponder: false, isTextResponder: false, menuItemEnabled: true))
    }

    @Test
    func unhandledBackForwardNeverFiresInsideEditableInputs() {
        #expect(!KeyFallbackPolicy.shouldRunUnhandled(actionID: "goBack", isEditableInPage: true))
        #expect(!KeyFallbackPolicy.shouldRunUnhandled(actionID: "goForward", isEditableInPage: true))
        #expect(KeyFallbackPolicy.shouldRunUnhandled(actionID: "goBack", isEditableInPage: false))
        #expect(KeyFallbackPolicy.shouldRunUnhandled(actionID: "reload", isEditableInPage: true))
    }

    @Test
    func undoClosedTabRespectsPagesAndTextFields() {
        // Fallback monitor never steals Cmd+Z from embedded Chromium, WebKit, or NSText.
        #expect(!KeyFallbackPolicy.shouldUndoClosedTab(isTextResponder: false, isEditableInPage: false, isWebKitPage: true, isChromiumPage: false, fromFallbackMonitor: true))
        #expect(!KeyFallbackPolicy.shouldUndoClosedTab(isTextResponder: false, isEditableInPage: false, isWebKitPage: false, isChromiumPage: true, fromFallbackMonitor: true))
        #expect(!KeyFallbackPolicy.shouldUndoClosedTab(isTextResponder: true, isEditableInPage: false, isWebKitPage: false, isChromiumPage: false, fromFallbackMonitor: true))
        #expect(KeyFallbackPolicy.shouldUndoClosedTab(isTextResponder: false, isEditableInPage: false, isWebKitPage: false, isChromiumPage: false, fromFallbackMonitor: true))
        // After Chromium passes unhandled Cmd+Z back, still skip editable elements.
        #expect(!KeyFallbackPolicy.shouldUndoClosedTab(isTextResponder: false, isEditableInPage: true, isWebKitPage: false, isChromiumPage: true, fromFallbackMonitor: false))
        #expect(KeyFallbackPolicy.shouldUndoClosedTab(isTextResponder: false, isEditableInPage: false, isWebKitPage: false, isChromiumPage: true, fromFallbackMonitor: false))
    }

    @Test
    func twoFingerPageSwipeNavigatesBackAndForwardAndResetsOnEnd() {
        var swipe = PageSwipeNavigation()
        swipe.begin()
        #expect(swipe.change(dx: 30, dy: 2, inverted: true, canGoBack: true, canGoForward: false) == .tracking(progress: 30 / PageSwipeNavigation.threshold, direction: .back))
        #expect(swipe.change(dx: 40, dy: 1, inverted: true, canGoBack: true, canGoForward: false) == .tracking(progress: 1, direction: .back))
        #expect(swipe.end() == .goBack)
        #expect(swipe.axis == .idle)

        // Swiping left navigates forward when history allows.
        swipe.begin()
        _ = swipe.change(dx: -80, dy: 0, inverted: true, canGoBack: false, canGoForward: true)
        #expect(swipe.end() == .goForward)
        #expect(swipe.axis == .idle)

        // Swiping in a direction with no history does not capture scroll.
        swipe.begin()
        #expect(swipe.change(dx: 80, dy: 0, inverted: true, canGoBack: false, canGoForward: false) == .passThrough)
        #expect(swipe.end() == .none)
    }

    @Test
    func verticalScrollNeverTriggersPageSwipe() {
        var swipe = PageSwipeNavigation()
        swipe.begin()
        #expect(swipe.change(dx: 4, dy: 25, inverted: true, canGoBack: true, canGoForward: true) == .passThrough)
        #expect(swipe.change(dx: 100, dy: 0, inverted: true, canGoBack: true, canGoForward: true) == .passThrough)
        #expect(swipe.end() == .none)
    }

    @Test
    func nonNaturalScrollingInvertsGestureSignConsistently() {
        var swipe = PageSwipeNavigation()
        swipe.begin()
        // With natural scrolling off (inverted: false), physical two-finger swipe right produces negative dx.
        _ = swipe.change(dx: -80, dy: 0, inverted: false, canGoBack: true, canGoForward: false)
        #expect(swipe.end() == .goBack)
    }

    @Test
    func urlFilterSkipsErrorPagesAndPreservesTitlesAndRecordsSPAs() {
        #expect(!NavigationURLFilter.shouldPersistChangedURL("chrome-error://chromewebdata/"))
        #expect(!NavigationURLFilter.shouldPersistChangedURL("data:text/html;base64,PGh0bWw+"))
        #expect(!NavigationURLFilter.shouldPersistChangedURL(""))
        #expect(NavigationURLFilter.shouldPersistChangedURL("https://example.com/app"))

        #expect(!NavigationURLFilter.shouldApplyTitle("", replacing: "GitHub"))
        #expect(NavigationURLFilter.shouldApplyTitle("Issues", replacing: "GitHub"))
        #expect(NavigationURLFilter.shouldApplyTitle("GitHub", replacing: ""))

        #expect(NavigationURLFilter.shouldRecordSPAVisit(previousURL: "https://example.com/a", newURL: "https://example.com/b", hasCommittedLoad: true, isIncognito: false))
        #expect(!NavigationURLFilter.shouldRecordSPAVisit(previousURL: "https://example.com/a", newURL: "https://example.com/a", hasCommittedLoad: true, isIncognito: false))
        #expect(!NavigationURLFilter.shouldRecordSPAVisit(previousURL: "https://example.com/a", newURL: "https://example.com/b", hasCommittedLoad: false, isIncognito: false))
        #expect(!NavigationURLFilter.shouldRecordSPAVisit(previousURL: "https://example.com/a", newURL: "https://example.com/b", hasCommittedLoad: true, isIncognito: true))
    }

    @Test
    func mouseBackForwardButtonsMapCleanly() {
        #expect(MouseNavigationButton.action(for: 3) == .goBack)
        #expect(MouseNavigationButton.action(for: 4) == .goForward)
        #expect(MouseNavigationButton.action(for: 2) == nil)
    }
}
