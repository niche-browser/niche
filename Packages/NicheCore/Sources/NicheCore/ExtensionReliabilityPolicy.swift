import CoreGraphics
import Foundation

/// Pure matching rules for Chrome extension popup target URLs, including SPA hash routes
/// (for example `chrome-extension://<id>/popup/index.html#/vault`).
public enum ExtensionPopupURLMatcher {
    public static func matches(urlString: String, popupPath: String) -> Bool {
        guard let url = URL(string: urlString), url.scheme == "chrome-extension" else { return false }
        let normalizedPopup = "/" + popupPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return url.path == normalizedPopup
    }
}

/// Ensures fallback popup anchors computed from pointer positions stay inside the owner window
/// frame so `ExtensionPopupCandidate.window(owner.frame, holds: anchor)` never rejects them.
public enum ExtensionAnchorClamping {
    public static func clamp(_ point: CGPoint, to ownerFrame: CGRect, inset: CGFloat = 1) -> CGPoint {
        guard ownerFrame.width > inset * 2, ownerFrame.height > inset * 2 else { return point }
        return CGPoint(
            x: min(max(point.x, ownerFrame.minX + inset), ownerFrame.maxX - inset),
            y: min(max(point.y, ownerFrame.minY + inset), ownerFrame.maxY - inset)
        )
    }
}

/// Preserves pinned extension IDs across transient reload failures when Chrome's profile
/// Preferences could not be read cleanly.
public enum ExtensionPinRetention {
    public static func prune(pinned: [String], installedIDs: Set<String>, readSucceeded: Bool) -> [String] {
        guard readSucceeded else { return pinned }
        return pinned.filter { installedIDs.contains($0) }
    }
}

/// Determines whether a clicked window belongs to the same focus group as the current key window
/// (the window itself, its child, its parent, or a sibling child panel such as the floating sidebar).
public enum WindowFocusGroup {
    public static func sharesFocus(windowID: Int, parentID: Int?, keyWindowID: Int, keyParentID: Int?) -> Bool {
        if keyWindowID == windowID { return true }
        if keyParentID == windowID { return true }
        if parentID == keyWindowID { return true }
        if let parentID, let keyParentID, parentID == keyParentID { return true }
        return false
    }
}
