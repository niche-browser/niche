import Foundation

/// Every row of the Settings window, for its search field and the command bar: the row's title,
/// the pane it is on (`SettingsPane`'s raw value) and other words people look for it with.
public enum SettingsIndex {
    public struct Entry: Identifiable, Hashable, Sendable {
        /// The row's title exactly as the pane shows it: the window scrolls to the row by it.
        public let title: String
        public let pane: String
        public let words: String
        public var id: String { pane + "/" + title }
    }

    /// In the panes' order, which is also the order of equally good matches.
    public static let entries: [Entry] = [
        row("general", "Default browser", "make default links system"),
        row("general", "Keep Niche in the Dock", "add"),
        row("general", "Open Niche at login", "start startup launch boot"),
        row("general", "Search engine", "google duckduckgo bing brave kagi default"),
        row("general", "Show search suggestions", "autocomplete"),
        row("general", "Restore windows when Niche opens", "session startup reopen tabs"),
        row("general", "Warn before quitting", "confirm quit close"),
        row("general", "Keep Niche in the menu bar", "background quit running"),
        row("general", "Update Niche automatically", "version upgrade check for updates release"),

        row("appearance", "Tabs", "layout sidebar tabs on top horizontal vertical strip"),
        row("appearance", "Show the toolbar above the page", "address bar url hide"),
        row("appearance", "Show the bookmarks bar", "pinned favorites"),
        row("appearance", "Pages fill the window edge to edge", "border margin padding full bleed corners"),
        row("appearance", "Show the space’s name when there is only one", "header icon"),
        row("appearance", "App icon", "dock custom logo image"),
        row("appearance", "Sound effects", "mute audio feedback"),
        row("appearance", "Haptic feedback when reordering", "trackpad vibration"),

        row("tabs", "Add new tabs to the top", "order position"),
        row("tabs", "Show the New Tab button above tabs", "plus"),
        row("tabs", "Preview a folder’s tabs on hover", "peek card"),
        row("tabs", "Preview unread Gmail on its favorite", "mail email badge calendar"),
        row("tabs", "Picture in Picture when you leave a video", "pip youtube float"),
        row("tabs", "Share Favorites across a profile’s spaces", "pinned"),
        row("tabs", "Open links from other apps in a Little Window", "external popup mini"),
        row("tabs", "Archive Little Windows after", "close clean up"),
        row("tabs", "Open new tabs in the background", "links stay cmd click"),
        row("tabs", "Air Traffic Control", "routes rules which space links open in"),
        row("tabs", "Peek at links to other sites", "preview overlay"),
        row("tabs", "Archive unused tabs", "auto close clean up"),
        row("tabs", "Put idle tabs to sleep", "suspend discard unload memory ram battery"),
        row("tabs", "Sleep tabs when the Mac is low on memory", "suspend ram pressure"),

        row("shortcuts", "Shortcuts", "keyboard keys hotkeys bindings customize"),

        row("privacy", "Protection", "level relaxed balanced strict"),
        row("privacy", "Filtering", "shields basic optimal complete cosmetic"),
        row("privacy", "Ads", "ad blocker adblock ublock block youtube"),
        row("privacy", "Trackers", "tracking analytics block"),
        row("privacy", "Cookie notices", "consent banner gdpr popup"),
        row("privacy", "Pop-ups and nags", "newsletter annoyances notifications popups"),
        row("privacy", "Dangerous sites", "malware phishing security safe"),
        row("privacy", "Lists for your languages", "regional"),
        row("privacy", "Filter lists", "update credits easylist more optional"),
        row("privacy", "Block third-party cookies", "tracking"),
        row("privacy", "Remove tracking codes from links", "utm fbclid gclid parameters url clean"),
        row("privacy", "Tell websites not to sell or share my data", "gpc global privacy control do not track"),
        row("privacy", "Notice fingerprinting", "canvas identify"),
        row("privacy", "Always use secure connections", "https only http"),
        row("privacy", "Secure DNS", "doh cloudflare quad9 nextdns resolver"),
        row("privacy", "Browsing data", "clear delete history cookies cache"),
        row("privacy", "Privacy panel", "who a page talks to report companies"),

        row("profiles", "Profiles", "accounts work personal new logins"),
        row("profiles", "Downloads", "folder location save ask where"),
        row("profiles", "Website languages", "locale translate"),
        row("profiles", "Passwords", "logins autofill keychain passkeys"),
        row("profiles", "Payment methods", "cards credit autofill"),
        row("profiles", "Site permissions", "camera microphone location pop-ups popups"),
        row("profiles", "Notifications", "push alerts"),

        row("extensions", "Extensions", "add-ons plugins chrome web store unpacked installed"),

        row("max", "Tidy Tabs", "apple intelligence ai sort group"),
        row("max", "Tidy Tab Titles", "apple intelligence ai rename"),
        row("max", "Tidy Downloads", "apple intelligence ai rename files"),

        row("advanced", "Chrome engine for pages", "webkit extensions devtools"),
        row("advanced", "Let websites read your theme colors", "css"),
        row("advanced", "Drag the window from the top of pages", "move"),
        row("advanced", "Boosts on websites you visit", "custom css styles"),
        row("advanced", "Import", "arc chrome safari dia firefox bookmarks passwords migrate"),
        row("advanced", "Export", "bookmarks html backup"),
        row("advanced", "Performance", "cpu memory freezes slow diagnostics"),
        row("advanced", "Data folder", "files logs finder location"),
        row("advanced", "Browser engine", "chromium version"),
    ]

    /// The rows every typed word matches the start of a word of, best first: in the title before
    /// in the other words, and a title that starts with what was typed before either.
    /// `titlesOnly` leaves the other words out: for the command bar, where "google" is a site and
    /// not the search engine setting.
    public static func search(_ typed: String, titlesOnly: Bool = false, limit: Int = .max) -> [Entry] {
        let words = split(typed)
        guard !words.isEmpty else { return [] }
        var found: [(entry: Entry, rank: Int)] = []
        for e in entries {
            let title = split(e.title), all = title + split(e.words)
            guard words.allSatisfy({ w in all.contains { $0.hasPrefix(w) } }) else { continue }
            let inTitle = words.allSatisfy { w in title.contains { $0.hasPrefix(w) } }
            guard inTitle || !titlesOnly else { continue }
            found.append((e, inTitle ? (title[0].hasPrefix(words[0]) ? 0 : 1) : 2))
        }
        // The sort is by rank only, and stable by the table's order.
        return found.enumerated()
            .sorted { ($0.element.rank, $0.offset) < ($1.element.rank, $1.offset) }
            .prefix(limit).map(\.element.entry)
    }

    private static func split(_ s: String) -> [String] {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    private static func row(_ pane: String, _ title: String, _ words: String) -> Entry {
        Entry(title: title, pane: pane, words: words)
    }
}
