import SwiftUI
import UIKit

public struct BrowserRootView: View {
    @ObservedObject public var store: BrowserStore
    @FocusState private var addressBarFocused: Bool
    @State private var sharePayload: SharePayload?
    @State private var promptInput: String = ""

    public init(store: BrowserStore) {
        self.store = store
    }

    public var body: some View {
        VStack(spacing: 0) {
            addressBarHeader

            if store.activeTab.isLoading {
                ProgressView(value: store.activeTab.estimatedProgress)
                    .progressViewStyle(.linear)
                    .tint(store.activeTab.isPrivate ? .purple : .accentColor)
                    .frame(height: 2)
            }

            if store.showFindInPage {
                findInPageBar
            }

            ZStack {
                if store.activeTab.url != nil {
                    WebViewContainer(
                        engine: store.engine,
                        tabID: store.activeTab.id,
                        isPrivate: store.activeTab.isPrivate
                    )
                    .ignoresSafeArea(.container, edges: [])
                } else {
                    startPageView
                }

                if let errorMessage = store.activeTab.lastErrorDescription {
                    errorBanner(message: errorMessage)
                }

                if let downloaded = store.lastDownloadedFile {
                    downloadBanner(fileURL: downloaded)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()
            bottomToolbar
        }
        .background(Color(.systemBackground))
        .sheet(isPresented: $store.showTabSwitcher) {
            TabSwitcherView(store: store)
        }
        .sheet(isPresented: $store.showBookmarks) {
            BookmarksHistoryView(store: store)
        }
        .sheet(isPresented: $store.showSettings) {
            SettingsView(store: store)
        }
        .sheet(isPresented: $store.showDiagnostics) {
            EngineDiagnosticsView(store: store)
        }
        .sheet(item: $sharePayload) { payload in
            ActivityShareSheet(items: payload.items)
        }
        .alert(
            dialogTitle,
            isPresented: Binding(
                get: { store.activeDialog != nil },
                set: { presented in
                    if !presented { dismissDialogWithCancel() }
                }
            ),
            actions: { dialogActions },
            message: { Text(dialogMessage) }
        )
    }

    // MARK: - Address Bar Header
    private var addressBarHeader: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                if store.activeTab.isPrivate {
                    Image(systemName: "eye.slash.fill")
                        .foregroundStyle(.purple)
                        .font(.footnote)
                } else if store.activeTab.url != nil {
                    Image(systemName: store.activeTab.isSecureConnection ? "lock.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(store.activeTab.isSecureConnection ? .green : .orange)
                        .font(.footnote)
                } else {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                        .font(.footnote)
                }

                TextField("Search or enter website URL", text: $store.addressInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .keyboardType(.webSearch)
                    .submitLabel(.go)
                    .focused($addressBarFocused)
                    .accessibilityIdentifier("addressBarTextField")
                    .onChange(of: addressBarFocused) { _, focused in
                        store.isEditingAddress = focused
                        if focused {
                            store.addressInput = store.activeTab.url?.absoluteString ?? ""
                        }
                    }
                    .onSubmit {
                        store.submitAddressBar()
                        addressBarFocused = false
                    }

                if addressBarFocused && !store.addressInput.isEmpty {
                    Button {
                        store.addressInput = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("Clear address")
                } else if store.activeTab.url != nil {
                    Button {
                        store.reloadOrStop()
                    } label: {
                        Image(systemName: store.activeTab.isLoading ? "xmark" : "arrow.clockwise")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel(store.activeTab.isLoading ? "Stop loading" : "Reload page")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(store.activeTab.isPrivate ? Color.purple.opacity(0.12) : Color(.secondarySystemBackground))
            )

            if addressBarFocused {
                Button("Cancel") {
                    addressBarFocused = false
                    store.addressInput = store.activeTab.url?.absoluteString ?? ""
                }
                .font(.subheadline.weight(.medium))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: - Find In Page Bar
    private var findInPageBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "doc.text.magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Find in page", text: $store.findQuery)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .onSubmit {
                    Task { await store.runFindInPage() }
                }
            if !store.findQuery.isEmpty {
                Text("\(store.findMatchCount)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Button("Find") {
                Task { await store.runFindInPage() }
            }
            .font(.subheadline.weight(.semibold))
            Button {
                store.dismissFindInPage()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(.tertiarySystemBackground))
    }

    // MARK: - Start Page
    private var startPageView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        if store.activeTab.isPrivate {
                            Image(systemName: "eye.slash.circle.fill")
                                .font(.largeTitle)
                                .foregroundStyle(.purple)
                        } else {
                            Image("OpenSurfLogo")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 48, height: 48)
                                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                                .shadow(color: .black.opacity(0.14), radius: 4, y: 2)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.activeTab.isPrivate ? "Private Browsing" : "OpenSurf")
                                .font(.title2.bold())
                            Text(store.activeTab.isPrivate
                                 ? "Ephemeral session — history, cookies, and storage are discarded when closed."
                                 : "Privacy-first web browser for the EU · Engine: \(store.engine.engineKind.shortBadge)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.top, 12)

                VStack(alignment: .leading, spacing: 12) {
                    Text("Bookmarks")
                        .font(.headline)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 12)], spacing: 12) {
                        ForEach(store.dataStore.bookmarks) { item in
                            Button {
                                if let url = item.url {
                                    store.navigateActiveTab(to: url)
                                }
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Image(systemName: "globe")
                                            .foregroundStyle(Color.accentColor)
                                        Spacer()
                                        Image(systemName: "arrow.up.right")
                                            .font(.caption2)
                                            .foregroundStyle(.tertiary)
                                    }
                                    Text(item.title)
                                        .font(.subheadline.weight(.semibold))
                                        .lineLimit(1)
                                        .foregroundStyle(.primary)
                                    Text(URLResolver.displayHost(for: item.url))
                                        .font(.caption2)
                                        .lineLimit(1)
                                        .foregroundStyle(.secondary)
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(Color(.secondarySystemBackground))
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Privacy & Web Platform")
                        .font(.headline)

                    HStack(spacing: 12) {
                        statusPill(
                            icon: "shield.checkered",
                            title: "3P Cookie Blocking",
                            value: store.dataStore.privacyConfig.blockThirdPartyTrackers ? "Active" : "Off"
                        )
                        statusPill(
                            icon: "lock.shield",
                            title: "Default Search",
                            value: store.dataStore.searchEngine.displayName
                        )
                    }

                    Button {
                        if let url = URL(string: "https://www.januschka.com/ios-samplers/") {
                            store.navigateActiveTab(to: url)
                        }
                    } label: {
                        HStack {
                            Image(systemName: "checklist.checked")
                                .foregroundStyle(Color.accentColor)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Live WPT Web Platform Samplers")
                                    .font(.subheadline.weight(.medium))
                                Text("Run 14 interactive WPT standards tests in this engine")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color(.secondarySystemBackground))
                        )
                    }
                    .buttonStyle(.plain)

                    Button {
                        store.showDiagnostics = true
                    } label: {
                        HStack {
                            Image(systemName: "waveform.path.ecg")
                            Text("Open Engine & Web Platform Diagnostics")
                                .font(.subheadline.weight(.medium))
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color(.secondarySystemBackground))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
    }

    private func statusPill(icon: String, title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: icon)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.semibold))
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(.secondarySystemBackground))
        )
    }

