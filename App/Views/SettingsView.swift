import SwiftUI

public struct SettingsView: View {
    @ObservedObject public var store: BrowserStore
    @ObservedObject public var dataStore: LocalBrowserDataStore
    @Environment(\.dismiss) private var dismiss
    @State private var showClearConfirmation = false
    @State private var clearedBanner = false

    private static let complianceBaseURL = "https://www.januschka.com/opensurf-ios"

    public init(store: BrowserStore) {
        self.store = store
        self.dataStore = store.dataStore
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section("Search") {
                    Picker("Default Search Engine", selection: $dataStore.searchEngine) {
                        ForEach(SearchEngine.allCases) { engine in
                            Text(engine.displayName).tag(engine)
                        }
                    }
                }

                Section {
                    Toggle("Block Third-Party Cookies & Trackers", isOn: $dataStore.privacyConfig.blockThirdPartyTrackers)
                    Toggle("Prefer HTTPS Connections", isOn: $dataStore.privacyConfig.upgradeToHTTPS)
                    Toggle("Request Desktop Websites", isOn: $dataStore.privacyConfig.desktopUserAgent)
                } header: {
                    Text("Privacy & Content")
                } footer: {
                    Text("OpenSurf blocks third-party cookies by default, isolates private tabs with a non-persistent store, and never syncs browsing state with any external service or other app.")
                }

                Section("Browser Engine & Diagnostics") {
                    LabeledContent("Active Engine", value: store.engine.engineKind.rawValue)
                    LabeledContent("App Version", value: appVersionString)
                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            store.showDiagnostics = true
                        }
                    } label: {
                        Label("Open Engine & Web Platform Diagnostics", systemImage: "waveform.path.ecg")
                    }
                }

                Section("Data Management") {
                    Button(role: .destructive) {
                        showClearConfirmation = true
                    } label: {
                        Label("Clear Browsing History & Website Data", systemImage: "trash")
                    }
                    if clearedBanner {
                        Text("History, cookies, and website caches cleared.")
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                }

                Section("Security, Privacy & Compliance (EU)") {
                    openPageRow(title: "Privacy Policy (GDPR)", path: "/privacy.html", icon: "hand.raised")
                    openPageRow(title: "Vulnerability Disclosure Policy", path: "/security.html", icon: "shield.lefthalf.filled")
                    openPageRow(title: "Security Advisories & CVEs", path: "/advisories.html", icon: "list.bullet.rectangle")
                    openPageRow(title: "Secure SDLC & Threat Model", path: "/threat-model.html", icon: "lock.doc")
                    openPageRow(title: "Support & Contact", path: "/support.html", icon: "questionmark.circle")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog(
                "Clear all browsing history, cookies, and cached website data?",
                isPresented: $showClearConfirmation,
                titleVisibility: .visible
            ) {
                Button("Clear All Data", role: .destructive) {
                    Task {
                        await store.clearBrowsingData()
                        clearedBanner = true
                    }
                }
            }
        }
    }

    private func openPageRow(title: String, path: String, icon: String) -> some View {
        Button {
            if let url = URL(string: Self.complianceBaseURL + path) {
                store.navigateActiveTab(to: url)
                dismiss()
            }
        } label: {
            Label(title, systemImage: icon)
        }
    }

    private var appVersionString: String {
        let ver = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(ver) (\(build))"
    }
}
