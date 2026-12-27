import SwiftUI
import UIKit
import UniformTypeIdentifiers
import ChromiumWebKit
#if canImport(Translation)
import Translation
#endif

// MARK: - RunUntil Browser Theme Tokens
private enum BrowserTheme {
    static let bg = Color(red: 0x12 / 255.0, green: 0x12 / 255.0, blue: 0x12 / 255.0)
    static let surface = Color(red: 0x18 / 255.0, green: 0x18 / 255.0, blue: 0x1A / 255.0)
    static let card = Color(red: 0x1E / 255.0, green: 0x1E / 255.0, blue: 0x22 / 255.0)
    static let border = Color(red: 0x2B / 255.0, green: 0x2B / 255.0, blue: 0x33 / 255.0)
    static let amber = Color(red: 0xFF / 255.0, green: 0xC1 / 255.0, blue: 0x07 / 255.0)
    static let green = Color(red: 0x4A / 255.0, green: 0xDE / 255.0, blue: 0x80 / 255.0)
    static let purple = Color(red: 0xA7 / 255.0, green: 0x8B / 255.0, blue: 0xFA / 255.0)
    static let red = Color(red: 0xF8 / 255.0, green: 0x71 / 255.0, blue: 0x71 / 255.0)
    static let text = Color(red: 0xF3 / 255.0, green: 0xF4 / 255.0, blue: 0xF6 / 255.0)
    static let dim = Color(red: 0x9C / 255.0, green: 0xA3 / 255.0, blue: 0xAF / 255.0)
}

private struct BrowserEngineContainer: UIViewRepresentable {
    let view: UIView
    func makeUIView(context: Context) -> UIView { view }
    func updateUIView(_ uiView: UIView, context: Context) {}
}

private struct ShareSheetView: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - Main Browser Shell
public struct RunUntilBrowserRootView: View {
    @StateObject private var manager = BrowserManager(restoreSession: true)
    @State private var omniboxText: String = ""
    @FocusState private var omniboxFocused: Bool

    @State private var showTabsSheet: Bool = false
    @State private var showLibrarySheet: Bool = false
    @State private var librarySegment: Int = 0
    @State private var showSettingsSheet: Bool = false
    @State private var showDevToolsSheet: Bool = false
    @State private var showSiteInspectorSheet: Bool = false
    @State private var showTranslateSheet: Bool = false
    @State private var translateText: String = ""
    @State private var shareURL: URL? = nil
    @State private var didApplyLaunchArgs: Bool = false

    private var activeTab: BrowserTab { manager.focusedTab }
    private var accent: Color { activeTab.isPrivate ? BrowserTheme.purple : BrowserTheme.amber }

    public init() {}

