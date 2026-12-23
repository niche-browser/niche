import Foundation
import Testing
@testable import NicheCore

struct SettingsIndexTests {
    private func titles(_ typed: String) -> [String] { SettingsIndex.search(typed).map(\.title) }

    @Test func aRowIsFoundByItsTitleOrByWhatPeopleCallIt() {
        #expect(titles("secure dns").first == "Secure DNS")
        #expect(titles("doh") == ["Secure DNS"])
        #expect(titles("adblock").first == "Ads")
        #expect(titles("pip") == ["Picture in Picture when you leave a video"])
        #expect(titles("ram").contains("Put idle tabs to sleep"))
        #expect(titles("fermé").isEmpty)
    }

    @Test func everyTypedWordHasToMatch() {
        #expect(titles("clear history") == ["Browsing data"])
        #expect(titles("clear zebra").isEmpty)
        #expect(titles("   ").isEmpty)
    }

    @Test func aTitleThatStartsWithItComesFirst() {
        let found = titles("tab")
        #expect(found.first == "Tabs")
        #expect(found.firstIndex(of: "Add new tabs to the top")! < found.firstIndex(of: "Restore windows when Niche opens")!)
        #expect(SettingsIndex.search("tab", limit: 2).count == 2)
    }

    @Test func theCommandBarFindsRowsByTitleOnly() {
        #expect(titles("google") == ["Search engine"])
        #expect(SettingsIndex.search("google", titlesOnly: true).isEmpty)
        #expect(SettingsIndex.search("dns", titlesOnly: true).map(\.title) == ["Secure DNS"])
    }

    @Test func noRowIsListedTwice() {
        #expect(Set(SettingsIndex.entries.map(\.id)).count == SettingsIndex.entries.count)
    }

    /// The window scrolls to a row by its title, so a title reworded in a pane is reworded here.
    @Test func everyTitleIsOnItsPane() throws {
        let root = URL(fileURLWithPath: #filePath).pathComponents.dropLast(5).joined(separator: "/").dropFirst()
        let folder = URL(fileURLWithPath: String(root)).appendingPathComponent("Sources/Niche/UI/Settings")
        let files = ["general": ["GeneralPane"], "appearance": ["AppearancePane", "AppIconPicker"], "tabs": ["TabsPane"],
                     "shortcuts": ["SettingsWindowController"], "privacy": ["PrivacyPane"], "profiles": ["ProfilesPane"],
                     "extensions": ["SettingsWindowController"], "max": ["MaxPane"], "advanced": ["AdvancedPane"]]
        // Shields' switches are named here in NicheCore, not in the pane.
        let shields = Set(ShieldsGroup.allCases.map(\.title))
        for entry in SettingsIndex.entries where !(entry.pane == "privacy" && shields.contains(entry.title)) {
            let source = try #require(files[entry.pane]).map {
                try String(contentsOf: folder.appendingPathComponent($0 + ".swift"), encoding: .utf8)
            }.joined()
            #expect(source.contains("\"\(entry.title)\""), "\(entry.title) isn’t on \(entry.pane)")
        }
    }
}
