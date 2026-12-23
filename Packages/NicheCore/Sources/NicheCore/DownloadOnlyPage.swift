/// A tab or Little Window opened for a link that turned out to be a file. Chromium starts the
/// download and never shows a page, so what is left is an empty, black tab in front of the page the
/// link was on. It goes, as in Chrome, and the download carries on without it.
public enum DownloadOnlyPage {
    /// - Parameters:
    ///   - hadPage: it has shown a page since it opened; a download from there leaves the page be.
    ///   - isKept: a pinned tab, a favorite or a pane of a split: the user's, whatever it holds.
    public static func closes(hadPage: Bool, isKept: Bool) -> Bool { !hadPage && !isKept }
}
