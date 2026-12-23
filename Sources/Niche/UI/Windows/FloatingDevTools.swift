import AppKit
import NicheCEF

/// DevTools in a window of its own: a tab's after "Undock into separate window", and always a
/// Little Window's, which has no room to dock them.
@MainActor
enum FloatingDevTools {
    /// The part of the window under it that DevTools take, and at most.
    private static let share: CGFloat = 0.8, largest = NSSize(width: 1100, height: 760)
    private static let offset = NSSize(width: 40, height: 20)

    private static let windows = NSHashTable<NSWindow>.weakObjects()

    /// `w` is DevTools in a window of its own, not docked again since.
    static func isWindow(_ w: NSWindow?) -> Bool { w.map { windows.contains($0) && $0.styleMask.contains(.titled) } ?? false }

    /// CEF makes the frontend's window frameless and tiny. A normal titled one, like Chrome's undocked
    /// "DevTools - <url>": the frontend draws under a real title bar.
    static func float(_ w: NSWindow, for browser: NicheBrowser?, over frame: NSRect) {
        windows.add(w)
        w.styleMask.remove(.fullSizeContentView)
        w.styleMask.insert([.titled, .closable, .miniaturizable, .resizable])
        ChromiumWindowCorners.setSquare(false, for: w)
        ChromiumChildHover.setDocked(false, for: w)
        w.titlebarAppearsTransparent = false
        w.titleVisibility = .visible
        if let url = browser?.currentURL, !url.isEmpty {
            w.title = "DevTools - " + url.replacingOccurrences(of: "^[a-z]+://", with: "", options: .regularExpression)
        }
        for type in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] { w.standardWindowButton(type)?.isHidden = false }
        w.hasShadow = true
        w.isMovable = true
        w.isOpaque = true
        w.backgroundColor = .windowBackgroundColor
        if let cv = w.contentView {
            cv.layer?.cornerRadius = .zero
            cv.layer?.masksToBounds = false
        }
        let size = NSSize(width: min(largest.width, frame.width * share), height: min(largest.height, frame.height * share))
        w.setFrame(NSRect(x: frame.midX - size.width / 2 + offset.width, y: frame.midY - size.height / 2 - offset.height,
                          width: size.width, height: size.height), display: true)
        // It kept the offset of the tiny window it was made in.
        if let cv = w.contentView, let frameView = cv.superview, cv.frame != frameView.bounds { cv.frame = frameView.bounds }
        setTitleBarInset(w, for: browser)
    }

    /// CEF's frame view keeps a frameless window's content view at full window size, so the title bar
    /// covers the top of the frontend; the frontend's layout moves down by its height (nil: docked, 0).
    static func setTitleBarInset(_ w: NSWindow?, for browser: NicheBrowser?) {
        let inset = w.map { max(0, $0.frame.height - $0.contentLayoutRect.height) } ?? 0
        let css = inset > 0 ? "body{margin-top:\(Int(inset))px!important;height:calc(100% - \(Int(inset))px)!important}" : ""
        browser?.executeJavaScript("(function(){var s=document.getElementById('niche-titlebar-inset');"
            + "if(!s){s=document.createElement('style');s.id='niche-titlebar-inset';document.head.appendChild(s);}"
            + "s.textContent='\(css)';})();", inDevTools: true)
    }
}
