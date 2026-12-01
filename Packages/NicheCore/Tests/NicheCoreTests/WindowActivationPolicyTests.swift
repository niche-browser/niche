import NicheCore
import Testing

/// Decisions that stop background browser activity, hover panels, and updates from stealing focus
/// over other macOS applications.
struct WindowActivationPolicyTests {
    @Test
    func backgroundPageActivationNeverStealsFocusOverOtherApps() {
        #expect(!WindowActivationPolicy.shouldActivateApp(appActive: false, byPage: true, backgroundTest: false))
        #expect(!WindowActivationPolicy.shouldRaiseWindow(appActive: false, byPage: true, backgroundTest: false))
        #expect(!WindowActivationPolicy.shouldRaiseWindow(appActive: false, byPage: false, backgroundTest: false))
    }

    @Test
    func activeAppMayRaiseWindowForTabActivationUnlessBackgroundTest() {
        #expect(WindowActivationPolicy.shouldRaiseWindow(appActive: true, byPage: true, backgroundTest: false))
        #expect(WindowActivationPolicy.shouldRaiseWindow(appActive: true, byPage: false, backgroundTest: false))
        #expect(!WindowActivationPolicy.shouldRaiseWindow(appActive: true, byPage: true, backgroundTest: true))
    }

    @Test
    func hiddenTabFocusDoesNotActivateInactiveApp() {
        #expect(!WindowActivationPolicy.shouldRaiseForHiddenFocus(appActive: false, backgroundTest: false))
        #expect(!WindowActivationPolicy.shouldRaiseForHiddenFocus(appActive: true, backgroundTest: true))
        #expect(WindowActivationPolicy.shouldRaiseForHiddenFocus(appActive: true, backgroundTest: false))
    }

    @Test
    func hoverOverlaysOnlyAppearWhileAppIsActiveAndWindowVisible() {
        #expect(!WindowActivationPolicy.shouldPresentHoverOverlay(appActive: false, hostWindowVisible: true))
        #expect(!WindowActivationPolicy.shouldPresentHoverOverlay(appActive: true, hostWindowVisible: false))
        #expect(WindowActivationPolicy.shouldPresentHoverOverlay(appActive: true, hostWindowVisible: true))
    }

    @Test
    func commandBarOnlyReclaimsFocusWhileAppIsStillActive() {
        #expect(!WindowActivationPolicy.shouldReclaimCommandBarFocus(appActive: false, isOpen: true, elapsed: 0.1))
        #expect(!WindowActivationPolicy.shouldReclaimCommandBarFocus(appActive: true, isOpen: false, elapsed: 0.1))
        #expect(!WindowActivationPolicy.shouldReclaimCommandBarFocus(appActive: true, isOpen: true, elapsed: 0.6))
        #expect(WindowActivationPolicy.shouldReclaimCommandBarFocus(appActive: true, isOpen: true, elapsed: 0.25))
    }

    @Test
    func backgroundHiddenFetchesDeferWhileAppIsInactive() {
        #expect(!WindowActivationPolicy.shouldRunBackgroundHiddenFetch(appActive: false, backgroundTest: false))
        #expect(!WindowActivationPolicy.shouldRunBackgroundHiddenFetch(appActive: true, backgroundTest: true))
        #expect(WindowActivationPolicy.shouldRunBackgroundHiddenFetch(appActive: true, backgroundTest: false))
    }

    @Test
    func launchActivationLeavesFrontAppAloneAfterAutoUpdateOrBackgroundTest() {
        #expect(!WindowActivationPolicy.shouldActivateOnLaunch(backgroundTest: true, launchedByAutoUpdate: false))
        #expect(!WindowActivationPolicy.shouldActivateOnLaunch(backgroundTest: false, launchedByAutoUpdate: true))
        #expect(WindowActivationPolicy.shouldActivateOnLaunch(backgroundTest: false, launchedByAutoUpdate: false))
    }
}
