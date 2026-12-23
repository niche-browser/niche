import SwiftUI

/// How tabs, spaces, links and peeks behave, and what happens to tabs left alone.
struct TabsPane: View {
    @Environment(SidebarStore.self) private var store

    var body: some View {
        @Bindable var store = store
        let littleWindowKey = KeyBindingRegistry.shared.action("newLittleWindow")?.primary?.display ?? "⌥⌘N"
        SettingsCardPane {
            SettingsSection(title: "Tabs") {
                SettingsToggleRow(title: "Add new tabs to the top", isOn: $store.settings.newTabsAtTop)
                SettingsCardDivider()
                SettingsToggleRow(title: "Show the New Tab button above tabs", isOn: $store.settings.newTabButtonAtTop)
                SettingsCardDivider()
                SettingsToggleRow(title: "Preview a folder’s tabs on hover", isOn: $store.settings.folderPreviews)
                SettingsCardDivider()
                SettingsToggleRow(title: "Preview unread Gmail on its favorite", isOn: $store.settings.favoritePreviews)
                SettingsCardDivider()
                SettingsToggleRow(title: "Picture in Picture when you leave a video", isOn: $store.settings.autoPictureInPicture)
            }
            SettingsSection(title: "Spaces") {
                // #154: one set of Favorites per profile.
                SettingsToggleRow(title: "Share Favorites across a profile’s spaces",
                                  detail: "Turning it on combines their Favorites.",
                                  isOn: Binding(get: { store.settings.sharedFavorites }, set: { store.setFavoritesShared($0) }))
            }
            SettingsSection(title: "Links") {
                SettingsToggleRow(title: "Open links from other apps in a Little Window", isOn: $store.settings.openExternalLinksInLittleWindow)
                SettingsCardDivider()
                // #195: New Little Window's shortcut from any app.
                SettingsToggleRow(title: "\(littleWindowKey) opens a Little Window from any app", isOn: $store.settings.littleWindowShortcutEverywhere)
                SettingsCardDivider()
                SettingsPickerRow(title: "Archive Little Windows after", selection: $store.settings.littleWindowArchiveAfter) {
                    ForEach(LittleWindowArchive.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                SettingsCardDivider()
                // GitHub #183: the page stays in front.
                SettingsToggleRow(title: "Open new tabs in the background",
                                  detail: "⇧⌘-click still switches to the tab.",
                                  isOn: $store.settings.openLinksInBackground)
                SettingsCardDivider()
                SettingsCardRow {
                    SettingsLabel(title: "Air Traffic Control", detail: "Which space links from other apps open in")
                } trailing: {
                    if !routesSummary.isEmpty { Text(routesSummary).font(Design.Font.detail).foregroundStyle(.secondary) }
                    Button("Edit Routes…") { showsAirTrafficControl = true }
                }
            }
            SettingsSection(title: "Peek") {
                SettingsToggleRow(title: "Peek at links to other sites", detail: "From Favorites and pinned tabs", isOn: $store.settings.peekLinksToOtherSites)
                SettingsCardDivider()
                SettingsToggleRow(title: "Peek from every tab", isOn: $store.settings.peekInEveryTab)
                    .disabled(!store.settings.peekLinksToOtherSites)
                SettingsCardDivider()
                SettingsToggleRow(title: "Peek at links clicked with Shift held", isOn: $store.settings.peekOnShiftClick)
            }
            SettingsSection(title: "Unused tabs", footnote: tabSleepNote) {
                SettingsPickerRow(title: "Archive unused tabs", selection: archiveAfter) {
                    Text("Never").tag(AutoArchiveThreshold?.none)
                    Divider()
                    ForEach(AutoArchiveThreshold.allCases) { Text($0.label).tag(Optional($0)) }
                }
                SettingsCardDivider()
                // Tab sleeping (GitHub #153).
                SettingsPickerRow(title: "Put idle tabs to sleep", selection: sleepAfter) {
                    Text("Never").tag(TabSleepThreshold?.none)
                    Divider()
                    ForEach(TabSleepThreshold.allCases) { Text($0.label).tag(Optional($0)) }
                }
                SettingsCardDivider()
                SettingsToggleRow(title: "Sleep tabs when the Mac is low on memory", isOn: $store.settings.tabSleepOnMemoryPressure)
            }
        }
        .sheet(isPresented: $showsAirTrafficControl) {
            AirTrafficControlView().environment(store)
        }
    }

    @State private var showsAirTrafficControl = false

    /// One menu for the switch and the time: nil is off, and the time last chosen is kept.
    private var archiveAfter: Binding<AutoArchiveThreshold?> {
        Binding(get: { store.settings.autoArchiveEnabled ? store.settings.autoArchive : nil }, set: { new in
            store.settings.autoArchiveEnabled = new != nil
            if let new { store.settings.autoArchive = new }
        })
    }

    private var sleepAfter: Binding<TabSleepThreshold?> {
        Binding(get: { store.settings.tabSleepTimerEnabled ? store.settings.tabSleepAfter : nil }, set: { new in
            store.settings.tabSleepTimerEnabled = new != nil
            if let new { store.settings.tabSleepAfter = new }
        })
    }

    /// Says what a forced-out tab costs, and which tabs stay, before the user finds out.
    private var tabSleepNote: String {
        let s = store.settings
        let note = "A sleeping tab reloads when you open it. Tabs playing sound, recording or holding typed text stay awake."
        guard s.tabSleepTimerEnabled, TabSleepPolicy.timer(s.tabSleepAfter).keepsRecentTabs else { return note }
        return note + (s.tabSleepOnMemoryPressure ? " So do the 10 tabs you used last, unless the Mac is short of memory." : " So do the 10 tabs you used last.")
    }

    private var routesSummary: String {
        switch store.settings.linkRoutes.count {
        case 0: return ""
        case 1: return "1 route"
        case let n: return "\(n) routes"
        }
    }
}