    // MARK: - Bottom Navigation Toolbar
    private var bottomToolbar: some View {
        HStack {
            Button {
                store.goBack()
            } label: {
                Image(systemName: "chevron.backward")
                    .frame(maxWidth: .infinity)
            }
            .disabled(!store.activeTab.canGoBack)
            .accessibilityLabel("Back")

            Button {
                store.goForward()
            } label: {
                Image(systemName: "chevron.forward")
                    .frame(maxWidth: .infinity)
            }
            .disabled(!store.activeTab.canGoForward)
            .accessibilityLabel("Forward")

            Button {
                if let url = store.activeTab.url {
                    sharePayload = SharePayload(items: [url])
                }
            } label: {
                Image(systemName: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
            }
            .disabled(store.activeTab.url == nil)
            .accessibilityLabel("Share page")

            Button {
                store.showBookmarks = true
            } label: {
                Image(systemName: "book")
                    .frame(maxWidth: .infinity)
            }
            .accessibilityLabel("Bookmarks and history")

            Button {
                store.showTabSwitcher = true
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .stroke(lineWidth: 1.7)
                        .frame(width: 22, height: 22)
                    Text("\(store.tabs.count)")
                        .font(.caption2.weight(.bold).monospacedDigit())
                }
                .frame(maxWidth: .infinity)
            }
            .accessibilityLabel("Tabs")

            Menu {
                if let url = store.activeTab.url {
                    Button {
                        store.dataStore.toggleBookmark(title: store.activeTab.title, url: url)
                    } label: {
                        Label(
                            store.dataStore.isBookmarked(url) ? "Remove Bookmark" : "Add Bookmark",
                            systemImage: store.dataStore.isBookmarked(url) ? "bookmark.slash" : "bookmark"
                        )
                    }

                    Button {
                        store.showFindInPage = true
                    } label: {
                        Label("Find in Page", systemImage: "doc.text.magnifyingglass")
                    }
                }

                Button {
                    store.dataStore.privacyConfig.desktopUserAgent.toggle()
                } label: {
                    Label(
                        store.dataStore.privacyConfig.desktopUserAgent ? "Request Mobile Site" : "Request Desktop Site",
                        systemImage: store.dataStore.privacyConfig.desktopUserAgent ? "iphone" : "desktopcomputer"
                    )
                }

                Divider()

                Button {
                    store.openNewTab(isPrivate: false)
                } label: {
                    Label("New Tab", systemImage: "plus.square")
                }

                Button {
                    store.openNewTab(isPrivate: true)
                } label: {
                    Label("New Private Tab", systemImage: "eye.slash")
                }

                Divider()

                Button {
                    store.showDiagnostics = true
                } label: {
                    Label("Engine Diagnostics", systemImage: "waveform.path.ecg")
                }

                Button {
                    store.showSettings = true
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .frame(maxWidth: .infinity)
            }
            .accessibilityLabel("Browser menu")
        }
        .font(.system(size: 18))
        .padding(.vertical, 10)
        .padding(.horizontal, 6)
        .background(Color(.systemBackground))
    }

    // MARK: - Overlays
    private func errorBanner(message: String) -> some View {
        VStack {
            Spacer()
            HStack(spacing: 10) {
                Image(systemName: "wifi.exclamationmark")
                    .foregroundStyle(.orange)
                Text(message)
                    .font(.caption)
                    .lineLimit(3)
                Spacer()
                Button("Retry") {
                    store.reloadOrStop()
                }
                .font(.caption.weight(.semibold))
            }
            .padding(12)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
            .padding()
        }
    }

    private func downloadBanner(fileURL: URL) -> some View {
        VStack {
            HStack(spacing: 10) {
                Image(systemName: "arrow.down.circle.fill")
                    .foregroundStyle(.green)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Download Complete")
                        .font(.caption.weight(.semibold))
                    Text(fileURL.lastPathComponent)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button("Share") {
                    sharePayload = SharePayload(items: [fileURL])
                }
                .font(.caption.weight(.semibold))
                Button {
                    store.lastDownloadedFile = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption)
                }
            }
            .padding(12)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
            .padding()
            Spacer()
        }
    }