    public var body: some View {
        ActiveTabObservedView(
            manager: manager,
            tab: activeTab,
            omniboxText: $omniboxText,
            omniboxFocused: $omniboxFocused,
            showTabsSheet: $showTabsSheet,
            showLibrarySheet: $showLibrarySheet,
            librarySegment: $librarySegment,
            showSettingsSheet: $showSettingsSheet,
            showDevToolsSheet: $showDevToolsSheet,
            showSiteInspectorSheet: $showSiteInspectorSheet,
            onRequestTranslate: {
                activeTab.extractTextForTranslation { extracted in
                    if let extracted, !extracted.isEmpty {
                        translateText = extracted
                        showTranslateSheet = true
                    } else {
                        manager.showToast("No readable text found to translate")
                    }
                }
            },
            shareURL: $shareURL
        )
        .onOpenURL { incomingURL in
            manager.openExternalURL(incomingURL)
            omniboxText = incomingURL.absoluteString
        }
        .onAppear {
            guard !didApplyLaunchArgs else { return }
            didApplyLaunchArgs = true
            let args = ProcessInfo.processInfo.arguments
            if args.contains("--enable-cdp") {
                CWKRuntime.startRemoteDebugging(onPort: 9222)
            }
            if args.contains("--engine-compare") {
                manager.setEngineCompareSplitMode(true)
            } else if args.contains("--split-view") {
                manager.toggleIPadSplitView()
            }
            for arg in args {
                if arg.hasPrefix("--auto-url=") {
                    let raw = String(arg.dropFirst("--auto-url=".count))
                    omniboxText = raw
                    manager.navigate(input: raw)
                } else if arg == "--open-tabs" {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { showTabsSheet = true }
                } else if arg == "--open-settings" {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { showSettingsSheet = true }
                } else if arg == "--open-inspector" {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { showSiteInspectorSheet = true }
                } else if arg == "--demo-start" {
                    let fresh = manager.newTab(isPrivate: false)
                    manager.tabs = [fresh]
                    manager.activeTabID = fresh.id
                    omniboxText = ""
                } else if arg == "--demo-tab-groups" {
                    Task { @MainActor in
                        let t1 = manager.activeTab
                        t1.load(URL(string: "https://en.wikipedia.org/wiki/Vienna")!)
                        let t2 = manager.newTab(url: URL(string: "https://wpt.fyi/")!, isPrivate: false)
                        let t3 = manager.newTab(url: URL(string: "https://developer.mozilla.org/")!, isPrivate: false)
                        manager.tabGroups.removeAll()
                        let g1 = manager.createTabGroup(name: "Research", color: .teal, assigning: t1)
                        manager.assignTab(t2, toGroup: g1.id)
                        _ = manager.createTabGroup(name: "Docs", color: .blue, assigning: t3)
                        manager.activeTabID = t1.id
                        try? await Task.sleep(nanoseconds: 3_600_000_000)
                        for t in manager.tabs { t.captureThumbnail() }
                        try? await Task.sleep(nanoseconds: 700_000_000)
                        showTabsSheet = true
                    }
                } else if arg == "--demo-offline" {
                    Task { @MainActor in
                        let t1 = manager.activeTab
                        t1.load(URL(string: "https://en.wikipedia.org/wiki/Vienna")!)
                        try? await Task.sleep(nanoseconds: 3_600_000_000)
                        manager.saveCurrentPageOffline { _ in
                            librarySegment = 1
                            showLibrarySheet = true
                        }
                    }
                } else if arg == "--demo-duo-vertical-rail" || arg == "--demo-duo-vertical-expanded" || arg == "--demo-duo-dock-hn" {
                    let isHN = (arg == "--demo-duo-dock-hn")
                    let expand = (arg == "--demo-duo-vertical-expanded")
                    manager.settings.verticalTabsMode = .auto
                    manager.settings.verticalTabsPreference = expand ? .expanded : .auto
                    Task { @MainActor in
                        let t1 = manager.newTab(url: URL(string: "https://en.wikipedia.org/wiki/Vienna")!, isPrivate: false)
                        manager.tabs = [t1]
                        let t2 = manager.newTab(url: URL(string: "https://news.ycombinator.com/")!, isPrivate: false)
                        let t3 = manager.newTab(url: URL(string: "https://developer.mozilla.org/")!, isPrivate: false)
                        let t4 = manager.newTab(url: URL(string: "https://wpt.fyi/")!, isPrivate: false)
                        manager.tabGroups.removeAll()
                        let g1 = manager.createTabGroup(name: "Research", color: .teal, assigning: t1)
                        manager.assignTab(t2, toGroup: g1.id)
                        _ = manager.createTabGroup(name: "Docs", color: .blue, assigning: t3)
                        t4.groupID = nil
                        let active = isHN ? t2 : t1
                        manager.activeTabID = active.id
                        omniboxText = active.url?.absoluteString ?? ""
                    }
                } else if arg == "--demo-scroll-tour" {
                    Task { @MainActor in
                        let tour: [(String, CGFloat, UInt64)] = [
                            ("https://news.ycombinator.com", 950, 3_600_000_000),
                            ("https://www.krone.at", 1250, 5_000_000_000),
                            ("https://kurier.at", 1200, 5_000_000_000),
                        ]
                        for (site, dist, loadWait) in tour {
                            omniboxText = site
                            manager.navigate(input: site)
                            try? await Task.sleep(nanoseconds: loadWait)
                            await manager.activeTab.smoothScroll(fromY: 0, toY: dist, duration: 2.6)
                            try? await Task.sleep(nanoseconds: 750_000_000)
                            await manager.activeTab.smoothScroll(fromY: dist, toY: 0, duration: 2.0)
                            try? await Task.sleep(nanoseconds: 900_000_000)
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showSiteInspectorSheet) {
            SiteInspectorSheet(
                manager: manager,
                tab: activeTab,
                onTranslate: {
                    showSiteInspectorSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        activeTab.extractTextForTranslation { extracted in
                            if let extracted, !extracted.isEmpty {
                                translateText = extracted
                                showTranslateSheet = true
                            } else {
                                manager.showToast("No readable text found to translate")
                            }
                        }
                    }
                },
                onClose: { showSiteInspectorSheet = false }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showTabsSheet) {
            TabsSwitcherSheet(manager: manager) {
                showTabsSheet = false
                omniboxText = manager.activeTab.url?.absoluteString ?? ""
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showLibrarySheet) {
            LibrarySheet(
                manager: manager,
                initialSegment: librarySegment,
                onOpen: { chosenURL in
                    showLibrarySheet = false
                    omniboxText = chosenURL.absoluteString
                    manager.loadURL(chosenURL)
                },
                onOpenOffline: { entry in
                    showLibrarySheet = false
                    omniboxText = entry.originalURLString
                    manager.openOfflinePage(entry)
                }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showSettingsSheet) {
            BrowserSettingsSheet(
                manager: manager,
                onOpenDevTools: {
                    showSettingsSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        showDevToolsSheet = true
                    }
                },
                onClose: { showSettingsSheet = false }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showDevToolsSheet) {
            OnDeviceDevToolsSheet {
                showDevToolsSheet = false
            }
            .preferredColorScheme(.dark)
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: Binding(
            get: { shareURL != nil },
            set: { if !$0 { shareURL = nil } }
        )) {
            if let shareURL {
                ShareSheetView(items: [shareURL])
                    .presentationDetents([.medium, .large])
            }
        }
        #if canImport(Translation)
        .translationPresentation(isPresented: $showTranslateSheet, text: translateText)
        #endif
    }
}

// Observes the active tab's @Published properties cleanly
private struct ActiveTabObservedView: View {
    @Environment(\.horizontalSizeClass) private var hSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject var manager: BrowserManager
    @ObservedObject var tab: BrowserTab
    @Binding var omniboxText: String
    var omniboxFocused: FocusState<Bool>.Binding
    @Binding var showTabsSheet: Bool
    @Binding var showLibrarySheet: Bool
    @Binding var librarySegment: Int
    @Binding var showSettingsSheet: Bool
    @Binding var showDevToolsSheet: Bool
    @Binding var showSiteInspectorSheet: Bool
    let onRequestTranslate: () -> Void
    @Binding var shareURL: URL?
    @State private var measuredSafeInsets: EdgeInsets = EdgeInsets()
    @State private var edgeSwipeDir: Int = 0 // -1 = back (left edge), +1 = forward (right edge)
    @State private var edgeSwipeProgress: CGFloat = 0
    @State private var edgeSwipeHapticFired: Bool = false

    private var accent: Color { tab.isPrivate ? BrowserTheme.purple : BrowserTheme.amber }
    private var useBottomOmnibox: Bool { hSizeClass == .compact && manager.settings.bottomAddressBar }
    private var showCollapsedTopBar: Bool {
        hSizeClass == .compact && !useBottomOmnibox && tab.isChromeCollapsed && !omniboxFocused.wrappedValue && tab.url != nil
    }
    private var activeThemeColor: PageThemeColor? {
        guard !tab.isPrivate, tab.url != nil else { return nil }
        return tab.themeColor
    }
    private var topChromeBg: Color {
        activeThemeColor?.color ?? BrowserTheme.surface
    }
    private var topChromeIsLight: Bool {
        activeThemeColor?.isLight ?? false
    }
    private var topChromeFG: Color {
        topChromeIsLight ? Color(red: 0x12 / 255.0, green: 0x12 / 255.0, blue: 0x14 / 255.0) : BrowserTheme.text
    }
    private var topChromePillBg: Color {
        if tab.isPrivate { return BrowserTheme.purple.opacity(0.14) }
        if activeThemeColor != nil {
            return topChromeIsLight ? Color.black.opacity(0.11) : Color.black.opacity(0.28)
        }
        return BrowserTheme.card
    }
    private var topChromeBorder: Color {
        if activeThemeColor != nil {
            return topChromeIsLight ? Color.black.opacity(0.16) : Color.white.opacity(0.18)
        }
        return BrowserTheme.border
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            // Paint root safe areas (including iPhone Duo side status-bar strip & landscape Dynamic Island)
            // with activeThemeColor so dark/light status-bar contrast is always crisp on every form factor!
            (activeThemeColor != nil ? topChromeBg : BrowserTheme.bg)
                .ignoresSafeArea()
                .animation(.easeInOut(duration: 0.24), value: activeThemeColor)

            // Measure true window safeAreaInsets (including iPhone Duo's 84pt trailing vertical status-bar strip)
            Color.clear
                .onGeometryChange(for: EdgeInsets.self) { proxy in
                    proxy.safeAreaInsets
                } action: { newInsets in
                    measuredSafeInsets = newInsets
                }
                .allowsHitTesting(false)

            GeometryReader { rootGeo in
                let trailingInset = measuredSafeInsets.trailing
                let leadingInset = measuredSafeInsets.leading
                let totalWindowWidth = rootGeo.size.width + leadingInset
                let totalWindowHeight = rootGeo.size.height + measuredSafeInsets.top + measuredSafeInsets.bottom
                let verticalLayout = VerticalTabsLayout.resolve(
                    mode: manager.settings.verticalTabsMode,
                    windowWidth: totalWindowWidth,
                    windowHeight: totalWindowHeight,
                    leadingSafeArea: leadingInset,
                    trailingSafeArea: trailingInset,
                    preference: manager.settings.verticalTabsPreference
                )
                let showLeftSidebar = verticalLayout.isVisible && !verticalLayout.isDuoTrailingDock
                let overlayExpandedSidebar = showLeftSidebar && verticalLayout.isExpanded && totalWindowWidth < 580
                let showSidebarButton = !verticalLayout.isVisible && totalWindowWidth >= 455

                ZStack(alignment: .leading) {
                    HStack(spacing: 0) {
                        if showLeftSidebar && !overlayExpandedSidebar {
                            VerticalTabsSidebar(
                                manager: manager,
                                isExpanded: verticalLayout.isExpanded,
                                sidebarWidth: verticalLayout.width,
                                showSplitButton: hSizeClass == .regular,
                                onSelectTab: { chosen in
                                    manager.activeTabID = chosen.id
                                    omniboxText = chosen.url?.absoluteString ?? ""
                                },
                                onToggleExpand: {
                                    withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                                        manager.settings.verticalTabsPreference = verticalLayout.isExpanded ? .compact : .expanded
                                    }
                                },
                                onNewTab: { isPrivate in
                                    _ = manager.newTab(isPrivate: isPrivate)
                                    omniboxText = ""
                                }
                            )
                            .transition(.move(edge: .leading))

                            Rectangle()
                                .fill(BrowserTheme.border)
                                .frame(width: 1)
                                .ignoresSafeArea(edges: [.top, .bottom])
                        } else if overlayExpandedSidebar {
                            // Keep a 56pt spacer while the 218pt drawer slides over the left edge
                            // so the underlying web viewport never reflows or flashes.
                            Color.clear.frame(width: 56)
                        }

                        VStack(spacing: 0) {
                        // Main Content Viewport + Top Chrome in a zero-resize ZStack so collapsing the omnibox
                        // NEVER resizes CWKWebView's Metal/IOSurface swapchain mid-scroll (0 black flash, locked 60fps).
                        if hSizeClass == .compact && !useBottomOmnibox && !manager.settings.engineCompareSplitMode && tab.url != nil {
                            GeometryReader { geo in
                                let expandedH: CGFloat = 54
                                let collapsedH: CGFloat = 26
                                ZStack(alignment: .top) {
                                    // Constant-height CWKWebView glides smoothly by 28pt on GPU with zero surface reallocation!
                                    BrowserEngineContainer(view: tab.containerView)
                                        .id(tab.id)
                                        .frame(width: geo.size.width, height: geo.size.height - collapsedH)
                                        .offset(y: showCollapsedTopBar ? collapsedH : expandedH)
                                        .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                                        .clipped()
                                        .animation(.easeInOut(duration: 0.22), value: showCollapsedTopBar)

                                    // Top safe-area + collapsible omnibox cleanly clipped with zero text overlap
                                    VStack(spacing: 0) {
                                        ZStack {
                                            omniboxBar(showSidebarToggle: showSidebarButton, verticalLayout: verticalLayout, totalWindowWidth: totalWindowWidth)
                                                .frame(height: expandedH)
                                                .opacity(showCollapsedTopBar ? 0 : 1)
                                                .allowsHitTesting(!showCollapsedTopBar)

                                            collapsedTopDomainBar
                                                .frame(height: collapsedH)
                                                .opacity(showCollapsedTopBar ? 1 : 0)
                                                .allowsHitTesting(showCollapsedTopBar)
                                        }
                                        .frame(height: showCollapsedTopBar ? collapsedH : expandedH)
                                        .clipped()

                                        progressDivider
                                    }
                                    .background(topChromeBg.ignoresSafeArea(edges: showLeftSidebar ? [.top, .trailing] : [.top, .horizontal]))
                                    .animation(.easeInOut(duration: 0.24), value: activeThemeColor)
                                    .animation(.easeInOut(duration: 0.22), value: showCollapsedTopBar)

                                    if omniboxFocused.wrappedValue {
                                        autocompleteList
                                            .padding(.top, expandedH)
                                    }
                                }
                                .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            // Top safe-area + iPad Tab Strip (hidden when Vertical Tabs are active) + Top Omnibox
                            VStack(spacing: 0) {
                                if hSizeClass == .regular && !verticalLayout.isVisible {
                                    iPadTabStrip
                                    Rectangle().fill(topChromeBorder).frame(height: 1)
                                }

                                if !useBottomOmnibox {
                                    omniboxBar(showSidebarToggle: showSidebarButton, verticalLayout: verticalLayout, totalWindowWidth: totalWindowWidth)
                                    progressDivider
                                } else if hSizeClass != .regular {
                                    // Keep a 1pt anchor so the iOS status bar safe area still receives the dynamic theme-color tint.
                                    Color.clear.frame(height: 1)
                                }
                            }
                            .background(topChromeBg.ignoresSafeArea(edges: showLeftSidebar ? [.top, .trailing] : [.top, .horizontal]))
                            .animation(.easeInOut(duration: 0.24), value: activeThemeColor)

                            if !useBottomOmnibox && omniboxFocused.wrappedValue {
                                autocompleteList
                            }

                            // Process-isolated crash banner if WebContent ever terminates
                            if let notice = tab.crashNotice {
                                HStack(spacing: 8) {
                                    Image(systemName: "bolt.trianglebadge.exclamationmark.fill")
                                        .foregroundStyle(BrowserTheme.amber)
                                    Text(notice)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(BrowserTheme.text)
                                    Spacer()
                                    Button("Reload") { tab.reload() }
                                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                                        .foregroundStyle(BrowserTheme.amber)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(BrowserTheme.card)
                            }

                            // Main Content Viewport: Engine Compare Split, iPad 2-Tab Split, or Single Tab
                            if manager.settings.engineCompareSplitMode {
                                engineCompareSplitViewport
                            } else if hSizeClass == .regular, manager.isSplitViewActive, let secondary = manager.splitSecondaryTab {
                                iPadTwoTabSplitViewport(leftTab: manager.activeTab, rightTab: secondary)
                            } else if tab.url != nil {
                                BrowserEngineContainer(view: tab.containerView)
                                    .id(tab.id)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                            } else {
                                startPage
                            }
                        }

                        // Bottom Omnibox (optional one-handed iPhone reachability)
                        if useBottomOmnibox {
                            if omniboxFocused.wrappedValue {
                                autocompleteList
                            }
                            progressDivider
                            omniboxBar(showSidebarToggle: showSidebarButton, verticalLayout: verticalLayout, totalWindowWidth: totalWindowWidth)
                        }

                        // Bottom Browser Navigation Bar
                        // Bottom Browser Navigation Bar (hidden on iPhone Duo Cover — controls move into Safari-style right column so the page runs edge-to-edge!)
                        if !verticalLayout.isDuoTrailingDock {
                            Rectangle().fill(BrowserTheme.border).frame(height: 1)
                            HStack(spacing: 0) {
                                navButton("chevron.backward", enabled: tab.canGoBack) { manager.goBackActive() }
                                navButton("chevron.forward", enabled: tab.canGoForward) { manager.goForwardActive() }

                                // Share
                                navButton("square.and.arrow.up", enabled: tab.url != nil) {
                                    if let u = tab.url { shareURL = u }
                                }

                                // Bookmarks & History
                                navButton("book", enabled: true) {
                                    showLibrarySheet = true
                                }

                                // Tab Switcher Pill
                                Button {
                                    tab.captureThumbnail()
                                    showTabsSheet = true
                                } label: {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 6)
                                            .stroke(accent, lineWidth: 1.5)
                                            .frame(width: 24, height: 24)
                                        Text("\(manager.tabs.count)")
                                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                                            .foregroundStyle(accent)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                }
                                .accessibilityLabel("Tabs (\(manager.tabs.count))")

                                // Overflow Menu
                                Menu {
                                    browserOverflowMenuContent(
                                        verticalLayout: verticalLayout,
                                        showLeftSidebar: showLeftSidebar,
                                        totalWindowWidth: totalWindowWidth
                                    )
                                } label: {
                                    Image(systemName: "ellipsis.circle")
                                        .font(.system(size: 17, weight: .semibold))
                                        .foregroundStyle(BrowserTheme.text)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 6)
                                }
                                .accessibilityLabel("Browser Menu")
                            }
                            .frame(height: 36)
                            .padding(.vertical, 6)
                            .background(BrowserTheme.surface.ignoresSafeArea(edges: showLeftSidebar ? [.bottom, .trailing] : [.bottom, .horizontal]))
                            .environment(\.colorScheme, .dark)
                            .gesture(
                                DragGesture(minimumDistance: 28, coordinateSpace: .local)
                                    .onEnded { value in
                                        guard abs(value.translation.width) > abs(value.translation.height) * 1.4 else { return }
                                        if value.translation.width < -36 {
                                            _ = manager.switchTab(offset: 1)
                                        } else if value.translation.width > 36 {
                                            _ = manager.switchTab(offset: -1)
                                        }
                                    }
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .ignoresSafeArea(edges: verticalLayout.isDuoTrailingDock ? [.bottom] : [])

                        if case .duoTrailingDock(let dockWidth) = verticalLayout {
                            DuoRightVerticalTabsDock(
                                manager: manager,
                                activeTab: tab,
                                dockWidth: dockWidth,
                                topSafeInset: measuredSafeInsets.top,
                                isLightBackdrop: topChromeIsLight,
                                hasThemeColor: activeThemeColor != nil,
                                onSelectTab: { chosen in
                                    manager.activeTabID = chosen.id
                                    omniboxText = chosen.url?.absoluteString ?? ""
                                },
                                onNewTab: { isPrivate in
                                    _ = manager.newTab(isPrivate: isPrivate)
                                    omniboxText = ""
                                },
                                onOpenLibrary: {
                                    showLibrarySheet = true
                                },
                                onOpenAllTabs: {
                                    tab.captureThumbnail()
                                    showTabsSheet = true
                                },
                                menuContent: {
                                    browserOverflowMenuContent(
                                        verticalLayout: verticalLayout,
                                        showLeftSidebar: showLeftSidebar,
                                        totalWindowWidth: totalWindowWidth
                                    )
                                }
                            )
                            .ignoresSafeArea(edges: [.bottom])
                            .transition(.move(edge: .trailing))
                        }
                    }
                    .padding(.trailing, verticalLayout.isDuoTrailingDock ? 0 : trailingInset)

                    if overlayExpandedSidebar {
                        Color.black.opacity(0.38)
                            .ignoresSafeArea()
                            .onTapGesture {
                                withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                                    manager.settings.verticalTabsPreference = .compact
                                }
                            }
                            .transition(.opacity)

                        HStack(spacing: 0) {
                            VerticalTabsSidebar(
                                manager: manager,
                                isExpanded: true,
                                sidebarWidth: 218,
                                showSplitButton: false,
                                onSelectTab: { chosen in
                                    manager.activeTabID = chosen.id
                                    omniboxText = chosen.url?.absoluteString ?? ""
                                    withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                                        manager.settings.verticalTabsPreference = .compact
                                    }
                                },
                                onToggleExpand: {
                                    withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                                        manager.settings.verticalTabsPreference = .compact
                                    }
                                },
                                onNewTab: { isPrivate in
                                    _ = manager.newTab(isPrivate: isPrivate)
                                    omniboxText = ""
                                    withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                                        manager.settings.verticalTabsPreference = .compact
                                    }
                                }
                            )
                            Rectangle()
                                .fill(BrowserTheme.amber.opacity(0.35))
                                .frame(width: 1)
                                .ignoresSafeArea(edges: [.top, .bottom])
                        }
                        .shadow(color: .black.opacity(0.55), radius: 22, x: 8, y: 0)
                        .transition(.move(edge: .leading))
                    }
                }
                .animation(.spring(response: 0.26, dampingFraction: 0.86), value: verticalLayout)
            }
            .ignoresSafeArea(edges: .trailing)

            // Hardware Keyboard Shortcuts (iPad Magic Keyboard / External Keyboards)
            keyboardShortcutsBar
                .frame(width: 0, height: 0)
                .opacity(0.001)
                .accessibilityHidden(true)

            // Ephemeral toast
            if let toast = manager.statusToast {
                Text(toast)
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(BrowserTheme.bg)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(accent)
                    .clipShape(Capsule())
                    .shadow(color: .black.opacity(0.45), radius: 10, y: 4)
                    .padding(.bottom, 64)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // Interactive Edge-Swipe Back / Forward floating chevron indicator
            if edgeSwipeDir != 0 && edgeSwipeProgress > 0.05 {
                HStack {
                    if edgeSwipeDir == 1 { Spacer() }
                    Image(systemName: edgeSwipeDir == -1 ? "chevron.backward" : "chevron.forward")
                        .font(.system(size: 16, weight: .black))
                        .foregroundStyle(edgeSwipeProgress >= 1.0 ? BrowserTheme.bg : BrowserTheme.text)
                        .frame(width: 42, height: 42)
                        .background(edgeSwipeProgress >= 1.0 ? accent : BrowserTheme.card.opacity(0.92))
                        .overlay(Circle().stroke(accent.opacity(0.75), lineWidth: 1.5))
                        .clipShape(Circle())
                        .shadow(color: .black.opacity(0.35), radius: 10, y: 3)
                        .scaleEffect(0.78 + 0.28 * min(edgeSwipeProgress, 1.0))
                        .padding(.horizontal, 14)
                    if edgeSwipeDir == -1 { Spacer() }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .allowsHitTesting(false)
                .transition(.opacity)
            }

            // Opaque App Switcher Privacy Veil & Face ID / Passcode Lock for Private Tabs
            if manager.shouldShowPrivacyVeil(scenePhase: scenePhase) {
                PrivateBrowsingLockVeil(
                    biometricLabel: manager.biometricLabel,
                    biometricSymbol: manager.biometricSymbol,
                    isInteractiveUnlock: scenePhase == .active && manager.isPrivateSessionLocked,
                    isAuthenticating: manager.isAuthenticatingPrivateUnlock,
                    onUnlock: { manager.unlockPrivateSession() },
                    onSwitchToNormal: {
                        let normal = manager.switchToNormalTabOrCreate()
                        omniboxText = normal.url?.absoluteString ?? ""
                    }
                )
                .ignoresSafeArea()
                .transition(.opacity)
                .zIndex(999)
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            manager.handleScenePhaseChange(newPhase)
            if newPhase == .active && manager.isPrivateSessionLocked && manager.isDisplayingPrivateTab {
                manager.unlockPrivateSession()
            }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 16, coordinateSpace: .global)
                .onChanged { value in
                    guard tab.url != nil, !omniboxFocused.wrappedValue else { return }
                    let startX = value.startLocation.x
                    let screenW = UIScreen.main.bounds.width
                    let dx = value.translation.width
                    let dy = value.translation.height
                    guard abs(dx) > abs(dy) * 1.35 else { return }
                    if startX <= 26 && dx > 12 && tab.canGoBack {
                        let p = min(max((dx - 12) / 76.0, 0), 1.15)
                        edgeSwipeDir = -1
                        edgeSwipeProgress = p
                        if p >= 1.0 && !edgeSwipeHapticFired {
                            edgeSwipeHapticFired = true
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        }
                    } else if startX >= (screenW - 26) && dx < -12 && tab.canGoForward {
                        let p = min(max((-dx - 12) / 76.0, 0), 1.15)
                        edgeSwipeDir = 1
                        edgeSwipeProgress = p
                        if p >= 1.0 && !edgeSwipeHapticFired {
                            edgeSwipeHapticFired = true
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        }
                    }
                }
                .onEnded { _ in
                    let dir = edgeSwipeDir
                    let committed = edgeSwipeProgress >= 1.0
                    withAnimation(.easeOut(duration: 0.16)) {
                        edgeSwipeDir = 0
                        edgeSwipeProgress = 0
                        edgeSwipeHapticFired = false
                    }
                    if committed {
                        if dir == -1 && tab.canGoBack {
                            manager.goBackActive()
                        } else if dir == 1 && tab.canGoForward {
                            manager.goForwardActive()
                        }
                    }
                }
        )
        .preferredColorScheme(topChromeIsLight ? .light : .dark)
        .confirmationDialog(
            tab.contextMenuTarget?.title ?? "Link Actions",
            isPresented: Binding(
                get: { tab.contextMenuTarget != nil },
                set: { if !$0 { tab.contextMenuTarget = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let target = tab.contextMenuTarget {
                if let linkURL = target.linkURL {
                    Button("Open in New Tab") {
                        _ = manager.newTab(url: linkURL, isPrivate: tab.isPrivate)
                    }
                    Button("Open in New Private Tab") {
                        _ = manager.newTab(url: linkURL, isPrivate: true)
                    }
                    Button("Copy Link") {
                        UIPasteboard.general.string = linkURL.absoluteString
                        manager.showToast("Copied link")
                    }
                    Button("Share Link…") {
                        shareURL = linkURL
                    }
                }
                if let imgURL = target.imageURL {
                    Button("Open Image in New Tab") {
                        _ = manager.newTab(url: imgURL, isPrivate: tab.isPrivate)
                    }
                    Button("Download Image to Files") {
                        manager.downloadResourceToFiles(from: imgURL)
                    }
                    Button("Copy Image URL") {
                        UIPasteboard.general.string = imgURL.absoluteString
                        manager.showToast("Copied image URL")
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
        }
        .onChange(of: tab.url) { _, newURL in
            if !omniboxFocused.wrappedValue {
                omniboxText = newURL?.absoluteString ?? ""
            }
        }
        .onChange(of: manager.activeTabID) { _, _ in
            omniboxText = manager.focusedTab.url?.absoluteString ?? ""
        }
        .onChange(of: manager.focusedSplitPane) { _, _ in
            omniboxText = manager.focusedTab.url?.absoluteString ?? ""
        }
    }

    @ViewBuilder
    private func browserOverflowMenuContent(
        verticalLayout: VerticalTabsLayout,
        showLeftSidebar: Bool,
        totalWindowWidth: CGFloat
    ) -> some View {
        if tab.url != nil {
            Button {
                manager.toggleCurrentBookmark()
            } label: {
                Label(
                    manager.isBookmarked(tab.url) ? "Remove Bookmark" : "Add Bookmark",
                    systemImage: manager.isBookmarked(tab.url) ? "star.slash" : "star"
                )
            }
            if let u = tab.url {
                Button {
                    shareURL = u
                } label: {
                    Label("Share Page…", systemImage: "square.and.arrow.up")
                }
            }
            Button {
                tab.presentFindInPage()
            } label: {
                Label("Find in Page", systemImage: "magnifyingglass")
            }
            Button {
                tab.toggleDesktopMode()
            } label: {
                Label(
                    tab.isDesktopMode ? "Request Mobile Site" : "Request Desktop Site",
                    systemImage: tab.isDesktopMode ? "iphone" : "desktopcomputer"
                )
            }
            Button {
                tab.toggleReaderMode()
            } label: {
                Label(
                    tab.isReaderMode ? "Exit Reader Mode" : "Reader Mode",
                    systemImage: "doc.plaintext"
                )
            }
            Button {
                tab.toggleDarkWebMode()
            } label: {
                Label(
                    tab.isDarkWebMode ? "Disable Dark Web" : "Dark Web Mode",
                    systemImage: tab.isDarkWebMode ? "sun.max" : "moon.fill"
                )
            }
            Button {
                manager.saveCurrentPageAsPDF()
            } label: {
                Label("Save Page as PDF", systemImage: "doc.richtext")
            }
            Button {
                manager.saveCurrentPageOffline()
            } label: {
                Label("Save Offline (Reading List)", systemImage: "arrow.down.doc")
            }
            Button {
                onRequestTranslate()
            } label: {
                Label("Translate Page (On-Device)", systemImage: "translate")
            }
            Button {
                tab.printCurrentPage()
            } label: {
                Label("Print Page…", systemImage: "printer")
            }
            Divider()
        }
        Button {
            withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                if verticalLayout.isVisible {
                    manager.settings.verticalTabsMode = .off
                } else {
                    manager.settings.verticalTabsMode = totalWindowWidth >= 455 ? .auto : .always
                    manager.settings.verticalTabsPreference = .expanded
                }
            }
        } label: {
            Label(
                verticalLayout.isVisible ? "Hide Side Rail / Vertical Tabs" : "Show Side Rail / Vertical Tabs",
                systemImage: "sidebar.left"
            )
        }
        if showLeftSidebar {
            Button {
                withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                    manager.settings.verticalTabsPreference = verticalLayout.isExpanded ? .compact : .expanded
                }
            } label: {
                Label(
                    verticalLayout.isExpanded ? "Compact Tab Rail" : "Expand Vertical Tabs",
                    systemImage: verticalLayout.isExpanded ? "arrow.right.to.line.compact" : "arrow.left.to.line.compact"
                )
            }
        }
        if !manager.recentlyClosedTabs.isEmpty {
            Button {
                if let reopened = manager.reopenLastClosedTab() {
                    omniboxText = reopened.url?.absoluteString ?? ""
                }
            } label: {
                Label("Reopen Closed Tab", systemImage: "arrow.uturn.backward")
            }
        }
        Button {
            _ = manager.newTab(isPrivate: false)
            omniboxText = ""
        } label: {
            Label("New Tab", systemImage: "plus.square")
        }
        Button {
            _ = manager.newTab(isPrivate: true)
            omniboxText = ""
        } label: {
            Label("New Private Tab", systemImage: "eye.slash")
        }
        Divider()
        if manager.settings.developerToolsOptIn {
            Button {
                showDevToolsSheet = true
            } label: {
                Label("On-Device DevTools (CDP)", systemImage: "terminal")
            }
        }
        Button {
            showSettingsSheet = true
        } label: {
            Label("Settings & Privacy", systemImage: "gearshape")
        }
    }

    private var collapsedTopDomainBar: some View {
        Button {
            tab.isChromeCollapsed = false
        } label: {
            HStack(spacing: 5) {
                if tab.url?.scheme == "https" {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(topChromeFG.opacity(0.75))
                }
                Text(tab.url?.host ?? tab.title)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(topChromeFG)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Expand address bar")
    }

    private func omniboxBar(
        showSidebarToggle: Bool,
        verticalLayout: VerticalTabsLayout,
        totalWindowWidth: CGFloat
    ) -> some View {
        HStack(spacing: 8) {
            if showSidebarToggle {
                Button {
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                        if verticalLayout.isVisible {
                            manager.settings.verticalTabsPreference = verticalLayout.isExpanded ? .compact : .expanded
                        } else {
                            manager.settings.verticalTabsMode = totalWindowWidth >= 455 ? .auto : .always
                            manager.settings.verticalTabsPreference = .expanded
                        }
                    }
                } label: {
                    Image(systemName: "sidebar.left")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(
                            useBottomOmnibox
                                ? (verticalLayout.isExpanded ? accent : BrowserTheme.dim)
                                : (activeThemeColor != nil ? topChromeFG : (verticalLayout.isExpanded ? accent : BrowserTheme.dim))
                        )
                        .frame(width: 30, height: 34)
                        .background(useBottomOmnibox ? BrowserTheme.card : topChromePillBg)
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(useBottomOmnibox ? BrowserTheme.border : topChromeBorder, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                }
                .accessibilityLabel(verticalLayout.isExpanded ? "Collapse Vertical Tabs" : "Expand Vertical Tabs")
            }

            HStack(spacing: 8) {
                Button {
                    if tab.url != nil {
                        showSiteInspectorSheet = true
                    }
                } label: {
                    if tab.isPrivate {
                        Image(systemName: "eye.slash.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(BrowserTheme.purple)
                    } else if tab.url?.scheme == "https" {
                        Image(systemName: manager.settings.adBlockerEnabled ? "lock.shield.fill" : "lock.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(
                                (!useBottomOmnibox && topChromeIsLight)
                                    ? Color(red: 0x15 / 255.0, green: 0x80 / 255.0, blue: 0x3D / 255.0)
                                    : BrowserTheme.green
                            )
                    } else if tab.url != nil {
                        Image(systemName: "info.circle")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(BrowserTheme.amber)
                    } else {
                        Image(systemName: "magnifyingglass")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(BrowserTheme.amber)
                    }
                }
                .accessibilityLabel("Site Security & Privacy Inspector")

                TextField("Search \(manager.settings.searchEngine.displayName) or enter URL", text: $omniboxText)
                    .font(.system(.subheadline, design: .monospaced))
                    .foregroundStyle(useBottomOmnibox ? BrowserTheme.text : topChromeFG)
                    .tint(useBottomOmnibox ? accent : (topChromeIsLight ? Color.black : accent))
                    .focused(omniboxFocused)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .keyboardType(.webSearch)
                    .submitLabel(.go)
                    .onSubmit {
                        omniboxFocused.wrappedValue = false
                        manager.navigate(input: omniboxText)
                    }

                if !omniboxText.isEmpty && omniboxFocused.wrappedValue {
                    Button {
                        omniboxText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(useBottomOmnibox ? BrowserTheme.dim : topChromeFG.opacity(0.65))
                    }
                } else if tab.url != nil {
                    Button {
                        if tab.isLoading { manager.stopActive() } else { manager.reloadActive() }
                    } label: {
                        Image(systemName: tab.isLoading ? "xmark" : "arrow.clockwise")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(useBottomOmnibox ? accent : (activeThemeColor != nil ? topChromeFG : accent))
                    }
                    .accessibilityLabel(tab.isLoading ? "Stop" : "Reload")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(useBottomOmnibox ? (tab.isPrivate ? BrowserTheme.purple.opacity(0.14) : BrowserTheme.card) : topChromePillBg)
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(omniboxFocused.wrappedValue ? (topChromeIsLight && !useBottomOmnibox ? Color.black.opacity(0.45) : accent) : (useBottomOmnibox ? BrowserTheme.border : topChromeBorder), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 7)
        .background(useBottomOmnibox ? BrowserTheme.surface : Color.clear)
        .simultaneousGesture(
            DragGesture(minimumDistance: 24, coordinateSpace: .local)
                .onEnded { value in
                    guard !omniboxFocused.wrappedValue,
                          abs(value.translation.width) > abs(value.translation.height) * 1.4 else { return }
                    if value.translation.width < -34 {
                        _ = manager.switchTab(offset: 1)
                    } else if value.translation.width > 34 {
                        _ = manager.switchTab(offset: -1)
                    }
                }
        )
    }

    @ViewBuilder
    private var progressDivider: some View {
        if tab.isLoading {
            ProgressView(value: max(0.08, min(tab.estimatedProgress, 1.0)))
                .progressViewStyle(.linear)
                .tint((!useBottomOmnibox && activeThemeColor != nil) ? topChromeFG : accent)
                .frame(height: 2)
        } else if useBottomOmnibox || activeThemeColor == nil {
            Rectangle()
                .fill(BrowserTheme.border)
                .frame(height: 1)
        }
    }

    @ViewBuilder
    private var autocompleteList: some View {
        let items = manager.suggestions(for: omniboxText)
        if !items.isEmpty {
            VStack(spacing: 0) {
                ForEach(items) { item in
                    Button {
                        omniboxFocused.wrappedValue = false
                        omniboxText = item.urlString
                        if let u = URL(string: item.urlString) {
                            manager.loadURL(u)
                        }
                    } label: {
                        HStack(spacing: 10) {
                            Text(item.kind.rawValue)
                                .font(.system(size: 9, weight: .heavy, design: .monospaced))
                                .foregroundStyle(item.kind == .bookmark ? BrowserTheme.bg : accent)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(item.kind == .bookmark ? accent : accent.opacity(0.16))
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.title)
                                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(BrowserTheme.text)
                                    .lineLimit(1)
                                Text(item.subtitle)
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(BrowserTheme.dim)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Image(systemName: "arrow.up.left")
                                .font(.caption2)
                                .foregroundStyle(BrowserTheme.dim)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(BrowserTheme.surface)
                    }
                    Rectangle().fill(BrowserTheme.border).frame(height: 1)
                }
            }
        }
    }

    private var keyboardShortcutsBar: some View {
        Group {
            Button("") { _ = manager.newTab(isPrivate: false); omniboxText = ""; omniboxFocused.wrappedValue = true }
                .keyboardShortcut("t", modifiers: .command)
            Button("") { _ = manager.newTab(isPrivate: true); omniboxText = ""; omniboxFocused.wrappedValue = true }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            Button("") { manager.closeTab(manager.focusedTab); omniboxText = manager.focusedTab.url?.absoluteString ?? "" }
                .keyboardShortcut("w", modifiers: .command)
            Button("") { omniboxFocused.wrappedValue = true }
                .keyboardShortcut("l", modifiers: .command)
            Button("") { manager.reloadActive() }
                .keyboardShortcut("r", modifiers: .command)
            Button("") { manager.goBackActive() }
                .keyboardShortcut("[", modifiers: .command)
            Button("") { manager.goForwardActive() }
                .keyboardShortcut("]", modifiers: .command)
            Button("") { tab.presentFindInPage() }
                .keyboardShortcut("f", modifiers: .command)
            Button("") {
                if let reopened = manager.reopenLastClosedTab() {
                    omniboxText = reopened.url?.absoluteString ?? ""
                }
            }
                .keyboardShortcut("t", modifiers: [.command, .shift])
            Button("") { tab.stepPageZoom(by: 0.15) }
                .keyboardShortcut("+", modifiers: .command)
            Button("") { tab.stepPageZoom(by: -0.15) }
                .keyboardShortcut("-", modifiers: .command)
            Button("") { tab.setPageZoom(1.0) }
                .keyboardShortcut("0", modifiers: .command)
            Button("") { if tab.url != nil { tab.printCurrentPage() } }
                .keyboardShortcut("p", modifiers: .command)
            Button("") { manager.toggleIPadSplitView() }
                .keyboardShortcut("\\", modifiers: .command)
            Button("") {
                withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                    manager.settings.verticalTabsMode = (manager.settings.verticalTabsMode == .off) ? .always : .off
                }
            }
                .keyboardShortcut("s", modifiers: [.command, .shift])
            Button("") { showSettingsSheet = true }
                .keyboardShortcut(",", modifiers: .command)
        }
    }

    @ViewBuilder
    private var engineCompareSplitViewport: some View {
        let blinkPane = manager.compareBlinkTab
        let webkitPane = manager.compareWebKitTab
        if blinkPane.url == nil && webkitPane.url == nil {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "rectangle.split.2x1.fill")
                        .foregroundStyle(BrowserTheme.amber)
                    Text("ENGINE COMPARE SPLIT VIEW · ENTER ANY SINGLE URL TO LOAD BLINK vs WEBKIT SIDE BY SIDE")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(BrowserTheme.amber)
                        .lineLimit(1)
                    Spacer()
                    Button("Exit") { manager.setEngineCompareSplitMode(false) }
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(BrowserTheme.dim)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(BrowserTheme.amber.opacity(0.10))
                Rectangle().fill(BrowserTheme.border).frame(height: 1)
                startPage
            }
        } else if hSizeClass == .regular {
            HStack(spacing: 0) {
                EngineComparePaneView(
                    tab: blinkPane,
                    badge: "BLINK \(CWKRuntime.chromiumVersion.prefix(3)) · CWKWebView",
                    badgeColor: BrowserTheme.amber,
                    onCloseCompare: { manager.setEngineCompareSplitMode(false) }
                )
                Rectangle().fill(BrowserTheme.amber.opacity(0.55)).frame(width: 2)
                EngineComparePaneView(
                    tab: webkitPane,
                    badge: "APPLE WEBKIT · WKWebView",
                    badgeColor: Color(red: 0x60 / 255.0, green: 0xA5 / 255.0, blue: 0xFA / 255.0),
                    onCloseCompare: nil
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 0) {
                EngineComparePaneView(
                    tab: blinkPane,
                    badge: "BLINK \(CWKRuntime.chromiumVersion.prefix(3)) · CWKWebView",
                    badgeColor: BrowserTheme.amber,
                    onCloseCompare: { manager.setEngineCompareSplitMode(false) }
                )
                Rectangle().fill(BrowserTheme.amber.opacity(0.55)).frame(height: 2)
                EngineComparePaneView(
                    tab: webkitPane,
                    badge: "APPLE WEBKIT · WKWebView",
                    badgeColor: Color(red: 0x60 / 255.0, green: 0xA5 / 255.0, blue: 0xFA / 255.0),
                    onCloseCompare: nil
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func iPadTwoTabSplitViewport(leftTab: BrowserTab, rightTab: BrowserTab) -> some View {
        HStack(spacing: 0) {
            iPadSplitPane(paneIndex: 0, paneTab: leftTab)
            Rectangle().fill(BrowserTheme.border).frame(width: 2)
            iPadSplitPane(paneIndex: 1, paneTab: rightTab)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func iPadSplitPane(paneIndex: Int, paneTab: BrowserTab) -> some View {
        let isFocused = manager.focusedSplitPane == paneIndex
        let paneAccent = paneTab.isPrivate ? BrowserTheme.purple : BrowserTheme.amber
        return VStack(spacing: 0) {
            HStack(spacing: 6) {
                Circle()
                    .fill(isFocused ? paneAccent : BrowserTheme.dim.opacity(0.35))
                    .frame(width: 7, height: 7)
                Text(paneTab.title.isEmpty ? "Start Page" : paneTab.title)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(isFocused ? BrowserTheme.text : BrowserTheme.dim)
                    .lineLimit(1)
                Spacer()
                Text(paneTab.url?.host ?? "NEW TAB")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(BrowserTheme.dim)
                    .lineLimit(1)
                if paneIndex == 1 {
                    Button {
                        manager.toggleIPadSplitView()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(BrowserTheme.dim)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(isFocused ? paneAccent.opacity(0.12) : BrowserTheme.surface)
            .onTapGesture {
                manager.focusedSplitPane = paneIndex
                omniboxText = paneTab.url?.absoluteString ?? ""
            }
            Rectangle().fill(isFocused ? paneAccent : BrowserTheme.border).frame(height: 1)

            if paneTab.url != nil {
                BrowserEngineContainer(view: paneTab.containerView)
                    .id(paneTab.id)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .simultaneousGesture(TapGesture().onEnded {
                        if manager.focusedSplitPane != paneIndex {
                            manager.focusedSplitPane = paneIndex
                            omniboxText = paneTab.url?.absoluteString ?? ""
                        }
                    })
            } else {
                startPage
                    .simultaneousGesture(TapGesture().onEnded {
                        manager.focusedSplitPane = paneIndex
                    })
            }
        }
    }

    private var iPadTabStrip: some View {
        HStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(manager.tabs) { t in
                        let selected = t.id == manager.activeTabID
                        let tabAccent = t.isPrivate ? BrowserTheme.purple : BrowserTheme.amber
                        HStack(spacing: 6) {
                            Image(systemName: t.isPrivate ? "eye.slash.fill" : "globe")
                                .font(.system(size: 10))
                                .foregroundStyle(selected ? tabAccent : BrowserTheme.dim)
                            Text(t.title.isEmpty ? "Start Page" : t.title)
                                .font(.system(size: 11, weight: selected ? .bold : .regular, design: .monospaced))
                                .foregroundStyle(selected ? BrowserTheme.text : BrowserTheme.dim)
                                .lineLimit(1)
                                .frame(maxWidth: 160, alignment: .leading)
                            Button {
                                manager.closeTab(t)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(BrowserTheme.dim)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(selected ? BrowserTheme.card : BrowserTheme.bg)
                        .overlay(
                            RoundedRectangle(cornerRadius: 7)
                                .stroke(selected ? tabAccent : BrowserTheme.border, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                        .onTapGesture {
                            manager.activeTabID = t.id
                            omniboxText = t.url?.absoluteString ?? ""
                        }
                    }
                }
                .padding(.leading, 12)
            }
            Button {
                manager.toggleIPadSplitView()
            } label: {
                Image(systemName: (manager.isSplitViewActive || manager.settings.engineCompareSplitMode) ? "rectangle.split.2x1.fill" : "rectangle.split.2x1")
                    .font(.caption.weight(.bold))
                    .foregroundStyle((manager.isSplitViewActive || manager.settings.engineCompareSplitMode) ? BrowserTheme.bg : BrowserTheme.amber)
                    .padding(7)
                    .background((manager.isSplitViewActive || manager.settings.engineCompareSplitMode) ? BrowserTheme.amber : BrowserTheme.card)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .accessibilityLabel("iPad Split View")
            Button {
                _ = manager.newTab(isPrivate: false)
                omniboxText = ""
            } label: {
                Image(systemName: "plus")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(BrowserTheme.amber)
                    .padding(7)
                    .background(BrowserTheme.card)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            Button {
                _ = manager.newTab(isPrivate: true)
                omniboxText = ""
            } label: {
                Image(systemName: "eye.slash")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(BrowserTheme.purple)
                    .padding(7)
                    .background(BrowserTheme.purple.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .padding(.trailing, 12)
        }
        .padding(.vertical, 6)
        .background(Color.clear)
    }

    private func navButton(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(enabled ? BrowserTheme.text : BrowserTheme.dim.opacity(0.32))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .disabled(!enabled)
    }

    private var startPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Hero Engine Card
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(tab.isPrivate ? "PRIVATE BROWSING" : "RUNUNTIL // BROWSER")
                            .font(.system(.title3, design: .monospaced).weight(.bold))
                            .foregroundStyle(tab.isPrivate ? BrowserTheme.purple : BrowserTheme.text)
                        Spacer()
                        Text(tab.isPrivate ? "ISOLATED" : "EU BLINK")
                            .font(.system(size: 10, weight: .black, design: .monospaced))
                            .foregroundStyle(BrowserTheme.bg)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(accent)
                            .clipShape(RoundedRectangle(cornerRadius: 5))
                    }
                    Text(
                        tab.isPrivate
                            ? "Non-persistent website data store. Cookies, cache, and history in this tab are discarded when closed."
                            : "Independent 4-process Chromium/Blink browser for iOS & iPadOS in the EU. Zero telemetry, 3rd-party cookies blocked by default."
                    )
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(BrowserTheme.dim)

                    Divider().overlay(BrowserTheme.border).padding(.vertical, 2)

                    HStack(spacing: 12) {
                        statPill("ENGINE", manager.settings.engine.shortLabel, accent)
                        statPill("MODE", manager.settings.engine == .blink ? (CWKRuntime.isJITEnabled ? "4-PROC JIT" : "LOCKDOWN") : "SYSTEM WK", BrowserTheme.green)
                        statPill("SEARCH", manager.settings.searchEngine.displayName.uppercased(), BrowserTheme.text)
                    }
                }
                .padding(14)
                .background(BrowserTheme.card)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(tab.isPrivate ? BrowserTheme.purple.opacity(0.45) : BrowserTheme.border, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 12))

                // Quick-Action Pills (Chrome-style fast start shortcuts)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        quickActionPill("eye.slash", "Private", BrowserTheme.purple) {
                            _ = manager.newTab(isPrivate: true)
                            omniboxText = ""
                        }
                        quickActionPill("bookmark", "Bookmarks", BrowserTheme.amber) {
                            librarySegment = 0
                            showLibrarySheet = true
                        }
                        quickActionPill("arrow.down.doc", "Offline (\(manager.offlinePages.count))", BrowserTheme.green) {
                            librarySegment = 1
                            showLibrarySheet = true
                        }
                        quickActionPill("arrow.down.circle", "Downloads", BrowserTheme.text) {
                            librarySegment = 3
                            showLibrarySheet = true
                        }
                        if !manager.recentlyClosedTabs.isEmpty {
                            quickActionPill("arrow.uturn.backward", "Reopen", BrowserTheme.amber) {
                                if let reopened = manager.reopenLastClosedTab() {
                                    omniboxText = reopened.url?.absoluteString ?? ""
                                }
                            }
                        }
                    }
                }

                // Speed Dial Bookmarks Grid
                HStack {
                    Text("BOOKMARKS")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(accent)
                    Spacer()
                    Button("Manage") { showLibrarySheet = true }
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(BrowserTheme.dim)
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(manager.bookmarks) { bm in
                        Button {
                            if let u = URL(string: bm.urlString) {
                                omniboxText = bm.urlString
                                manager.loadURL(u)
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(bm.tag)
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .foregroundStyle(accent)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(accent.opacity(0.14))
                                        .clipShape(RoundedRectangle(cornerRadius: 4))
                                    Spacer()
                                    Image(systemName: "arrow.up.right")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(BrowserTheme.dim)
                                }
                                Text(bm.title)
                                    .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                                    .foregroundStyle(BrowserTheme.text)
                                    .lineLimit(1)
                                Text(URL(string: bm.urlString)?.host ?? bm.urlString)
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(BrowserTheme.dim)
                                    .lineLimit(1)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(BrowserTheme.card)
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(BrowserTheme.border, lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }

                // Recent History shortcuts (only in Normal mode)
                if !tab.isPrivate && !manager.history.isEmpty {
                    Text("RECENTLY VISITED")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(BrowserTheme.dim)
                        .padding(.top, 4)

                    VStack(spacing: 6) {
                        ForEach(manager.history.prefix(4)) { item in
                            Button {
                                if let u = URL(string: item.urlString) {
                                    omniboxText = item.urlString
                                    manager.loadURL(u)
                                }
                            } label: {
                                HStack {
                                    Image(systemName: "clock")
                                        .font(.caption)
                                        .foregroundStyle(BrowserTheme.dim)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(item.title)
                                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                            .foregroundStyle(BrowserTheme.text)
                                            .lineLimit(1)
                                        Text(item.urlString)
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundStyle(BrowserTheme.dim)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                }
                                .padding(10)
                                .background(BrowserTheme.card)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                        }
                    }
                }

                Text("RunUntil Technologies GmbH · Vienna, EU · ChromiumWebKit")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(BrowserTheme.dim.opacity(0.6))
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 10)
            }
            .padding(14)
        }
    }

    private func quickActionPill(_ symbol: String, _ label: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(color)
                Text(label)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(BrowserTheme.text)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(BrowserTheme.card)
            .overlay(RoundedRectangle(cornerRadius: 999).stroke(color.opacity(0.35), lineWidth: 1))
            .clipShape(Capsule())
        }
    }

    private func statPill(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(BrowserTheme.dim)
            Text(value)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Multi-Tab Switcher Sheet (with Color-Coded Tab Groups & Live Search)
private struct TabsSwitcherSheet: View {
    @ObservedObject var manager: BrowserManager
    let onDone: () -> Void
    @State private var tabQuery: String = ""
    @State private var showNewGroupAlert: Bool = false
    @State private var newGroupName: String = ""
    @State private var newGroupColor: TabGroupColor = .blue

    private var filteredTabs: [BrowserTab] {
        let q = tabQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return manager.tabs }
        return manager.tabs.filter { t in
            t.title.lowercased().contains(q) || (t.url?.absoluteString.lowercased().contains(q) ?? false)
        }
    }

    private var ungroupedTabs: [BrowserTab] {
        let validGroupIDs = Set(manager.tabGroups.map(\.id))
        return filteredTabs.filter { t in
            guard let gid = t.groupID else { return true }
            return !validGroupIDs.contains(gid)
        }
    }

    var body: some View {
        ZStack {
            BrowserTheme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Text("TABS (\(manager.tabs.count))")
                        .font(.system(.headline, design: .monospaced).weight(.bold))
                        .foregroundStyle(BrowserTheme.amber)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if !manager.recentlyClosedTabs.isEmpty {
                        Button {
                            _ = manager.reopenLastClosedTab()
                            onDone()
                        } label: {
                            Image(systemName: "arrow.uturn.backward")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(BrowserTheme.green)
                                .padding(7)
                                .background(BrowserTheme.green.opacity(0.14))
                                .clipShape(RoundedRectangle(cornerRadius: 7))
                        }
                        .accessibilityLabel("Reopen Closed Tab")
                    }
                    Button {
                        newGroupName = ""
                        showNewGroupAlert = true
                    } label: {
                        Image(systemName: "folder.badge.plus")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Color(red: 0x60 / 255.0, green: 0xA5 / 255.0, blue: 0xFA / 255.0))
                            .padding(7)
                            .background(Color(red: 0x60 / 255.0, green: 0xA5 / 255.0, blue: 0xFA / 255.0).opacity(0.15))
                            .clipShape(RoundedRectangle(cornerRadius: 7))
                    }
                    .accessibilityLabel("New Tab Group")
                    Button {
                        _ = manager.newTab(isPrivate: true)
                        onDone()
                    } label: {
                        Image(systemName: "eye.slash")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(BrowserTheme.purple)
                            .padding(7)
                            .background(BrowserTheme.purple.opacity(0.15))
                            .clipShape(RoundedRectangle(cornerRadius: 7))
                    }
                    .accessibilityLabel("New Private Tab")
                    Button {
                        _ = manager.newTab(isPrivate: false)
                        onDone()
                    } label: {
                        Label("New", systemImage: "plus")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(BrowserTheme.bg)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(BrowserTheme.amber)
                            .clipShape(RoundedRectangle(cornerRadius: 7))
                    }
                    .fixedSize()
                    Button("Done", action: onDone)
                        .font(.system(.subheadline, design: .monospaced).weight(.bold))
                        .foregroundStyle(BrowserTheme.text)
                        .fixedSize()
                        .padding(.leading, 2)
                }
                .padding(14)
                .background(BrowserTheme.surface)

                // Live Tab Search bar
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.caption)
                        .foregroundStyle(BrowserTheme.dim)
                    TextField("Search open tabs…", text: $tabQuery)
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundStyle(BrowserTheme.text)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                    if !tabQuery.isEmpty {
                        Button { tabQuery = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(BrowserTheme.dim)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(BrowserTheme.card)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
                .background(BrowserTheme.surface)

                Rectangle().fill(BrowserTheme.border).frame(height: 1)

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        // Color-Coded Tab Groups
                        ForEach(manager.tabGroups) { group in
                            let groupTabs = filteredTabs.filter { $0.groupID == group.id }
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 8) {
                                    Circle()
                                        .fill(group.color.color)
                                        .frame(width: 10, height: 10)
                                    Text("\(group.name.uppercased()) (\(groupTabs.count))")
                                        .font(.system(size: 11, weight: .heavy, design: .monospaced))
                                        .foregroundStyle(group.color.color)
                                    Spacer()
                                    Button {
                                        manager.toggleTabGroupCollapse(group.id)
                                    } label: {
                                        Image(systemName: group.isCollapsed ? "chevron.down" : "chevron.up")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(BrowserTheme.dim)
                                    }
                                    Menu {
                                        Button {
                                            let nt = manager.newTab(isPrivate: false)
                                            manager.assignTab(nt, toGroup: group.id)
                                            onDone()
                                        } label: {
                                            Label("New Tab in Group", systemImage: "plus")
                                        }
                                        Button(role: .destructive) {
                                            manager.deleteTabGroup(group.id)
                                        } label: {
                                            Label("Ungroup & Delete", systemImage: "trash")
                                        }
                                    } label: {
                                        Image(systemName: "ellipsis.circle")
                                            .font(.caption)
                                            .foregroundStyle(BrowserTheme.dim)
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(group.color.color.opacity(0.10))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(group.color.color.opacity(0.35), lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 8))

                                if !group.isCollapsed && !groupTabs.isEmpty {
                                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                                        ForEach(groupTabs) { tab in
                                            TabCard(
                                                manager: manager,
                                                tab: tab,
                                                groupColor: group.color.color,
                                                isActive: tab.id == manager.activeTabID,
                                                onSelect: {
                                                    manager.activeTabID = tab.id
                                                    onDone()
                                                },
                                                onClose: {
                                                    manager.closeTab(tab)
                                                }
                                            )
                                        }
                                    }
                                }
                            }
                        }

                        // Ungrouped Tabs
                        if !ungroupedTabs.isEmpty {
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                                ForEach(ungroupedTabs) { tab in
                                    TabCard(
                                        manager: manager,
                                        tab: tab,
                                        groupColor: nil,
                                        isActive: tab.id == manager.activeTabID,
                                        onSelect: {
                                            manager.activeTabID = tab.id
                                            onDone()
                                        },
                                        onClose: {
                                            manager.closeTab(tab)
                                        }
                                    )
                                }
                            }
                        }
                    }
                    .padding(14)
                }
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showNewGroupAlert) {
            NavigationStack {
                Form {
                    Section("Group Name") {
                        TextField("e.g. Work, Travel, Reading", text: $newGroupName)
                    }
                    Section("Color") {
                        Picker("Accent", selection: $newGroupColor) {
                            ForEach(TabGroupColor.allCases) { c in
                                HStack {
                                    Circle().fill(c.color).frame(width: 10, height: 10)
                                    Text(c.displayName)
                                }.tag(c)
                            }
                        }
                        .pickerStyle(.inline)
                    }
                }
                .navigationTitle("New Tab Group")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showNewGroupAlert = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Create") {
                            _ = manager.createTabGroup(name: newGroupName, color: newGroupColor, assigning: manager.activeTab)
                            showNewGroupAlert = false
                        }
                        .foregroundStyle(BrowserTheme.amber)
                        .fontWeight(.bold)
                    }
                }
            }
            .preferredColorScheme(.dark)
            .presentationDetents([.medium])
        }
    }
}

private struct TabCard: View {
    @ObservedObject var manager: BrowserManager
    @ObservedObject var tab: BrowserTab
    let groupColor: Color?
    let isActive: Bool
    let onSelect: () -> Void
    let onClose: () -> Void

    var body: some View {
        let isLockedPrivate = tab.isPrivate && manager.settings.lockPrivateTabsWithBiometrics && manager.isPrivateSessionLocked
        let accent = groupColor ?? (tab.isPrivate ? BrowserTheme.purple : BrowserTheme.amber)
        Button {
            if isLockedPrivate {
                manager.unlockPrivateSession { ok in
                    if ok { onSelect() }
                }
            } else {
                onSelect()
            }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Image(systemName: isLockedPrivate ? "lock.fill" : (tab.isPrivate ? "eye.slash.fill" : "globe"))
                        .font(.caption2)
                        .foregroundStyle(accent)
                    Text(isLockedPrivate ? "Private Tab (Locked)" : (tab.title.isEmpty ? "Start Page" : tab.title))
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(BrowserTheme.text)
                        .lineLimit(1)
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(BrowserTheme.dim)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(BrowserTheme.surface)

                if isLockedPrivate {
                    VStack(spacing: 6) {
                        Image(systemName: manager.biometricSymbol)
                            .font(.title2)
                            .foregroundStyle(BrowserTheme.purple)
                        Text("Tap to Unlock")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(BrowserTheme.dim)
                    }
                    .frame(maxWidth: .infinity, minHeight: 112, maxHeight: 112)
                    .background(BrowserTheme.bg)
                } else if let thumb = tab.thumbnail {
                    Image(uiImage: thumb)
                        .resizable()
                        .scaledToFill()
                        .frame(height: 112)
                        .clipped()
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tab.isPrivate ? "PRIVATE · NON-PERSISTENT" : tab.engine.shortLabel)
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(accent)
                        Text(tab.url?.host ?? "Start Page")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(BrowserTheme.dim)
                            .lineLimit(2)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, minHeight: 112, maxHeight: 112, alignment: .topLeading)
                    .background(BrowserTheme.card)
                }
            }
            .background(BrowserTheme.card)
            .overlay(RoundedRectangle(cornerRadius: 11).stroke(isActive ? accent : BrowserTheme.border, lineWidth: isActive ? 2 : 1))
            .clipShape(RoundedRectangle(cornerRadius: 11))
        }
        .contextMenu {
            if !manager.tabGroups.isEmpty {
                Menu("Move to Group") {
                    ForEach(manager.tabGroups) { g in
                        Button(g.name) {
                            manager.assignTab(tab, toGroup: g.id)
                        }
                    }
                    if tab.groupID != nil {
                        Divider()
                        Button("Remove from Group") {
                            manager.assignTab(tab, toGroup: nil)
                        }
                    }
                }
            }
            Button(role: .destructive) {
                onClose()
            } label: {
                Label("Close Tab", systemImage: "xmark")
            }
        }
    }
}

// MARK: - Bookmarks, Offline Pages, History & Downloads Sheet
private struct LibrarySheet: View {
    @ObservedObject var manager: BrowserManager
    let onOpen: (URL) -> Void
    let onOpenOffline: (OfflinePageEntry) -> Void
    @State private var segment: Int
    @State private var shareDownloadURL: URL? = nil

    init(
        manager: BrowserManager,
        initialSegment: Int = 0,
        onOpen: @escaping (URL) -> Void,
        onOpenOffline: @escaping (OfflinePageEntry) -> Void
    ) {
        self.manager = manager
        self.onOpen = onOpen
        self.onOpenOffline = onOpenOffline
        self._segment = State(initialValue: initialSegment)
    }

    var body: some View {
        ZStack {
            BrowserTheme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Picker("", selection: $segment) {
                        Text("Bookmarks").tag(0)
                        Text("Offline (\(manager.offlinePages.count))").tag(1)
                        Text("History").tag(2)
                        Text("Files (\(manager.downloads.count))").tag(3)
                    }
                    .pickerStyle(.segmented)
                }
                .padding(14)
                .background(BrowserTheme.surface)

                Rectangle().fill(BrowserTheme.border).frame(height: 1)

                if segment == 0 {
                    List {
                        ForEach(manager.bookmarks) { bm in
                            Button {
                                if let u = URL(string: bm.urlString) { onOpen(u) }
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(bm.title)
                                        .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                                        .foregroundStyle(BrowserTheme.text)
                                    Text(bm.urlString)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(BrowserTheme.dim)
                                        .lineLimit(1)
                                }
                            }
                            .listRowBackground(BrowserTheme.card)
                        }
                        .onDelete { offsets in
                            for idx in offsets {
                                manager.removeBookmark(manager.bookmarks[idx])
                            }
                        }
                    }
                    .scrollContentBackground(.hidden)
                } else if segment == 1 {
                    if manager.offlinePages.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "arrow.down.doc")
                                .font(.largeTitle)
                                .foregroundStyle(BrowserTheme.dim)
                            Text("No Offline Pages Saved")
                                .font(.system(.subheadline, design: .monospaced).weight(.bold))
                                .foregroundStyle(BrowserTheme.text)
                            Text("Tap the lock icon or menu → Save Offline to read articles without signal.")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(BrowserTheme.dim)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 24)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        List {
                            ForEach(manager.offlinePages) { entry in
                                Button {
                                    onOpenOffline(entry)
                                } label: {
                                    HStack {
                                        Image(systemName: "arrow.down.doc.fill")
                                            .foregroundStyle(BrowserTheme.green)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(entry.title)
                                                .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                                                .foregroundStyle(BrowserTheme.text)
                                                .lineLimit(1)
                                            Text("\(entry.formattedSize) · \(entry.originalURLString)")
                                                .font(.system(size: 10, design: .monospaced))
                                                .foregroundStyle(BrowserTheme.dim)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                    }
                                }
                                .listRowBackground(BrowserTheme.card)
                            }
                            .onDelete { offsets in
                                for idx in offsets {
                                    manager.removeOfflinePage(manager.offlinePages[idx])
                                }
                            }
                        }
                        .scrollContentBackground(.hidden)
                    }
                } else if segment == 2 {
                    VStack(spacing: 0) {
                        if !manager.history.isEmpty {
                            HStack {
                                Spacer()
                                Button("Clear History") { manager.clearHistory() }
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundStyle(BrowserTheme.red)
                                    .padding(.horizontal, 14)
                                    .padding(.top, 8)
                            }
                        }
                        List {
                            ForEach(manager.history) { item in
                                Button {
                                    if let u = URL(string: item.urlString) { onOpen(u) }
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.title)
                                            .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                                            .foregroundStyle(BrowserTheme.text)
                                        Text(item.urlString)
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundStyle(BrowserTheme.dim)
                                            .lineLimit(1)
                                    }
                                }
                                .listRowBackground(BrowserTheme.card)
                            }
                        }
                        .scrollContentBackground(.hidden)
                    }
                } else {
                    if manager.downloads.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "arrow.down.circle")
                                .font(.largeTitle)
                                .foregroundStyle(BrowserTheme.dim)
                            Text("No Downloads Yet")
                                .font(.system(.subheadline, design: .monospaced).weight(.bold))
                                .foregroundStyle(BrowserTheme.text)
                            Text("Downloaded files are saved locally in Documents/Downloads.")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(BrowserTheme.dim)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        List {
                            ForEach(manager.downloads) { dl in
                                Button {
                                    shareDownloadURL = dl.fileURL
                                } label: {
                                    HStack {
                                        Image(systemName: "doc.fill")
                                            .foregroundStyle(BrowserTheme.amber)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(dl.name)
                                                .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                                                .foregroundStyle(BrowserTheme.text)
                                            Text(dl.formattedSize)
                                                .font(.system(size: 10, design: .monospaced))
                                                .foregroundStyle(BrowserTheme.dim)
                                        }
                                        Spacer()
                                        Image(systemName: "square.and.arrow.up")
                                            .font(.caption)
                                            .foregroundStyle(BrowserTheme.amber)
                                    }
                                }
                                .listRowBackground(BrowserTheme.card)
                            }
                            .onDelete { offsets in
                                for idx in offsets {
                                    manager.removeDownload(manager.downloads[idx])
                                }
                            }
                        }
                        .scrollContentBackground(.hidden)
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { manager.refreshDownloads() }
        .sheet(isPresented: Binding(
            get: { shareDownloadURL != nil },
            set: { if !$0 { shareDownloadURL = nil } }
        )) {
            if let shareDownloadURL {
                ShareSheetView(items: [shareDownloadURL])
                    .presentationDetents([.medium, .large])
            }
        }
    }
}

// MARK: - Settings, Privacy & Opt-In Developer Tools Sheet
private struct BrowserSettingsSheet: View {
    @ObservedObject var manager: BrowserManager
    @ObservedObject var cloudSync: CloudKitSyncEngine
    let onOpenDevTools: () -> Void
    let onClose: () -> Void
    @State private var crxURLText = ""
    @State private var showBookmarkImporter = false
    @State private var exportBookmarksURL: URL? = nil

    init(manager: BrowserManager, onOpenDevTools: @escaping () -> Void, onClose: @escaping () -> Void) {
        self.manager = manager
        self.cloudSync = manager.cloudSync
        self.onOpenDevTools = onOpenDevTools
        self.onClose = onClose
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Safety Check") {
                    let report = manager.lastSafetyCheck ?? manager.runSafetyCheck()
                    HStack(spacing: 12) {
                        Image(systemName: report.allProtected ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                            .font(.title2)
                            .foregroundStyle(report.allProtected ? BrowserTheme.green : BrowserTheme.amber)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(report.allProtected ? "All \(report.totalCount) Protections Active" : "\(report.passedCount) of \(report.totalCount) Protections Active")
                                .font(.system(.subheadline, design: .monospaced).weight(.bold))
                                .foregroundStyle(BrowserTheme.text)
                            Text("On-device security & privacy audit · Zero telemetry")
                                .font(.caption2)
                                .foregroundStyle(BrowserTheme.dim)
                        }
                    }
                    .padding(.vertical, 2)

                    ForEach(report.items) { item in
                        HStack(spacing: 10) {
                            Image(systemName: item.passed ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                                .foregroundStyle(item.passed ? BrowserTheme.green : BrowserTheme.amber)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.title)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(BrowserTheme.text)
                                Text(item.detail)
                                    .font(.caption2)
                                    .foregroundStyle(BrowserTheme.dim)
                            }
                        }
                    }

                    if !report.allProtected {
                        Button {
                            manager.enableAllSafetyProtections()
                        } label: {
                            Label("Enable All Protections", systemImage: "shield.lefthalf.filled")
                                .foregroundStyle(BrowserTheme.amber)
                                .fontWeight(.bold)
                        }
                    } else {
                        Button {
                            _ = manager.runSafetyCheck()
                            manager.showToast("Safety Check: 5 / 5 Passed")
                        } label: {
                            Label("Check Again", systemImage: "arrow.clockwise")
                                .foregroundStyle(BrowserTheme.green)
                        }
                    }
                }

                Section("Browser Engine") {
                    Picker("Active Engine", selection: Binding(
                        get: { manager.settings.engine },
                        set: { manager.switchEngine(to: $0) }
                    )) {
                        ForEach(BrowserEngineChoice.allCases) { eng in
                            Text(eng.displayName).tag(eng)
                        }
                    }
                    .tint(BrowserTheme.amber)
                    Text("Switches seamlessly between 4-process Chromium/Blink (BEK) and Apple WebKit with automatic cookie handoff.")
                        .font(.caption2)
                        .foregroundStyle(BrowserTheme.dim)

                    Toggle("Split View: Blink vs WebKit (Single URL)", isOn: Binding(
                        get: { manager.settings.engineCompareSplitMode },
                        set: { manager.setEngineCompareSplitMode($0) }
                    ))
                    .tint(BrowserTheme.amber)

                    Text("Opt-in feature flag: renders CWKWebView (Chromium/Blink) and WKWebView (Apple WebKit) side by side from one shared URL bar.")
                        .font(.caption2)
                        .foregroundStyle(BrowserTheme.dim)
                }

                Section("Search Engine (EU)") {
                    Picker("Default Search", selection: $manager.settings.searchEngine) {
                        ForEach(EUSearchEngine.allCases) { eng in
                            Text(eng.displayName).tag(eng)
                        }
                    }
                    .tint(BrowserTheme.amber)
                }

                Section("iCloud Sync (CloudKit · App Layer)") {
                    Toggle("Sync Bookmarks, Tabs & History via iCloud", isOn: Binding(
                        get: { manager.settings.iCloudSyncEnabled },
                        set: { manager.setICloudSyncEnabled($0) }
                    ))
                    .tint(BrowserTheme.amber)

                    LabeledContent("Status", value: cloudSync.state.label)
                    LabeledContent("Container", value: cloudSync.containerIdentifier)

                    if manager.settings.iCloudSyncEnabled {
                        Button {
                            Task { await manager.syncWithICloudNow() }
                        } label: {
                            Label("Sync Now", systemImage: "icloud.and.arrow.up")
                                .foregroundStyle(BrowserTheme.amber)
                        }
                    }

                    Button {
                        showBookmarkImporter = true
                    } label: {
                        Label("Import Chrome / Safari Bookmarks.html", systemImage: "square.and.arrow.down")
                    }

                    Button {
                        exportBookmarksURL = manager.exportBookmarksHTMLURL()
                    } label: {
                        Label("Export Bookmarks.html", systemImage: "square.and.arrow.up")
                    }

                    Text("Uses Apple's Private CloudKit database directly from RunUntil Browser — zero RunUntil sync servers, Private Tabs are never synced, and ChromiumWebKit.xcframework stays 100% CloudKit-free.")
                        .font(.caption2)
                        .foregroundStyle(BrowserTheme.dim)
                }

                Section("Privacy & Security") {
                    Toggle("Block Ads & Trackers (Built-In Shield · \(RunUntilPrivacyShield.ruleCount) rules)", isOn: $manager.settings.adBlockerEnabled)
                        .tint(BrowserTheme.amber)
                    Toggle("Hide EU Cookie Banners (\(RunUntilPrivacyShield.cookieBannerRuleCount) CMPs)", isOn: $manager.settings.hideCookieBanners)
                        .tint(BrowserTheme.amber)
                    Toggle("Block Third-Party Cookies", isOn: $manager.settings.blockThirdPartyCookies)
                        .tint(BrowserTheme.amber)
                    Toggle("HTTPS-First Upgrades", isOn: $manager.settings.httpsFirst)
                        .tint(BrowserTheme.amber)
                    Toggle("Lock Private Tabs (Face ID / Passcode)", isOn: $manager.settings.lockPrivateTabsWithBiometrics)
                        .tint(BrowserTheme.purple)
                    Text("Blanks Private Tabs in the iOS App Switcher immediately when leaving the app and requires Face ID, Touch ID, or Passcode on return.")
                        .font(.caption2)
                        .foregroundStyle(BrowserTheme.dim)
                    Button(role: .destructive) {
                        manager.clearAllWebsiteData()
                    } label: {
                        Label("Clear All Cookies, Cache & History", systemImage: "trash")
                    }
                }

                Section("Appearance & Ergonomics") {
                    Picker("Vertical Tabs", selection: $manager.settings.verticalTabsMode) {
                        ForEach(VerticalTabsMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .tint(BrowserTheme.amber)
                    if manager.settings.verticalTabsMode != .off {
                        Picker("Sidebar Density", selection: $manager.settings.verticalTabsPreference) {
                            Text("Auto (Rail on Duo Cover, Expanded on Wide)").tag(VerticalTabsPreference.auto)
                            Text("Compact Icon Rail").tag(VerticalTabsPreference.compact)
                            Text("Expanded Tab List").tag(VerticalTabsPreference.expanded)
                        }
                        .tint(BrowserTheme.amber)
                    }
                    Toggle("Bottom Address Bar (One-Handed iPhone)", isOn: $manager.settings.bottomAddressBar)
                        .tint(BrowserTheme.amber)
                    Text("Desktop-style vertical tabs auto-activate on iPhone Duo & iPad (or toggle anytime with ⌘⇧S / sidebar icon). External keyboard shortcuts (⌘T, ⌘W, ⌘L, ⌘R, ⌘F, ⌘\\) are always active.")
                        .font(.caption2)
                        .foregroundStyle(BrowserTheme.dim)
                }

                Section("Developer Tools (Opt-In · Off by Default)") {
                    Toggle("Chrome DevTools Protocol (127.0.0.1:9222)", isOn: Binding(
                        get: { manager.settings.developerToolsOptIn },
                        set: { manager.setDeveloperToolsOptIn($0) }
                    ))
                    .tint(BrowserTheme.amber)

                    if manager.settings.developerToolsOptIn {
                        Button {
                            onOpenDevTools()
                        } label: {
                            Label("Open On-Device Web Inspector", systemImage: "terminal.fill")
                                .foregroundStyle(BrowserTheme.amber)
                        }
                    }

                    Toggle("Manifest V3 Web Extensions (Opt-In)", isOn: $manager.settings.extensionsOptIn)
                        .tint(BrowserTheme.amber)

                    if manager.settings.extensionsOptIn {
                        HStack {
                            TextField("https://.../extension.crx or .zip", text: $crxURLText)
                                .font(.system(size: 12, design: .monospaced))
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled(true)
                            Button(manager.isInstallingExtension ? "..." : "Install") {
                                manager.installExtensionArchive(from: crxURLText)
                            }
                            .disabled(crxURLText.trimmingCharacters(in: .whitespaces).isEmpty || manager.isInstallingExtension)
                        }
                    }
                }

                Section("Engine & Compliance") {
                    LabeledContent("Engine", value: "Chromium / Blink \(CWKRuntime.chromiumVersion)")
                    LabeledContent("Architecture", value: "4-Process BrowserEngineKit")
                    LabeledContent("Execution Mode", value: CWKRuntime.isJITEnabled ? "Hardware JIT" : "Lockdown (--jitless)")
                    LabeledContent("TLS Trust Store", value: "Apple SecTrust (System)")
                    Link("Vulnerability Disclosure Policy", destination: URL(string: "https://www.januschka.com/opensurf-ios/security.html")!)
                    Link("Security Advisories (CVEs)", destination: URL(string: "https://www.januschka.com/opensurf-ios/advisories.html")!)
                    Link("Privacy Policy", destination: URL(string: "https://www.januschka.com/opensurf-ios/privacy.html")!)
                }
            }
            .scrollContentBackground(.hidden)
            .background(BrowserTheme.bg)
            .navigationTitle("RunUntil Browser")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done", action: onClose)
                        .foregroundStyle(BrowserTheme.amber)
                        .fontWeight(.bold)
                }
            }
        }
        .preferredColorScheme(.dark)
        .fileImporter(isPresented: $showBookmarkImporter, allowedContentTypes: [.html]) { result in
            if case .success(let url) = result {
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                if let html = try? String(contentsOf: url, encoding: .utf8) {
                    manager.importChromeBookmarksHTML(html)
                }
            }
        }
        .sheet(isPresented: Binding(
            get: { exportBookmarksURL != nil },
            set: { if !$0 { exportBookmarksURL = nil } }
        )) {
            if let exportBookmarksURL {
                ShareSheetView(items: [exportBookmarksURL])
                    .presentationDetents([.medium, .large])
            }
        }
    }
}

