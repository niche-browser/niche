import SwiftUI

/// The protection level and the switches it sets, connections (HTTPS-only and secure DNS) and the
/// profile's data. A row explains itself only where its title leaves a question.
/// Each profile has its own Shields and privacy panel choices (22 Nov 2026: one set for every
/// profile, so what one was set to showed, and applied, in every other). The pane shows one
/// profile's, the current space's to begin with; Secure DNS is the whole app's.
struct PrivacyPane: View {
    @Environment(SidebarStore.self) private var store
    let actions: SettingsActions
    /// The profile picked at the top; nil: the current space's.
    @State private var picked: String?

    /// The profile the pane shows (`PrivacyProfile.key`).
    private var profile: String {
        if let picked, picked == PrivacyProfile.defaultKey || store.profiles.contains(where: { $0.directoryName == picked }) { return picked }
        return store.profileDirectoryName(space: store.focusedSpace(window: nil).id)
    }

    /// Its Settings ▸ Privacy.
    private var privacy: Binding<PrivacySettings> {
        let key = profile
        return Binding(get: { store.settings.privacy(forProfile: key) }, set: { store.settings.setPrivacy($0, forProfile: key) })
    }

    var body: some View {
        let privacy = privacy
        let level = PrivacyLevel.level(of: privacy.wrappedValue)
        SettingsCardPane {
            if !store.profiles.isEmpty {
                SettingsSection(title: "Profile") {
                    SettingsPickerRow(title: "Settings for", detail: "Each profile has its own Shields.",
                                      selection: Binding(get: { profile }, set: { picked = $0 })) {
                        Text("Default").tag(PrivacyProfile.defaultKey)
                        ForEach(store.profiles) { p in Text(p.name).tag(p.directoryName) }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                SettingsHeader("Protection").settingsAnchor("Protection")
                PrivacyLevelPicker(level: level) { level in
                    var p = privacy.wrappedValue
                    level.apply(to: &p)
                    privacy.wrappedValue = p
                }
                // Nothing to say while a card is lit: it shows what is chosen.
                if level == nil { SettingsFootnote("Custom. Pick a level to go back to it.") }
            }
            .padding(.bottom, Design.Space.section)
            SettingsSection(title: "Shields", footnote: shieldsOff ? "Shields are off: nothing is blocked or hidden." : nil) {
                SettingsCardRow {
                    SettingsLabel(title: "Filtering", detail: privacy.wrappedValue.filteringMode.detail)
                } trailing: {
                    FilteringSlider(modes: FilteringMode.forEverySite, mode: privacy.wrappedValue.filteringMode) { privacy.wrappedValue.filteringMode = $0 }
                        .frame(width: Self.sliderWidth)
                }
                shieldsRow(.ads, isOn: privacy.blockAds)
                shieldsRow(.trackers, isOn: privacy.blockTrackers)
                shieldsRow(.cookies, isOn: privacy.blockCookieNotices)
                shieldsRow(.annoyances, isOn: privacy.blockAnnoyances)
                shieldsRow(.malware, isOn: privacy.blockMaliciousSites)
                shieldsRow(.regional, isOn: privacy.useRegionalLists)
                SettingsCardDivider()
                SettingsCardRow {
                    SettingsLabel(title: "Filter lists", detail: FilterListsSheet.status(of: privacy.wrappedValue))
                } trailing: {
                    Button("Manage…") { showingLists = true }.disabled(shieldsOff)
                }
            }
            .sheet(isPresented: $showingLists) { FilterListsSheet(privacy: privacy) { showingLists = false } }
            SettingsSection(title: "Tracking") {
                SettingsToggleRow(title: "Block third-party cookies", isOn: privacy.blockThirdPartyCookies)
                SettingsCardDivider()
                SettingsToggleRow(title: "Remove tracking codes from links", isOn: privacy.removeTrackingParameters)
                SettingsCardDivider()
                SettingsToggleRow(title: "Tell websites not to sell or share my data", detail: "Global Privacy Control",
                                  isOn: privacy.sendGlobalPrivacyControl)
                SettingsCardDivider()
                SettingsToggleRow(title: "Notice fingerprinting", detail: "The privacy panel names scripts that try to recognise this Mac.",
                                  isOn: privacy.noticeFingerprinting)
            }
            VStack(alignment: .leading, spacing: 0) {
                SettingsHeader("Connections")
                SettingsCard {
                    SettingsToggleRow(title: "Always use secure connections", detail: "Warns before opening a site without HTTPS.",
                                      isOn: privacy.httpsOnly)
                    SettingsCardDivider()
                    SecureDNSRows(error: $dnsError)
                }
                if let line = dnsFootnote { SettingsFootnote(line) }
                if let dnsError { SettingsFootnote(dnsError).foregroundStyle(Design.danger) }
            }
            .padding(.bottom, Design.Space.section)
            SettingsSection(title: "Data") {
                SettingsCardRow {
                    SettingsLabel(title: "Browsing data")
                } trailing: {
                    Button("Clear…") { actions.openURL(BrowsingDataClear.pageURL) }
                }
                SettingsCardDivider()
                SettingsCardRow {
                    SettingsLabel(title: "Privacy panel", detail: PrivacyMonitor.shared.stats.line())
                } trailing: {
                    Button("Show") { actions.showPrivacyPanel() }
                }
                if !PrivacyMonitor.shared.rules(for: profile).isEmpty {
                    SettingsCardDivider()
                    SettingsCardRow {
                        SettingsLabel(title: "Sites and companies you changed")
                    } trailing: {
                        Button("Reset…") { confirmingReset = true }
                    }
                }
            }
            .confirmationDialog("Forget what you blocked and allowed in the privacy panel?", isPresented: $confirmingReset) {
                Button("Reset", role: .destructive) { PrivacyMonitor.shared.resetRules(profile: profile) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Niche goes back to its own list on every site.")
            }
        }
    }

    /// The filtering slider in its row: room for three names.
    private static let sliderWidth: CGFloat = 200

    @State private var dnsError: String?
    @State private var confirmingReset = false
    @State private var showingLists = false

    private var shieldsOff: Bool { privacy.wrappedValue.shieldsGroups.isEmpty }

    /// One switch of Shields, under the row before it: what a group of filter lists is for.
    @ViewBuilder private func shieldsRow(_ group: ShieldsGroup, isOn: Binding<Bool>) -> some View {
        SettingsCardDivider()
        SettingsToggleRow(title: group.title, detail: group.detail, isOn: isOn)
    }

    private var dnsFootnote: String? {
        let dns = SecureDNSSetting.shared
        guard let summary = dns.inEffect?.summary, !summary.isEmpty else { return nil }
        return dns.isManaged ? "Your organization sets secure DNS. " + summary : summary
    }
}

/// Chromium's secure DNS setting (chrome://settings/security) as a menu, under "Always use
/// secure connections": the lookup before the page (#133). Custom adds a row for the template.
private struct SecureDNSRows: View {
    @Binding var error: String?
    private let dns = SecureDNSSetting.shared
    @State private var editingCustom = false
    @State private var customText = ""

    var body: some View {
        SettingsCardRow {
            SettingsLabel(title: "Secure DNS")
        } trailing: {
            Picker("Secure DNS", selection: choice) {
                Text("Automatic").tag(SecureDNSChoice.automatic)
                Text("Off").tag(SecureDNSChoice.off)
                Divider()
                ForEach(SecureDNSProvider.all) { Text($0.name).tag(SecureDNSChoice.provider($0)) }
                Divider()
                Text("Custom…").tag(SecureDNSChoice.custom)
            }
            .settingsMenu()
            .disabled(dns.prefs == nil || dns.isManaged)
            .onAppear { dns.refresh() }
            .onChange(of: liveCustom, initial: true) { if let liveCustom { customText = liveCustom } }
        }
        if showsCustom {
            SettingsCardDivider()
            SettingsCardRow {
                SettingsTextField(placeholder: "https://dns.example/dns-query{?dns}", text: $customText, onSubmit: saveCustom)
                    .disabled(dns.isManaged)
            } trailing: {
                Button("Use", action: saveCustom)
                    .disabled(dns.isManaged || customText.trimmingCharacters(in: .whitespacesAndNewlines) == liveCustom)
            }
        }
    }

    private var current: SecureDNSChoice { dns.prefs?.choice ?? .automatic }
    private var liveCustom: String? { current == .custom ? dns.prefs?.templates : nil }
    private var showsCustom: Bool { editingCustom || current == .custom }

    private var choice: Binding<SecureDNSChoice> {
        Binding(get: { editingCustom ? .custom : current }, set: { new in
            error = nil
            if new == .custom {
                if !showsCustom { customText = "" }
                editingCustom = true
                return
            }
            editingCustom = false
            if let prefs = SecureDNSPrefs(new), !dns.apply(prefs) { error = "Niche couldn’t change secure DNS." }
        })
    }

    private func saveCustom() {
        guard let prefs = SecureDNSPrefs(.custom, custom: customText) else {
            error = "Enter one or more https:// templates, like https://dns.example/dns-query{?dns}."
            return
        }
        error = nil
        if dns.apply(prefs) {
            editingCustom = false
            customText = prefs.templates
        } else {
            error = "Niche couldn’t change secure DNS."
        }
    }
}

/// The three privacy levels as cards: a shield that fills with the level, its name and what it
/// is for. Settings ▸ Privacy shows it; onboarding has its own, larger (OnboardingPrivacy).
struct PrivacyLevelPicker: View {
    let level: PrivacyLevel?
    let choose: (PrivacyLevel) -> Void

    var body: some View {
        HStack(spacing: Design.Space.l) {
            ForEach(PrivacyLevel.allCases, id: \.self) { option in
                let selected = option == level
                Button { choose(option) } label: {
                    VStack(alignment: .leading, spacing: Design.Space.s) {
                        HStack {
                            Image(systemName: option.symbol)
                                .font(.system(size: Design.Icon.large, weight: .medium))
                                .foregroundStyle(selected ? Design.accent : Design.inkColor(.secondary))
                            Spacer()
                            if option == PrivacyLevel.recommended {
                                Text("Recommended").font(Design.Font.ui(.micro, .medium)).foregroundStyle(.secondary)
                                    .padding(.horizontal, Design.Space.s).padding(.vertical, Design.Space.xxs)
                                    .background(Capsule().fill(Design.fill(.subtle)))
                            }
                        }
                        Text(option.title).font(Design.Font.section)
                        Text(option.tagline).font(Design.Font.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .padding(Design.Space.l)
                    .frame(maxWidth: .infinity, minHeight: PrivacyLevelPicker.cardHeight, alignment: .topLeading)
                    .background(RoundedRectangle(cornerRadius: Design.Radius.card, style: .continuous)
                        .fill(selected ? Design.accentWash : Design.fill(.subtle)))
                    .overlay(RoundedRectangle(cornerRadius: Design.Radius.card, style: .continuous)
                        .strokeBorder(selected ? Design.accentRing : Design.hairline, lineWidth: selected ? Design.Space.xxs : Design.Space.hair))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(option.title): \(option.tagline)")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    /// A level's card: room for a two-line tagline.
    static let cardHeight: CGFloat = 112
}

/// The filter lists behind Shields: how fresh they are, the optional ones to switch on, and who
/// writes each, with its licence and a link.
private struct FilterListsSheet: View {
    @Binding var privacy: PrivacySettings
    let done: () -> Void
    private let shields = ShieldsService.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: Design.Space.l) {
                VStack(alignment: .leading, spacing: Design.Space.xs) {
                    Text("Filter lists").font(Design.Font.title)
                    Text(Self.status(of: privacy) ?? "").font(Design.Font.detail).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button(shields.checking ? "Updating…" : "Update Now") { shields.look() }.disabled(shields.checking)
            }
            .padding(Design.Space.xxl)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(shields.catalog.sections, id: \.group) { section in
                        SettingsSection(title: section.group.title) {
                            ForEach(Array(section.entries.enumerated()), id: \.element.id) { i, entry in
                                if i > 0 { SettingsCardDivider() }
                                SettingsToggleRow(title: entry.title, detail: detail(entry), isOn: isOn(entry.id))
                            }
                        }
                    }
                    let credits = shields.credits(for: privacy.shieldsLists)
                    if !credits.isEmpty {
                        SettingsSection(title: "In use", footnote: "Written and kept up by volunteers.") {
                            ForEach(Array(credits.enumerated()), id: \.element.id) { i, credit in
                                if i > 0 { SettingsCardDivider() }
                                SettingsCardRow {
                                    SettingsLabel(title: credit.title, detail: "\(credit.group.title) · \(credit.licence)")
                                } trailing: {
                                    if let url = URL(string: credit.homepage) { Link("Website", destination: url).font(Design.Font.detail) }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, Design.Space.xxl)
            }
            Rectangle().fill(Design.hairline).frame(height: Design.Space.hair)
            HStack {
                Text("More lists block more, and break more pages.").font(Design.Font.detail).foregroundStyle(.secondary)
                Spacer()
                Button("Done", action: done).buttonStyle(.settingsProminent).keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, Design.Space.xxl)
            .padding(.vertical, Design.Space.l)
        }
        .buttonStyle(.settings)
        .tint(Design.accent)
        .frame(width: Self.width, height: Self.height)
    }

    private func isOn(_ id: String) -> Binding<Bool> {
        Binding(get: { privacy.extraShieldsLists.contains(id) },
                set: { on in if on { privacy.extraShieldsLists.insert(id) } else { privacy.extraShieldsLists.remove(id) } })
    }

    private func detail(_ entry: ShieldsCatalog.Entry) -> String {
        shields.extrasPending.contains(entry.id) && privacy.extraShieldsLists.contains(entry.id) ? "Getting the list…" : entry.detail
    }

    /// How much is loaded and how fresh it is; nil while Shields are off.
    static func status(of privacy: PrivacySettings) -> String? {
        let shields = ShieldsService.shared
        switch shields.status(for: privacy.shieldsLists) {
        case .off: return nil
        case .waiting: return "Getting the filter lists. Nothing is blocked until they arrive."
        case .ready(let rules):
            var line = "\(rules.formatted()) rules"
            if let built = shields.built {
                let date = RelativeDateTimeFormatter()
                date.unitsStyle = .full
                line += ", updated \(date.localizedString(for: built, relativeTo: Date()))"
            }
            return line
        }
    }

    private static let width: CGFloat = 520
    private static let height: CGFloat = 560
}