    // MARK: - JavaScript Dialog Helpers
    private var dialogTitle: String {
        store.activeDialog?.originHost ?? "Page Message"
    }

    private var dialogMessage: String {
        guard let dialog = store.activeDialog else { return "" }
        switch dialog.kind {
        case .alert(let msg, _), .confirm(let msg, _), .prompt(let msg, _, _):
            return msg
        }
    }

    @ViewBuilder
    private var dialogActions: some View {
        if let dialog = store.activeDialog {
            switch dialog.kind {
            case .alert(_, let completion):
                Button("OK") {
                    store.activeDialog = nil
                    completion()
                }
            case .confirm(_, let completion):
                Button("Cancel", role: .cancel) {
                    store.activeDialog = nil
                    completion(false)
                }
                Button("OK") {
                    store.activeDialog = nil
                    completion(true)
                }
            case .prompt(_, let defaultText, let completion):
                TextField(defaultText, text: $promptInput)
                Button("Cancel", role: .cancel) {
                    store.activeDialog = nil
                    promptInput = ""
                    completion(nil)
                }
                Button("OK") {
                    let result = promptInput.isEmpty ? defaultText : promptInput
                    store.activeDialog = nil
                    promptInput = ""
                    completion(result)
                }
            }
        }
    }

    private func dismissDialogWithCancel() {
        guard let dialog = store.activeDialog else { return }
        store.activeDialog = nil
        switch dialog.kind {
        case .alert(_, let completion): completion()
        case .confirm(_, let completion): completion(false)
        case .prompt(_, _, let completion): completion(nil)
        }
    }
}

private struct SharePayload: Identifiable {
    let id = UUID()
    let items: [Any]
}

public struct ActivityShareSheet: UIViewControllerRepresentable {
    public let items: [Any]

    public func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    public func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
