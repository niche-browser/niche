import NicheCEF
import SwiftUI

/// The engine and websites, moving data in and out, and troubleshooting.
struct AdvancedPane: View {
    let nav: SettingsNavigation
    let actions: SettingsActions
    @Environment(SidebarStore.self) private var store

    var body: some View {
        @Bindable var store = store
        SettingsCardPane {
            SettingsSection(title: "Websites") {
                SettingsToggleRow(title: "Chrome engine for pages",
                                  detail: "For extensions and Chrome DevTools. Changes after a restart.",
                                  isOn: $store.settings.chromeEngine)
                SettingsCardDivider()
                SettingsToggleRow(title: "Let websites read your theme colors", isOn: $store.settings.shareThemeWithWebsites)
                SettingsCardDivider()
                SettingsToggleRow(title: "Drag the window from the top of pages", isOn: $store.settings.pageTopWindowDrag)
                SettingsCardDivider()
                SettingsToggleRow(title: "Boosts on websites you visit", isOn: $store.settings.boostsEnabled)
            }
            SettingsSection(title: "Your data") {
                SettingsCardRow {
                    SettingsLabel(title: "Import", detail: "Spaces, tabs, passwords and extensions from \(importSources)")
                } trailing: {
                    Button("Import…") { actions.importData() }
                }
                SettingsCardDivider()
                SettingsCardRow {
                    SettingsLabel(title: "Export", detail: "Favorites, pinned tabs and folders as a bookmarks file")
                } trailing: {
                    Button("Export…") { SidebarExport.run(store, in: NSApp.keyWindow) }
                }
            }
            SettingsSection(title: "Troubleshooting") {
                SettingsCardRow {
                    SettingsLabel(title: "Performance")
                } trailing: {
                    Button("Open") { nav.show(.performance) }
                }
                SettingsCardDivider()
                SettingsCardRow {
                    SettingsLabel(title: "Data folder")
                        .help(AppPaths.supportDir.path)
                } trailing: {
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([AppPaths.supportDir]) }
                }
                SettingsCardDivider()
                SettingsCardRow {
                    SettingsLabel(title: "Browser engine")
                } trailing: {
                    Text("Chromium \(NicheCEFRuntime.chromiumVersion())").foregroundStyle(.secondary).textSelection(.enabled)
                }
            }
        }
    }

    private var importSources: String {
        let names = ImportSource.allCases.filter { $0.kind != .safari && $0.isAvailable }.map(\.name)
        return names.isEmpty ? "Safari" : (names.prefix(3) + ["Safari"]).joined(separator: ", ")
    }
}