@main
struct RunUntilBrowserMainApp: App {
    var body: some Scene {
        WindowGroup {
            RunUntilBrowserRootView()
        }
    }
}

// MARK: - Single-URL Engine Comparison Split Pane (CWKWebView vs WKWebView)
private struct EngineComparePaneView: View {
    @ObservedObject var tab: BrowserTab
    let badge: String
    let badgeColor: Color
    let onCloseCompare: (() -> Void)?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text(badge)
                    .font(.system(size: 10, weight: .heavy, design: .monospaced))
                    .foregroundStyle(BrowserTheme.bg)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(badgeColor)
                    .clipShape(Capsule())
                Text(tab.title.isEmpty ? (tab.url?.host ?? "Loading...") : tab.title)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(BrowserTheme.dim)
                    .lineLimit(1)
                Spacer()
                if tab.isLoading {
                    ProgressView()
                        .scaleEffect(0.6)
                        .tint(badgeColor)
                }
                if let onCloseCompare {
                    Button(action: onCloseCompare) {
                        Text("1×")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(BrowserTheme.dim)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(BrowserTheme.card)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(BrowserTheme.surface)

            Rectangle().fill(badgeColor.opacity(0.45)).frame(height: 1)

            BrowserEngineContainer(view: tab.containerView)
                .id(tab.id)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

// MARK: - Interactive Lock-Icon Site Security & Privacy Inspector Sheet
private struct SiteInspectorSheet: View {
    @ObservedObject var manager: BrowserManager
    @ObservedObject var tab: BrowserTab
    let onTranslate: () -> Void
    let onClose: () -> Void

    private var isHTTPS: Bool { tab.url?.scheme?.lowercased() == "https" }
    private var host: String { tab.url?.host ?? "Local Page" }

    var body: some View {
        NavigationStack {
            List {
                Section("Connection & Engine") {
                    HStack(spacing: 12) {
                        Image(systemName: isHTTPS ? "lock.shield.fill" : "exclamationmark.triangle.fill")
                            .font(.title2)
                            .foregroundStyle(isHTTPS ? BrowserTheme.green : BrowserTheme.amber)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(host)
                                .font(.system(.headline, design: .monospaced))
                                .foregroundStyle(BrowserTheme.text)
                            Text(isHTTPS ? "Verified HTTPS · Apple SecTrust TLS" : "Unencrypted / Local Connection")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(isHTTPS ? BrowserTheme.green : BrowserTheme.amber)
                        }
                    }
                    .padding(.vertical, 4)

                    LabeledContent("Active Engine", value: tab.engine.displayName)
                    LabeledContent("Execution Mode", value: CWKRuntime.isJITEnabled ? "4-Process Hardware JIT" : "Lockdown (--jitless)")
                    LabeledContent("Privacy Shield", value: manager.settings.adBlockerEnabled ? "ON (\(RunUntilPrivacyShield.ruleCount) rules)" : "Off")
                    LabeledContent("3P Cookies", value: manager.settings.blockThirdPartyCookies ? "Blocked" : "Allowed")
                }

                Section("Page Quick Controls") {
                    HStack {
                        Label("Page Zoom", systemImage: "textformat.size")
                        Spacer()
                        Button { tab.stepPageZoom(by: -0.15) } label: {
                            Text("A−")
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(BrowserTheme.card)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)
                        Button { tab.setPageZoom(1.0) } label: {
                            Text("\(Int((tab.pageZoom * 100).rounded()))%")
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .foregroundStyle(BrowserTheme.amber)
                                .frame(minWidth: 44)
                        }
                        .buttonStyle(.plain)
                        Button { tab.stepPageZoom(by: 0.15) } label: {
                            Text("A+")
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(BrowserTheme.card)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)
                    }
                    Button {
                        tab.toggleReaderMode()
                        onClose()
                    } label: {
                        Label(tab.isReaderMode ? "Exit Reader Mode" : "Reader Mode", systemImage: "doc.plaintext")
                            .foregroundStyle(BrowserTheme.amber)
                    }
                    Button {
                        manager.saveCurrentPageAsPDF()
                        onClose()
                    } label: {
                        Label("Save Page as PDF", systemImage: "doc.richtext")
                    }
                    Button {
                        manager.saveCurrentPageOffline()
                        onClose()
                    } label: {
                        Label("Save Offline (Reading List)", systemImage: "arrow.down.doc")
                    }
                    Button {
                        onTranslate()
                    } label: {
                        Label("Translate Page (On-Device)", systemImage: "translate")
                            .foregroundStyle(BrowserTheme.green)
                    }
                    Button {
                        onClose()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            tab.printCurrentPage()
                        }
                    } label: {
                        Label("Print Page (⌘P)", systemImage: "printer")
                    }
                    Button {
                        tab.toggleDarkWebMode()
                        onClose()
                    } label: {
                        Label(tab.isDarkWebMode ? "Disable Dark Web" : "Dark Web Mode", systemImage: tab.isDarkWebMode ? "sun.max" : "moon.fill")
                            .foregroundStyle(BrowserTheme.amber)
                    }
                    Button {
                        tab.toggleDesktopMode()
                        onClose()
                    } label: {
                        Label(tab.isDesktopMode ? "Request Mobile Site" : "Request Desktop Site", systemImage: tab.isDesktopMode ? "iphone" : "desktopcomputer")
                    }
                    Button {
                        onClose()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            tab.presentFindInPage()
                        }
                    } label: {
                        Label("Find in Page (⌘F)", systemImage: "magnifyingglass")
                    }
                    Button {
                        manager.toggleCurrentBookmark()
                        onClose()
                    } label: {
                        Label(
                            manager.isBookmarked(tab.url) ? "Remove Bookmark" : "Bookmark This Page",
                            systemImage: manager.isBookmarked(tab.url) ? "star.slash" : "star.fill"
                        )
                    }
                }

                if tab.url?.host != nil {
                    Section("Site Data") {
                        Button(role: .destructive) {
                            manager.clearCookiesForCurrentSite()
                            onClose()
                        } label: {
                            Label("Clear Cookies for \(host)", systemImage: "trash")
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(BrowserTheme.bg)
            .navigationTitle("Site Inspector")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done", action: onClose)
                        .foregroundStyle(BrowserTheme.amber)
                        .fontWeight(.bold)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Desktop-Style Vertical Tabs Sidebar (iPhone Duo, Landscape & iPad)
private struct VerticalTabsSidebar: View {
    @ObservedObject var manager: BrowserManager
    let isExpanded: Bool
    let sidebarWidth: CGFloat
    let showSplitButton: Bool
    let onSelectTab: (BrowserTab) -> Void
    let onToggleExpand: () -> Void
    let onNewTab: (Bool) -> Void

    @State private var showNewGroupSheet = false
    @State private var newGroupName = ""
    @State private var newGroupColor: TabGroupColor = .teal

    private var ungroupedTabs: [BrowserTab] {
        let validGroupIDs = Set(manager.tabGroups.map(\.id))
        return manager.tabs.filter { t in
            guard let gid = t.groupID else { return true }
            return !validGroupIDs.contains(gid)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if isExpanded {
                expandedHeader
            } else {
                compactHeader
            }

            Rectangle().fill(BrowserTheme.border).frame(height: 1)

            ScrollView(showsIndicators: false) {
                if isExpanded {
                    expandedTabsList
                } else {
                    compactTabsRail
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Rectangle().fill(BrowserTheme.border).frame(height: 1)

            if isExpanded {
                expandedFooter
            } else {
                compactFooter
            }
        }
        .frame(width: sidebarWidth)
        .background(BrowserTheme.surface.ignoresSafeArea(edges: [.top, .bottom, .leading]))
        .environment(\.colorScheme, .dark)
        .sheet(isPresented: $showNewGroupSheet) {
            NavigationStack {
                Form {
                    Section("Group Name") {
                        TextField("e.g. Research, Docs, Reading", text: $newGroupName)
                    }
                    Section("Color") {
                        Picker("Accent", selection: $newGroupColor) {
                            ForEach(TabGroupColor.allCases) { c in
                                HStack {
                                    Circle().fill(c.color).frame(width: 10, height: 10)
                                    Text(c.displayName)
                                }.tag(c)
                            }
                        }
                        .pickerStyle(.inline)
                    }
                }
                .navigationTitle("New Tab Group")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showNewGroupSheet = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Create") {
                            _ = manager.createTabGroup(name: newGroupName, color: newGroupColor, assigning: manager.activeTab)
                            showNewGroupSheet = false
                        }
                        .foregroundStyle(BrowserTheme.amber)
                        .fontWeight(.bold)
                    }
                }
            }
            .preferredColorScheme(.dark)
            .presentationDetents([.medium])
        }
    }

    private var expandedHeader: some View {
        HStack(spacing: 6) {
            Text("TABS")
                .font(.system(size: 10, weight: .black, design: .monospaced))
                .foregroundStyle(BrowserTheme.amber)
            Text("\(manager.tabs.count)")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(BrowserTheme.text)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(BrowserTheme.card)
                .clipShape(Capsule())
            Spacer(minLength: 4)
            Button {
                newGroupName = ""
                newGroupColor = .teal
                showNewGroupSheet = true
            } label: {
                Image(systemName: "folder.badge.plus")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(BrowserTheme.dim)
                    .frame(width: 26, height: 26)
                    .background(BrowserTheme.card)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .accessibilityLabel("New Tab Group")

            Button(action: onToggleExpand) {
                Image(systemName: "chevron.left.2")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(BrowserTheme.dim)
                    .frame(width: 26, height: 26)
                    .background(BrowserTheme.card)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .accessibilityLabel("Collapse to Tab Rail")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
    }

    private var compactHeader: some View {
        VStack(spacing: 6) {
            Button(action: onToggleExpand) {
                Image(systemName: "chevron.right.2")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(BrowserTheme.amber)
                    .frame(width: 38, height: 30)
                    .background(BrowserTheme.card)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(BrowserTheme.border, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .accessibilityLabel("Expand Vertical Tabs")
        }
        .padding(.vertical, 10)
    }

    private var expandedTabsList: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(manager.tabGroups) { group in
                let groupTabs = manager.tabs.filter { $0.groupID == group.id }
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                manager.toggleTabGroupCollapse(group.id)
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(group.color.color)
                                    .frame(width: 7, height: 7)
                                Text(group.name.uppercased())
                                    .font(.system(size: 9.5, weight: .heavy, design: .monospaced))
                                    .foregroundStyle(group.color.color)
                                    .lineLimit(1)
                                Text("\(groupTabs.count)")
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .foregroundStyle(BrowserTheme.dim)
                                Spacer(minLength: 2)
                                Image(systemName: group.isCollapsed ? "chevron.right" : "chevron.down")
                                    .font(.system(size: 8.5, weight: .bold))
                                    .foregroundStyle(BrowserTheme.dim)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(group.color.color.opacity(0.11))
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(group.color.color.opacity(0.32), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 7))

                    if !group.isCollapsed && !groupTabs.isEmpty {
                        HStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(group.color.color.opacity(0.65))
                                .frame(width: 2.5)
                                .padding(.vertical, 3)

                            VStack(spacing: 4) {
                                ForEach(groupTabs) { t in
                                    VerticalTabRow(
                                        manager: manager,
                                        tab: t,
                                        groupColor: group.color.color,
                                        isActive: t.id == manager.activeTabID,
                                        onSelect: { onSelectTab(t) },
                                        onClose: { manager.closeTab(t) }
                                    )
                                }
                            }
                        }
                        .padding(.leading, 4)
                    }
                }
            }

            if !ungroupedTabs.isEmpty {
                if !manager.tabGroups.isEmpty {
                    Text("OPEN TABS")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(BrowserTheme.dim)
                        .padding(.horizontal, 4)
                        .padding(.top, 2)
                }
                VStack(spacing: 4) {
                    ForEach(ungroupedTabs) { t in
                        VerticalTabRow(
                            manager: manager,
                            tab: t,
                            groupColor: nil,
                            isActive: t.id == manager.activeTabID,
                            onSelect: { onSelectTab(t) },
                            onClose: { manager.closeTab(t) }
                        )
                    }
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 10)
    }

    private var compactTabsRail: some View {
        VStack(spacing: 8) {
            ForEach(manager.tabGroups) { group in
                let groupTabs = manager.tabs.filter { $0.groupID == group.id }
                if !groupTabs.isEmpty {
                    VStack(spacing: 6) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                manager.toggleTabGroupCollapse(group.id)
                            }
                        } label: {
                            HStack(spacing: 3) {
                                Circle().fill(group.color.color).frame(width: 6, height: 6)
                                Text(String(group.name.prefix(1)).uppercased())
                                    .font(.system(size: 8.5, weight: .black, design: .monospaced))
                                    .foregroundStyle(group.color.color)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(group.color.color.opacity(0.14))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)

                        if !group.isCollapsed {
                            ForEach(groupTabs) { t in
                                VerticalTabRailItem(
                                    manager: manager,
                                    tab: t,
                                    groupColor: group.color.color,
                                    isActive: t.id == manager.activeTabID,
                                    onSelect: { onSelectTab(t) },
                                    onExpand: onToggleExpand,
                                    onClose: { manager.closeTab(t) }
                                )
                            }
                        }
                    }
                    .padding(.vertical, 4)
                    .padding(.horizontal, 3)
                    .background(group.color.color.opacity(0.06))
                    .overlay(RoundedRectangle(cornerRadius: 11).stroke(group.color.color.opacity(0.25), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 11))
                }
            }

            ForEach(ungroupedTabs) { t in
                VerticalTabRailItem(
                    manager: manager,
                    tab: t,
                    groupColor: nil,
                    isActive: t.id == manager.activeTabID,
                    onSelect: { onSelectTab(t) },
                    onExpand: onToggleExpand,
                    onClose: { manager.closeTab(t) }
                )
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 6)
    }

    private var expandedFooter: some View {
        HStack(spacing: 6) {
            Button {
                onNewTab(false)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .bold))
                    Text("New Tab")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .lineLimit(1)
                }
                .foregroundStyle(BrowserTheme.bg)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(BrowserTheme.amber)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            Button {
                onNewTab(true)
            } label: {
                Image(systemName: "eye.slash")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(BrowserTheme.purple)
                    .frame(width: 34, height: 32)
                    .background(BrowserTheme.purple.opacity(0.14))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(BrowserTheme.purple.opacity(0.35), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .accessibilityLabel("New Private Tab")

            if showSplitButton {
                Button {
                    manager.toggleIPadSplitView()
                } label: {
                    Image(systemName: (manager.isSplitViewActive || manager.settings.engineCompareSplitMode) ? "rectangle.split.2x1.fill" : "rectangle.split.2x1")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle((manager.isSplitViewActive || manager.settings.engineCompareSplitMode) ? BrowserTheme.bg : BrowserTheme.amber)
                        .frame(width: 34, height: 32)
                        .background((manager.isSplitViewActive || manager.settings.engineCompareSplitMode) ? BrowserTheme.amber : BrowserTheme.card)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .accessibilityLabel("Split View")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 9)
    }

    private var compactFooter: some View {
        VStack(spacing: 6) {
            Button {
                onNewTab(false)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(BrowserTheme.bg)
                    .frame(width: 38, height: 32)
                    .background(BrowserTheme.amber)
                    .clipShape(RoundedRectangle(cornerRadius: 9))
            }
            .accessibilityLabel("New Tab")

            Button {
                onNewTab(true)
            } label: {
                Image(systemName: "eye.slash")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(BrowserTheme.purple)
                    .frame(width: 38, height: 28)
                    .background(BrowserTheme.purple.opacity(0.14))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(BrowserTheme.purple.opacity(0.35), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .accessibilityLabel("New Private Tab")
        }
        .padding(.vertical, 8)
    }
}

@MainActor
private enum VerticalTabBadgeHelper {
    static func monogram(for tab: BrowserTab) -> String {
        guard let host = tab.url?.host?.lowercased() else { return "R" }
        var cleaned = host
        for prefix in ["www.", "m.", "en.", "de.", "mobile."] where cleaned.hasPrefix(prefix) {
            cleaned = String(cleaned.dropFirst(prefix.count))
        }
        if cleaned.hasPrefix("news.ycombinator") { return "Y" }
        if cleaned.hasPrefix("developer.mozilla") { return "M" }
        return String(cleaned.prefix(1)).uppercased()
    }

    static func displayHost(for tab: BrowserTab) -> String {
        guard let host = tab.url?.host else { return tab.isPrivate ? "Private" : "Start Page" }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

private struct VerticalTabRow: View {
    @ObservedObject var manager: BrowserManager
    @ObservedObject var tab: BrowserTab
    let groupColor: Color?
    let isActive: Bool
    let onSelect: () -> Void
    let onClose: () -> Void

    var body: some View {
        let accent = groupColor ?? (tab.isPrivate ? BrowserTheme.purple : BrowserTheme.amber)
        let badgeBg: Color = {
            if tab.isPrivate { return BrowserTheme.purple.opacity(0.22) }
            if let tc = tab.themeColor { return tc.color }
            return accent.opacity(0.18)
        }()
        let badgeFG: Color = {
            if tab.isPrivate { return BrowserTheme.purple }
            if let tc = tab.themeColor { return tc.isLight ? Color(red: 0.08, green: 0.08, blue: 0.1) : .white }
            return accent
        }()

        HStack(spacing: 7) {
            // Active vertical accent indicator
            RoundedRectangle(cornerRadius: 1.5)
                .fill(isActive ? accent : Color.clear)
                .frame(width: 2.5, height: 22)

            // Domain monogram / Private / Loading badge
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(badgeBg)
                    .frame(width: 24, height: 24)
                if tab.isLoading {
                    ProgressView()
                        .scaleEffect(0.55)
                        .tint(badgeFG)
                } else if tab.isPrivate {
                    Image(systemName: "eye.slash.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(badgeFG)
                } else if tab.url == nil {
                    Image(systemName: "house.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(badgeFG)
                } else {
                    Text(VerticalTabBadgeHelper.monogram(for: tab))
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .foregroundStyle(badgeFG)
                }
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(tab.title.isEmpty ? "Start Page" : tab.title)
                    .font(.system(size: 11, weight: isActive ? .bold : .medium))
                    .foregroundStyle(isActive ? BrowserTheme.text : BrowserTheme.text.opacity(0.84))
                    .lineLimit(1)
                Text(VerticalTabBadgeHelper.displayHost(for: tab))
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(BrowserTheme.dim)
                    .lineLimit(1)
            }

            Spacer(minLength: 2)

            if isActive || manager.tabs.count > 1 {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(isActive ? BrowserTheme.dim : BrowserTheme.dim.opacity(0.45))
                        .frame(width: 18, height: 18)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close Tab")
            }
        }
        .padding(.leading, 4)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .background(isActive ? accent.opacity(0.15) : BrowserTheme.card.opacity(0.65))
        .overlay(
            RoundedRectangle(cornerRadius: 9)
                .stroke(isActive ? accent.opacity(0.65) : BrowserTheme.border.opacity(0.75), lineWidth: isActive ? 1.25 : 0.75)
        )
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .contextMenu {
            if !manager.tabGroups.isEmpty {
                Menu("Move to Group") {
                    ForEach(manager.tabGroups) { g in
                        Button(g.name) {
                            manager.assignTab(tab, toGroup: g.id)
                        }
                    }
                    if tab.groupID != nil {
                        Divider()
                        Button("Remove from Group") {
                            manager.assignTab(tab, toGroup: nil)
                        }
                    }
                }
            }
            Button(role: .destructive, action: onClose) {
                Label("Close Tab", systemImage: "xmark")
            }
        }
    }
}

private struct VerticalTabRailItem: View {
    @ObservedObject var manager: BrowserManager
    @ObservedObject var tab: BrowserTab
    let groupColor: Color?
    let isActive: Bool
    let onSelect: () -> Void
    let onExpand: () -> Void
    let onClose: () -> Void

    var body: some View {
        let accent = groupColor ?? (tab.isPrivate ? BrowserTheme.purple : BrowserTheme.amber)
        let tileBg: Color = {
            if tab.isPrivate { return BrowserTheme.purple.opacity(0.22) }
            if let tc = tab.themeColor { return tc.color }
            return isActive ? accent.opacity(0.24) : BrowserTheme.card
        }()
        let tileFG: Color = {
            if tab.isPrivate { return BrowserTheme.purple }
            if let tc = tab.themeColor { return tc.isLight ? Color(red: 0.08, green: 0.08, blue: 0.1) : .white }
            return isActive ? accent : BrowserTheme.text
        }()

        Button(action: onSelect) {
            ZStack(alignment: .leading) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(tileBg)
                        .frame(width: 38, height: 38)

                    if tab.isLoading {
                        ProgressView()
                            .scaleEffect(0.65)
                            .tint(tileFG)
                    } else if tab.isPrivate {
                        Image(systemName: "eye.slash.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(tileFG)
                    } else if tab.url == nil {
                        Image(systemName: "house.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(tileFG)
                    } else {
                        Text(VerticalTabBadgeHelper.monogram(for: tab))
                            .font(.system(size: 14, weight: .black, design: .monospaced))
                            .foregroundStyle(tileFG)
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(isActive ? accent : BrowserTheme.border, lineWidth: isActive ? 2 : 1)
                )
                .shadow(color: isActive ? accent.opacity(0.35) : .clear, radius: 5, y: 1)

                if isActive {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(accent)
                        .frame(width: 3, height: 20)
                        .offset(x: -5)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title.isEmpty ? "Start Page" : tab.title)
        .contextMenu {
            Button(action: onExpand) {
                Label("Expand Vertical Tabs", systemImage: "sidebar.left")
            }
            if !manager.tabGroups.isEmpty {
                Menu("Move to Group") {
                    ForEach(manager.tabGroups) { g in
                        Button(g.name) {
                            manager.assignTab(tab, toGroup: g.id)
                        }
                    }
                    if tab.groupID != nil {
                        Divider()
                        Button("Remove from Group") {
                            manager.assignTab(tab, toGroup: nil)
                        }
                    }
                }
            }
            Button(role: .destructive, action: onClose) {
                Label("Close Tab", systemImage: "xmark")
            }
        }
    }
}

// MARK: - iPhone Duo Safari-Style Right Control & Quick-Tab Rail (Edge-to-Edge Page, Zero Bottom Bar)
private struct DuoRightVerticalTabsDock<MenuContent: View>: View {
    @ObservedObject var manager: BrowserManager
    @ObservedObject var activeTab: BrowserTab
    let dockWidth: CGFloat
    let topSafeInset: CGFloat
    let isLightBackdrop: Bool
    let hasThemeColor: Bool
    let onSelectTab: (BrowserTab) -> Void
    let onNewTab: (Bool) -> Void
    let onOpenLibrary: () -> Void
    let onOpenAllTabs: () -> Void
    @ViewBuilder let menuContent: () -> MenuContent

    private var orderedTabs: [BrowserTab] {
        // Group tabs together by TabGroup order, then ungrouped tabs, so the quick-tab icons stay visually organized
        var result: [BrowserTab] = []
        var seen = Set<UUID>()
        for g in manager.tabGroups {
            for t in manager.tabs where t.groupID == g.id {
                result.append(t)
                seen.insert(t.id)
            }
        }
        for t in manager.tabs where !seen.contains(t.id) {
            result.append(t)
        }
        return result
    }

    private func groupColor(for tab: BrowserTab) -> Color? {
        guard let gid = tab.groupID else { return nil }
        return manager.tabGroups.first(where: { $0.id == gid })?.color.color
    }

    private var pillSurface: Color {
        if isLightBackdrop {
            return Color.white.opacity(0.90)
        } else if hasThemeColor {
            return Color.black.opacity(0.36)
        } else {
            return BrowserTheme.card.opacity(0.94)
        }
    }

    private var pillBorder: Color {
        isLightBackdrop ? Color.black.opacity(0.09) : Color.white.opacity(0.18)
    }

    private var iconFG: Color {
        isLightBackdrop ? Color(red: 0.12, green: 0.14, blue: 0.18) : Color.white
    }

    private var iconDisabledFG: Color {
        isLightBackdrop ? Color.black.opacity(0.24) : Color.white.opacity(0.28)
    }

    private var shadowColor: Color {
        Color.black.opacity(isLightBackdrop ? 0.08 : 0.28)
    }

    private func circleControl(
        _ symbol: String,
        enabled: Bool = true,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(enabled ? iconFG : iconDisabledFG)
                .frame(width: 32, height: 32)
                .background(pillSurface)
                .overlay(Circle().stroke(pillBorder, lineWidth: 0.85))
                .clipShape(Circle())
                .shadow(color: shadowColor, radius: 5, y: 2)
        }
        .disabled(!enabled)
        .accessibilityLabel(accessibilityLabel)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Leave Apple's 09:41 clock + circular battery/Wi-Fi ring completely clean & untouched
            Color.clear
                .frame(height: max(124, 162 - topSafeInset))
                .allowsHitTesting(false)

            // Safari-style floating circular navigation controls (replaces the bottom bar!)
            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    circleControl("chevron.backward", enabled: activeTab.canGoBack, accessibilityLabel: "Back") {
                        manager.goBackActive()
                    }
                    circleControl("chevron.forward", enabled: activeTab.canGoForward, accessibilityLabel: "Forward") {
                        manager.goForwardActive()
                    }
                }
                HStack(spacing: 6) {
                    circleControl("book", enabled: true, accessibilityLabel: "Bookmarks & Library", action: onOpenLibrary)
                    Menu {
                        menuContent()
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(iconFG)
                            .frame(width: 32, height: 32)
                            .background(pillSurface)
                            .overlay(Circle().stroke(pillBorder, lineWidth: 0.85))
                            .clipShape(Circle())
                            .shadow(color: shadowColor, radius: 5, y: 2)
                    }
                    .accessibilityLabel("Browser Menu")
                }
            }
            .padding(.top, 2)

            // Clean, airy icon-only Quick-Tab pills (1 tap to jump tabs, subtle group-color dot, zero cramped text boxes)
            ScrollView(showsIndicators: false) {
                VStack(spacing: 10) {
                    ForEach(orderedTabs) { t in
                        DuoQuickTabIcon(
                            manager: manager,
                            tab: t,
                            groupColor: groupColor(for: t),
                            isActive: t.id == manager.activeTabID,
                            isLightBackdrop: isLightBackdrop,
                            pillSurface: pillSurface,
                            pillBorder: pillBorder,
                            shadowColor: shadowColor,
                            onSelect: { onSelectTab(t) },
                            onClose: { manager.closeTab(t) }
                        )
                    }
                }
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Safari-style bottom-right floating capsule (+ New Tab & All Tabs switcher) right under right thumb
            VStack(spacing: 0) {
                Button {
                    onNewTab(false)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(isLightBackdrop ? Color(red: 0.10, green: 0.12, blue: 0.16) : BrowserTheme.amber)
                        .frame(width: 48, height: 42)
                }
                .accessibilityLabel("New Tab")
                .contextMenu {
                    Button {
                        onNewTab(false)
                    } label: {
                        Label("New Tab", systemImage: "plus")
                    }
                    Button {
                        onNewTab(true)
                    } label: {
                        Label("New Private Tab", systemImage: "eye.slash")
                    }
                }

                Rectangle()
                    .fill(pillBorder)
                    .frame(width: 28, height: 0.85)

                Button(action: onOpenAllTabs) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 5.5)
                            .stroke(iconFG, lineWidth: 1.5)
                            .frame(width: 22, height: 22)
                        Text("\(manager.tabs.count)")
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(iconFG)
                    }
                    .frame(width: 48, height: 42)
                }
                .accessibilityLabel("All Tabs (\(manager.tabs.count))")
            }
            .background(pillSurface)
            .overlay(Capsule().stroke(pillBorder, lineWidth: 0.9))
            .clipShape(Capsule())
            .shadow(color: shadowColor, radius: 10, y: 3)
            .padding(.bottom, 22)
        }
        .frame(width: dockWidth)
    }
}

private struct DuoQuickTabIcon: View {
    @ObservedObject var manager: BrowserManager
    @ObservedObject var tab: BrowserTab
    let groupColor: Color?
    let isActive: Bool
    let isLightBackdrop: Bool
    let pillSurface: Color
    let pillBorder: Color
    let shadowColor: Color
    let onSelect: () -> Void
    let onClose: () -> Void

    var body: some View {
        let accent = groupColor ?? (tab.isPrivate ? BrowserTheme.purple : BrowserTheme.amber)
        let tileBg: Color = {
            if tab.isPrivate { return BrowserTheme.purple.opacity(isLightBackdrop ? 0.16 : 0.28) }
            if isActive, let tc = tab.themeColor { return tc.color }
            return pillSurface
        }()
        let tileFG: Color = {
            if tab.isPrivate { return BrowserTheme.purple }
            if isActive, let tc = tab.themeColor { return tc.isLight ? Color(red: 0.08, green: 0.08, blue: 0.1) : .white }
            return isLightBackdrop ? Color(red: 0.12, green: 0.14, blue: 0.18) : Color.white.opacity(0.92)
        }()

        Button(action: onSelect) {
            ZStack(alignment: .topTrailing) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(tileBg)
                        .frame(width: 40, height: 40)

                    if tab.isLoading {
                        ProgressView()
                            .scaleEffect(0.6)
                            .tint(tileFG)
                    } else if tab.isPrivate {
                        Image(systemName: "eye.slash.fill")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(tileFG)
                    } else if tab.url == nil {
                        Image(systemName: "house.fill")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(tileFG)
                    } else {
                        Text(VerticalTabBadgeHelper.monogram(for: tab))
                            .font(.system(size: 14.5, weight: .black, design: .monospaced))
                            .foregroundStyle(tileFG)
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(isActive ? accent : pillBorder, lineWidth: isActive ? 2.2 : 0.85)
                )
                .shadow(color: isActive ? accent.opacity(0.32) : shadowColor, radius: isActive ? 6 : 4, y: 2)

                // Subtle color-coded group dot tucked on top-right corner
                if let gColor = groupColor {
                    Circle()
                        .fill(gColor)
                        .frame(width: 9, height: 9)
                        .overlay(
                            Circle()
                                .stroke(isLightBackdrop ? Color.white : Color(red: 0.12, green: 0.12, blue: 0.14), lineWidth: 1.5)
                        )
                        .offset(x: 2.5, y: -2.5)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title.isEmpty ? "Start Page" : tab.title)
        .contextMenu {
            if !manager.tabGroups.isEmpty {
                Menu("Move to Group") {
                    ForEach(manager.tabGroups) { g in
                        Button(g.name) {
                            manager.assignTab(tab, toGroup: g.id)
                        }
                    }
                    if tab.groupID != nil {
                        Divider()
                        Button("Remove from Group") {
                            manager.assignTab(tab, toGroup: nil)
                        }
                    }
                }
            }
            Button(role: .destructive, action: onClose) {
                Label("Close Tab", systemImage: "xmark")
            }
        }
    }
}

// MARK: - Opaque App Switcher Privacy Veil & Biometric Lock for Private Tabs
private struct PrivateBrowsingLockVeil: View {
    let biometricLabel: String
    let biometricSymbol: String
    let isInteractiveUnlock: Bool
    let isAuthenticating: Bool
    let onUnlock: () -> Void
    let onSwitchToNormal: () -> Void

    var body: some View {
        ZStack {
            // 100% opaque backdrop so zero pixels of any Private Tab appear in iOS App Switcher snapshots
            LinearGradient(
                colors: [
                    Color(red: 0x0C / 255.0, green: 0x0B / 255.0, blue: 0x12 / 255.0),
                    Color(red: 0x16 / 255.0, green: 0x12 / 255.0, blue: 0x24 / 255.0),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 16) {
                ZStack {
                    Circle()
                        .fill(BrowserTheme.purple.opacity(0.16))
                        .frame(width: 82, height: 82)
                    Circle()
                        .stroke(BrowserTheme.purple.opacity(0.50), lineWidth: 1.5)
                        .frame(width: 82, height: 82)
                    Image(systemName: isInteractiveUnlock ? biometricSymbol : "eye.slash.fill")
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundStyle(BrowserTheme.purple)
                }

                Text("PRIVATE BROWSING")
                    .font(.system(size: 16, weight: .black, design: .monospaced))
                    .foregroundStyle(BrowserTheme.text)
                    .tracking(1.4)

                Text(isInteractiveUnlock ? "Locked to protect your privacy" : "Screen hidden in App Switcher")
                    .font(.system(size: 12.5, design: .monospaced))
                    .foregroundStyle(BrowserTheme.dim)

                if isInteractiveUnlock {
                    VStack(spacing: 10) {
                        Button(action: onUnlock) {
                            HStack(spacing: 8) {
                                Image(systemName: biometricSymbol)
                                    .font(.system(size: 15, weight: .bold))
                                Text(isAuthenticating ? "Authenticating…" : "Unlock with \(biometricLabel)")
                                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                            }
                            .foregroundStyle(BrowserTheme.bg)
                            .padding(.horizontal, 22)
                            .padding(.vertical, 12)
                            .background(BrowserTheme.purple)
                            .clipShape(Capsule())
                        }
                        .disabled(isAuthenticating)

                        Button(action: onSwitchToNormal) {
                            Text("Switch to Normal Tab")
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .foregroundStyle(BrowserTheme.dim)
                                .padding(.vertical, 6)
                        }
                    }
                    .padding(.top, 8)
                }
            }
            .padding(24)
        }
        .preferredColorScheme(.dark)
    }
}
