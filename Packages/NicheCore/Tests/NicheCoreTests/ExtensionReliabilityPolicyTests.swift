import CoreGraphics
import Foundation
import Testing
@testable import NicheCore

@Suite("ExtensionReliabilityPolicy")
struct ExtensionReliabilityPolicyTests {
    @Test("SPA extension popup URLs with hash fragments match manifest popupPath")
    func popupURLMatchesFragmentsAndQuery() {
        #expect(ExtensionPopupURLMatcher.matches(
            urlString: "chrome-extension://nngceckbapebfimnlniiiahkandclblb/popup/index.html#/vault",
            popupPath: "popup/index.html"
        ))
        #expect(ExtensionPopupURLMatcher.matches(
            urlString: "chrome-extension://aeblfdkhhhdcdjpifhhbdiojplfjncoa/popup.html?tab=1#home",
            popupPath: "/popup.html"
        ))
        #expect(!ExtensionPopupURLMatcher.matches(
            urlString: "chrome-extension://aeblfdkhhhdcdjpifhhbdiojplfjncoa/options.html",
            popupPath: "popup.html"
        ))
        #expect(!ExtensionPopupURLMatcher.matches(
            urlString: "https://example.com/popup.html",
            popupPath: "popup.html"
        ))
    }

    @Test("Fallback popup anchor is clamped inside owner window frame")
    func anchorClampedInsideOwnerFrame() {
        let frame = CGRect(x: 100, y: 200, width: 1200, height: 800)
        // Click near the right edge + 17 pt overshoot would land at 1312, outside frame.maxX (1300).
        let clamped = ExtensionAnchorClamping.clamp(CGPoint(x: 1312, y: 950), to: frame)
        #expect(clamped.x <= frame.maxX && clamped.x >= frame.minX)
        #expect(clamped.y <= frame.maxY && clamped.y >= frame.minY)
        // Inside point stays untouched.
        let inside = CGPoint(x: 600, y: 900)
        #expect(ExtensionAnchorClamping.clamp(inside, to: frame) == inside)
    }

    @Test("Pinned extension IDs are preserved on empty or incomplete profile reads")
    func pinRetentionPreventsTransientWipe() {
        let pins = ["ext-a", "ext-b"]
        #expect(ExtensionPinRetention.prune(pinned: pins, installedIDs: [], readSucceeded: false) == pins)
        #expect(ExtensionPinRetention.prune(pinned: pins, installedIDs: [], readSucceeded: true) == [])
        #expect(ExtensionPinRetention.prune(pinned: pins, installedIDs: ["ext-a"], readSucceeded: true) == ["ext-a"])
    }

    @Test("Floating sidebar and sibling child windows share focus with main window")
    func windowGroupSharesFocus() {
        let main = 1, page = 2, floatingSidebar = 3, otherWindow = 4
        // Clicking toolbar in main window while page child window is key
        #expect(WindowFocusGroup.sharesFocus(windowID: main, parentID: nil, keyWindowID: page, keyParentID: main))
        // Clicking floating sidebar while main window is key
        #expect(WindowFocusGroup.sharesFocus(windowID: floatingSidebar, parentID: main, keyWindowID: main, keyParentID: nil))
        // Clicking floating sidebar while page child window (sibling under main) is key
        #expect(WindowFocusGroup.sharesFocus(windowID: floatingSidebar, parentID: main, keyWindowID: page, keyParentID: main))
        // Clicking an unrelated browser window does NOT share focus
        #expect(!WindowFocusGroup.sharesFocus(windowID: main, parentID: nil, keyWindowID: otherWindow, keyParentID: nil))
        #expect(!WindowFocusGroup.sharesFocus(windowID: floatingSidebar, parentID: main, keyWindowID: otherWindow, keyParentID: nil))
    }
}
