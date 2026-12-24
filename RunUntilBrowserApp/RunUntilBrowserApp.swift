import SwiftUI
import UIKit
import UniformTypeIdentifiers
import ChromiumWebKit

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
    @State private var showSettingsSheet: Bool = false
    @State private var showDevToolsSheet: Bool = false
    @State private var showSiteInspectorSheet: Bool = false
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
            showSettingsSheet: $showSettingsSheet,
            showDevToolsSheet: $showDevToolsSheet,
            showSiteInspectorSheet: $showSiteInspectorSheet,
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
            SiteInspectorSheet(manager: manager, tab: activeTab) {
                showSiteInspectorSheet = false
            }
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
            LibrarySheet(manager: manager) { chosenURL in
                showLibrarySheet = false
                omniboxText = chosenURL.absoluteString
                manager.loadURL(chosenURL)
            }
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
    }
}

// Observes the active tab's @Published properties cleanly
private struct ActiveTabObservedView: View {
    @Environment(\.horizontalSizeClass) private var hSizeClass
    @ObservedObject var manager: BrowserManager
    @ObservedObject var tab: BrowserTab
    @Binding var omniboxText: String
    var omniboxFocused: FocusState<Bool>.Binding
    @Binding var showTabsSheet: Bool
    @Binding var showLibrarySheet: Bool
    @Binding var showSettingsSheet: Bool
    @Binding var showDevToolsSheet: Bool
    @Binding var showSiteInspectorSheet: Bool
    @Binding var shareURL: URL?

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
                                    omniboxBar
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
                            .background(topChromeBg.ignoresSafeArea(edges: [.top, .horizontal]))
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
                    // Top safe-area + iPad Tab Strip + Top Omnibox share Safari-style dynamic <meta name="theme-color"> tint!
                    VStack(spacing: 0) {
                        if hSizeClass == .regular {
                            iPadTabStrip
                            Rectangle().fill(topChromeBorder).frame(height: 1)
                        }

                        if !useBottomOmnibox {
                            omniboxBar
                            progressDivider
                        } else if hSizeClass != .regular {
                            // Keep a 1pt anchor so the iOS status bar safe area still receives the dynamic theme-color tint.
                            Color.clear.frame(height: 1)
                        }
                    }
                    .background(topChromeBg.ignoresSafeArea(edges: [.top, .horizontal]))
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
                    omniboxBar
                }

                // Bottom Browser Navigation Bar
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
                        if tab.url != nil {
                            Button {
                                manager.toggleCurrentBookmark()
                            } label: {
                                Label(
                                    manager.isBookmarked(tab.url) ? "Remove Bookmark" : "Add Bookmark",
                                    systemImage: manager.isBookmarked(tab.url) ? "star.slash" : "star"
                                )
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
                                tab.printCurrentPage()
                            } label: {
                                Label("Print Page…", systemImage: "printer")
                            }
                            Divider()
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
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(BrowserTheme.text)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .accessibilityLabel("Browser Menu")
                }
                .padding(.vertical, 6)
                .background(BrowserTheme.surface.ignoresSafeArea(edges: [.bottom, .horizontal]))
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
        }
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

    private var omniboxBar: some View {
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
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 7)
        .background(useBottomOmnibox ? BrowserTheme.surface : Color.clear)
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

// MARK: - Multi-Tab Switcher Sheet
private struct TabsSwitcherSheet: View {
    @ObservedObject var manager: BrowserManager
    let onDone: () -> Void
    @State private var tabQuery: String = ""

    private var filteredTabs: [BrowserTab] {
        let q = tabQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return manager.tabs }
        return manager.tabs.filter { t in
            t.title.lowercased().contains(q) || (t.url?.absoluteString.lowercased().contains(q) ?? false)
        }
    }

    var body: some View {
        ZStack {
            BrowserTheme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Text("TABS (\(manager.tabs.count))")
                        .font(.system(.headline, design: .monospaced).weight(.bold))
                        .foregroundStyle(BrowserTheme.amber)
                    Spacer()
                    if !manager.recentlyClosedTabs.isEmpty {
                        Button {
                            _ = manager.reopenLastClosedTab()
                            onDone()
                        } label: {
                            Label("Reopen", systemImage: "arrow.uturn.backward")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(BrowserTheme.green)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(BrowserTheme.green.opacity(0.14))
                                .clipShape(RoundedRectangle(cornerRadius: 7))
                        }
                    }
                    Button {
                        _ = manager.newTab(isPrivate: true)
                        onDone()
                    } label: {
                        Label("Private", systemImage: "eye.slash")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(BrowserTheme.purple)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(BrowserTheme.purple.opacity(0.15))
                            .clipShape(RoundedRectangle(cornerRadius: 7))
                    }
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
                    Button("Done", action: onDone)
                        .font(.system(.subheadline, design: .monospaced).weight(.bold))
                        .foregroundStyle(BrowserTheme.text)
                        .padding(.leading, 6)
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
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(filteredTabs) { tab in
                            TabCard(
                                tab: tab,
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
                    .padding(14)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

private struct TabCard: View {
    @ObservedObject var tab: BrowserTab
    let isActive: Bool
    let onSelect: () -> Void
    let onClose: () -> Void

    var body: some View {
        let accent = tab.isPrivate ? BrowserTheme.purple : BrowserTheme.amber
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Image(systemName: tab.isPrivate ? "eye.slash.fill" : "globe")
                        .font(.caption2)
                        .foregroundStyle(accent)
                    Text(tab.title.isEmpty ? "Start Page" : tab.title)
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

                if let thumb = tab.thumbnail {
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
    }
}

// MARK: - Bookmarks, History & Downloads Sheet
private struct LibrarySheet: View {
    @ObservedObject var manager: BrowserManager
    let onOpen: (URL) -> Void
    @State private var segment = 0
    @State private var shareDownloadURL: URL? = nil

    var body: some View {
        ZStack {
            BrowserTheme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Picker("", selection: $segment) {
                        Text("Bookmarks (\(manager.bookmarks.count))").tag(0)
                        Text("History (\(manager.history.count))").tag(1)
                        Text("Downloads (\(manager.downloads.count))").tag(2)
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
                    Button(role: .destructive) {
                        manager.clearAllWebsiteData()
                    } label: {
                        Label("Clear All Cookies, Cache & History", systemImage: "trash")
                    }
                }

                Section("Appearance & Ergonomics") {
                    Toggle("Bottom Address Bar (One-Handed iPhone)", isOn: $manager.settings.bottomAddressBar)
                        .tint(BrowserTheme.amber)
                    Text("Places the URL & search bar near your thumb on iPhone while keeping the desktop tab strip at the top on iPad. External keyboard shortcuts (⌘T, ⌘W, ⌘L, ⌘R, ⌘F, ⌘\\) are always active.")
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
