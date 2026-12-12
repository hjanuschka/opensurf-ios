import Combine
import Foundation

/// Central browser state coordinator shared across all views.
@MainActor
public final class BrowserStore: ObservableObject {
    @Published public private(set) var tabs: [BrowserTab] = []
    @Published public var activeTabID: UUID
    @Published public var addressInput: String = ""
    @Published public var isEditingAddress: Bool = false
    @Published public var activeDialog: BrowserDialogRequest?
    @Published public var lastDownloadedFile: URL?
    @Published public var showTabSwitcher: Bool = false
    @Published public var showBookmarks: Bool = false
    @Published public var showSettings: Bool = false
    @Published public var showDiagnostics: Bool = false
    @Published public var showFindInPage: Bool = false
    @Published public var findQuery: String = ""
    @Published public var findMatchCount: Int = 0

    public let engine: WebKitBrowserEngine
    public let dataStore: LocalBrowserDataStore

    private var cancellables: Set<AnyCancellable> = []

    public init(
        engine: WebKitBrowserEngine? = nil,
        dataStore: LocalBrowserDataStore? = nil
    ) {
        let resolvedEngine = engine ?? WebKitBrowserEngine()
        let resolvedDataStore = dataStore ?? LocalBrowserDataStore()
        self.engine = resolvedEngine
        self.dataStore = resolvedDataStore

        let initialTab = BrowserTab(isPrivate: false)
        self.tabs = [initialTab]
        self.activeTabID = initialTab.id

        wireEngineCallbacks()
        resolvedEngine.applyPrivacyConfig(resolvedDataStore.privacyConfig)

        resolvedDataStore.$privacyConfig
            .dropFirst()
            .sink { [weak self] config in
                self?.engine.applyPrivacyConfig(config)
            }
            .store(in: &cancellables)
    }

    public var activeTab: BrowserTab {
        tabs.first(where: { $0.id == activeTabID }) ?? tabs[0]
    }

    public var normalTabs: [BrowserTab] {
        tabs.filter { !$0.isPrivate }
    }

    public var privateTabs: [BrowserTab] {
        tabs.filter { $0.isPrivate }
    }

    private func wireEngineCallbacks() {
        engine.onTabUpdated = { [weak self] id, mutate in
            guard let self, let idx = self.tabs.firstIndex(where: { $0.id == id }) else { return }
            mutate(&self.tabs[idx])
            if id == self.activeTabID && !self.isEditingAddress {
                self.addressInput = self.tabs[idx].url?.absoluteString ?? ""
            }
        }

        engine.onOpenNewTab = { [weak self] url, isPrivate in
            self?.openNewTab(url: url, isPrivate: isPrivate)
        }

        engine.onHistoryVisit = { [weak self] url, title, isPrivate in
            guard !isPrivate else { return }
            self?.dataStore.recordVisit(url: url, title: title)
        }

        engine.onDialogRequest = { [weak self] request in
            self?.activeDialog = request
        }

        engine.onDownloadFinished = { [weak self] fileURL in
            self?.lastDownloadedFile = fileURL
        }
    }

    public func submitAddressBar() {
        guard let targetURL = URLResolver.resolve(
            input: addressInput,
            searchEngine: dataStore.searchEngine,
            preferHTTPS: dataStore.privacyConfig.upgradeToHTTPS
        ) else {
            return
        }
        isEditingAddress = false
        navigateActiveTab(to: targetURL)
    }

    public func navigateActiveTab(to url: URL) {
        let tab = activeTab
        addressInput = url.absoluteString
        engine.load(url: url, in: tab.id, isPrivate: tab.isPrivate)
    }

    /// Handles external `http://` or `https://` URLs sent to OpenSurf as the system default browser.
    /// Navigates directly to the exact URL with zero intermediate redirects.
    public func handleExternalURL(_ url: URL) {
        guard let valid = URLResolver.validatedExternalWebURL(url) else { return }
        if activeTab.url == nil && !activeTab.isPrivate {
            navigateActiveTab(to: valid)
        } else {
            openNewTab(url: valid, isPrivate: false)
        }
    }

    @discardableResult
    public func openNewTab(url: URL? = nil, isPrivate: Bool = false) -> BrowserTab {
        let tab = BrowserTab(isPrivate: isPrivate, title: isPrivate ? "Private Tab" : "Start Page", url: url)
        tabs.append(tab)
        activeTabID = tab.id
        addressInput = url?.absoluteString ?? ""
        isEditingAddress = false
        if let url {
            engine.load(url: url, in: tab.id, isPrivate: isPrivate)
        }
        return tab
    }

    public func selectTab(_ id: UUID) {
        guard let tab = tabs.first(where: { $0.id == id }) else { return }
        activeTabID = tab.id
        addressInput = tab.url?.absoluteString ?? ""
        isEditingAddress = false
    }

    public func closeTab(_ id: UUID) {
        guard let idx = tabs.firstIndex(where: { $0.id == id }) else { return }
        let wasPrivate = tabs[idx].isPrivate
        tabs.remove(at: idx)
        engine.removeTab(id)

        if tabs.isEmpty {
            let fresh = BrowserTab(isPrivate: wasPrivate)
            tabs = [fresh]
            activeTabID = fresh.id
            addressInput = ""
            return
        }

        if activeTabID == id {
            let newIdx = min(idx, tabs.count - 1)
            activeTabID = tabs[newIdx].id
            addressInput = tabs[newIdx].url?.absoluteString ?? ""
        }
    }

    public func closeAllPrivateTabs() {
        let privateIDs = privateTabs.map(\.id)
        for id in privateIDs {
            engine.removeTab(id)
        }
        tabs.removeAll(where: { $0.isPrivate })
        if tabs.isEmpty {
            let fresh = BrowserTab(isPrivate: false)
            tabs = [fresh]
            activeTabID = fresh.id
            addressInput = ""
        } else if !tabs.contains(where: { $0.id == activeTabID }) {
            activeTabID = tabs[0].id
            addressInput = tabs[0].url?.absoluteString ?? ""
        }
    }

    public func goBack() { engine.goBack(in: activeTabID) }
    public func goForward() { engine.goForward(in: activeTabID) }
    public func reloadOrStop() {
        if activeTab.isLoading {
            engine.stopLoading(in: activeTabID)
        } else {
            engine.reload(in: activeTabID)
        }
    }

    public func runFindInPage() async {
        findMatchCount = await engine.findInPage(query: findQuery, in: activeTabID)
    }

    public func dismissFindInPage() {
        showFindInPage = false
        findQuery = ""
        findMatchCount = 0
        Task {
            await engine.clearFindInPage(in: activeTabID)
        }
    }

    public func clearBrowsingData() async {
        dataStore.clearHistory()
        await engine.clearAllWebsiteData()
    }
}
