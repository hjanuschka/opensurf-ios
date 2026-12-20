import SwiftUI
import UIKit

// MARK: - RunUntil CI Design Tokens (static.januschka.com/AGENTS.md & refresh.css)
private enum RunUntilTheme {
    static let bg = Color(red: 0x12 / 255.0, green: 0x12 / 255.0, blue: 0x12 / 255.0)         // #121212
    static let card = Color(red: 0x1E / 255.0, green: 0x1E / 255.0, blue: 0x1E / 255.0)       // #1E1E1E
    static let surface = Color(red: 0x18 / 255.0, green: 0x18 / 255.0, blue: 0x18 / 255.0)    // #181818
    static let border = Color(red: 0x2A / 255.0, green: 0x2A / 255.0, blue: 0x2A / 255.0)     // #2A2A2A
    static let amber = Color(red: 0xFF / 255.0, green: 0xC1 / 255.0, blue: 0x07 / 255.0)      // #FFC107
    static let amberDim = Color(red: 0xE6 / 255.0, green: 0x8E / 255.0, blue: 0x0D / 255.0)   // #E68E0D
    static let green = Color(red: 0x4A / 255.0, green: 0xDE / 255.0, blue: 0x80 / 255.0)      // #4ADE80
    static let textPrimary = Color(red: 0xF3 / 255.0, green: 0xF4 / 255.0, blue: 0xF6 / 255.0)
    static let textDim = Color(red: 0x9C / 255.0, green: 0xA3 / 255.0, blue: 0xAF / 255.0)
}

/// Subtle RunUntil dotted technical grid + soft top amber radial glow (mirrors refresh.css).
private struct RunUntilBackdrop: View {
    var body: some View {
        ZStack(alignment: .top) {
            RunUntilTheme.bg.ignoresSafeArea()
            Canvas { ctx, size in
                let step: CGFloat = 24
                let dotColor = RunUntilTheme.amber.opacity(0.08)
                var y: CGFloat = 12
                while y < size.height {
                    var x: CGFloat = 12
                    while x < size.width {
                        ctx.fill(
                            Path(ellipseIn: CGRect(x: x, y: y, width: 2, height: 2)),
                            with: .color(dotColor)
                        )
                        x += step
                    }
                    y += step
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)

            RadialGradient(
                colors: [RunUntilTheme.amber.opacity(0.22), .clear],
                center: .top,
                startRadius: 10,
                endRadius: 280
            )
            .frame(height: 280)
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
    }
}

/// SwiftUI wrapper around `CRWebView` strictly enforcing Apple's 3 Embedded Browser Engine UI rules:
/// 1. Viewport occupies the majority of the screen
/// 2. Prominent host-owned URL / domain bar
/// 3. Dedicated button to open the current URL in the system default browser
@MainActor
public final class EmbeddedBrowserController: ObservableObject, CRNavigationDelegate {
    @Published public var currentURL: URL?
    @Published public var currentTitle: String = ""
    @Published public var isLoading: Bool = false
    @Published public var canGoBack: Bool = false
    @Published public var canGoForward: Bool = false
    @Published public var activeBackend: CREngineBackend
    @Published public var webViewID: UUID = UUID()
    @Published public var lastCookieSyncNotice: String?

    public private(set) var webView: CRWebView
    private var refreshControl: UIRefreshControl?

    public init(backend: CREngineBackend? = nil) {
        let initialBackend = backend ?? (CRBlinkEngineRegistry.isChromiumWebKitAvailable ? .chromiumBlinkBEK : .webkit)
        let cfg = CRWebViewConfiguration(engineBackend: initialBackend)
        cfg.blockThirdPartyCookiesByDefault = true
        let wv = CRWebView(configuration: cfg)
        self.webView = wv
        self.activeBackend = wv.activeBackend
        self.webView.navigationDelegate = self
        attachRefreshControl(to: wv)
    }

    private func attachRefreshControl(to wv: CRWebView) {
        guard let sv = wv.scrollView else { return }
        let rc = UIRefreshControl()
        rc.tintColor = UIColor(red: 1.0, green: 0xC1 / 255.0, blue: 0x07 / 255.0, alpha: 1.0)
        rc.addAction(UIAction { [weak self] _ in
            self?.webView.reload()
        }, for: .valueChanged)
        let darkBg = UIColor(red: 0x12 / 255.0, green: 0x12 / 255.0, blue: 0x12 / 255.0, alpha: 1.0)
        wv.backgroundColor = darkBg
        sv.backgroundColor = darkBg
        sv.bounces = true
        sv.alwaysBounceVertical = true
        sv.refreshControl = rc
        self.refreshControl = rc
    }

    public func switchBackend(to backend: CREngineBackend) {
        guard backend != activeBackend else { return }
        let previousBackend = activeBackend
        let resumeURL = currentURL ?? webView.url
        webView.navigationDelegate = nil
        refreshControl?.endRefreshing()
        let cfg = CRWebViewConfiguration(engineBackend: backend)
        cfg.blockThirdPartyCookiesByDefault = true
        let newWV = CRWebView(configuration: cfg)
        newWV.navigationDelegate = self
        attachRefreshControl(to: newWV)
        self.webView = newWV
        self.activeBackend = newWV.activeBackend
        self.canGoBack = false
        self.canGoForward = false
        self.webViewID = UUID()

        Task { @MainActor in
            let count = await CRBlinkEngineRegistry.syncCookies(from: previousBackend, to: backend)
            self.lastCookieSyncNotice = "synced \(count) cookie\(count == 1 ? "" : "s")"
            if let resumeURL {
                self.load(resumeURL)
            }
        }
    }

    public func load(_ url: URL) {
        currentURL = url
        webView.load(URLRequest(url: url))
    }

    public func goHome() {
        webView.stopLoading()
        refreshControl?.endRefreshing()
        currentURL = nil
        currentTitle = ""
        isLoading = false
        canGoBack = false
        canGoForward = false
    }

    public func openInDefaultBrowser() {
        guard let url = currentURL ?? webView.url else { return }
        UIApplication.shared.open(url)
    }

    public func webView(_ webView: CRWebView, didStartProvisionalNavigation url: URL?) {
        isLoading = true
        if let url { currentURL = url }
    }

    public func webView(_ webView: CRWebView, didFinish url: URL?) {
        isLoading = false
        refreshControl?.endRefreshing()
        currentURL = url ?? webView.url
        currentTitle = webView.title ?? ""
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
    }

    public func webView(_ webView: CRWebView, didFailWithError error: Error) {
        isLoading = false
        refreshControl?.endRefreshing()
    }
}

public struct CRWebViewRepresentable: UIViewRepresentable {
    public let webView: CRWebView
    public func makeUIView(context: Context) -> CRWebView { webView }
    public func updateUIView(_ uiView: CRWebView, context: Context) {}
}

public struct OpenSurfEmbedRootView: View {
    @StateObject private var controller = EmbeddedBrowserController()
    @State private var urlInput: String = "https://www.januschka.com/ios-samplers/"
    @State private var didApplyLaunchArg: Bool = false

    private let curatedLinks: [(title: String, tag: String, url: String)] = [
        ("WPT Web Platform Samplers", "14/14", "https://www.januschka.com/ios-samplers/"),
        ("Speedometer 3.1 Benchmark", "PERF", "https://browserbench.org/Speedometer3.1/"),
        ("OpenSurf Engine Architecture", "DOCS", "https://www.januschka.com/opensurf-ios/engine.html"),
        ("MDN Web Docs", "REF", "https://developer.mozilla.org/"),
        ("Web Platform Tests (wpt.fyi)", "WPT", "https://wpt.fyi/")
    ]

    public init() {}

    private var engineBadgeText: String {
        if controller.activeBackend == .chromiumBlinkBEK {
            let ver = CRBlinkEngineRegistry.chromiumVersion ?? "162"
            let jit = CRBlinkEngineRegistry.isBlinkJITEnabled ? "JIT" : "JITless"
            return "BLINK \(ver) · \(jit)"
        }
        return "APPLE WKWEBVIEW"
    }

    public var body: some View {
        ZStack {
            RunUntilBackdrop()

            VStack(spacing: 0) {
                // Mandatory EBE Rule #2 & #3: prominent host-owned URL bar + Open in Default Browser button
                HStack(spacing: 8) {
                    Image(systemName: (controller.currentURL?.scheme == "https") ? "lock.fill" : "terminal")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle((controller.currentURL?.scheme == "https") ? RunUntilTheme.green : RunUntilTheme.amber)

                    TextField("https://", text: $urlInput)
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(RunUntilTheme.textPrimary)
                        .tint(RunUntilTheme.amber)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                        .keyboardType(.URL)
                        .submitLabel(.go)
                        .onSubmit { loadInput() }

                    Button {
                        controller.openInDefaultBrowser()
                    } label: {
                        Image(systemName: "safari")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(controller.currentURL == nil ? RunUntilTheme.textDim.opacity(0.4) : RunUntilTheme.amber)
                    }
                    .disabled(controller.currentURL == nil)
                    .accessibilityLabel("Open in Default Browser")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(RunUntilTheme.card)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(RunUntilTheme.border, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 6)

                // RunUntil CI Engine Strip (Live Blink BEK <-> WebKit switcher + cookie sync indicator)
                HStack(spacing: 8) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(controller.activeBackend == .chromiumBlinkBEK ? RunUntilTheme.amber : RunUntilTheme.textDim)
                            .frame(width: 6, height: 6)
                        Text(engineBadgeText)
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .foregroundStyle(controller.activeBackend == .chromiumBlinkBEK ? RunUntilTheme.amber : RunUntilTheme.textPrimary)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(RunUntilTheme.card)
                    .overlay(
                        Capsule().stroke(
                            controller.activeBackend == .chromiumBlinkBEK
                                ? RunUntilTheme.amber.opacity(0.45)
                                : RunUntilTheme.border,
                            lineWidth: 1
                        )
                    )
                    .clipShape(Capsule())

                    if let notice = controller.lastCookieSyncNotice {
                        Text(notice)
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .foregroundStyle(RunUntilTheme.green)
                            .lineLimit(1)
                    }

                    Spacer()

                    // Custom RunUntil dark/amber engine toggle
                    HStack(spacing: 2) {
                        engineToggleButton(title: "Blink", backend: .chromiumBlinkBEK)
                        engineToggleButton(title: "WebKit", backend: .webkit)
                    }
                    .padding(2)
                    .background(RunUntilTheme.card)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(RunUntilTheme.border, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .disabled(!CRBlinkEngineRegistry.isChromiumWebKitAvailable)
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 6)

                if controller.isLoading {
                    ProgressView()
                        .progressViewStyle(.linear)
                        .tint(RunUntilTheme.amber)
                        .frame(height: 2)
                } else {
                    Rectangle()
                        .fill(RunUntilTheme.border)
                        .frame(height: 1)
                }

                // Mandatory EBE Rule #1: embedded browser viewport occupies majority of screen
                if controller.currentURL != nil {
                    CRWebViewRepresentable(webView: controller.webView)
                        .id(controller.webViewID)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    runUntilDashboard
                }

                // RunUntil CI Bottom Navigation Chrome
                Rectangle()
                    .fill(RunUntilTheme.border)
                    .frame(height: 1)

                HStack(spacing: 0) {
                    toolbarIcon("chevron.backward", enabled: controller.canGoBack) {
                        controller.webView.goBack()
                    }
                    toolbarIcon("chevron.forward", enabled: controller.canGoForward) {
                        controller.webView.goForward()
                    }
                    toolbarIcon("arrow.clockwise", enabled: controller.currentURL != nil) {
                        controller.webView.reload()
                    }
                    toolbarIcon("magnifyingglass", enabled: controller.currentURL != nil) {
                        controller.webView.findInteraction?.presentFindNavigator(showingReplace: false)
                    }
                    .accessibilityIdentifier("findInPageButton")
                    toolbarIcon("square.grid.2x2", enabled: controller.currentURL != nil) {
                        controller.goHome()
                    }
                    Button {
                        controller.openInDefaultBrowser()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.up.right.square")
                            Text("Default")
                                .lineLimit(1)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .font(.system(.caption2, design: .monospaced).weight(.bold))
                        .foregroundStyle(controller.currentURL == nil ? RunUntilTheme.textDim.opacity(0.4) : RunUntilTheme.amber)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(RunUntilTheme.card)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(controller.currentURL == nil ? RunUntilTheme.border : RunUntilTheme.amber.opacity(0.45), lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .disabled(controller.currentURL == nil)
                    .padding(.trailing, 12)
                }
                .padding(.vertical, 8)
                .background(RunUntilTheme.surface)
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: controller.currentURL) { _, newURL in
            if let s = newURL?.absoluteString, !s.isEmpty {
                urlInput = s
            }
        }
        .onAppear {
            guard !didApplyLaunchArg else { return }
            didApplyLaunchArg = true
            for arg in ProcessInfo.processInfo.arguments {
                if arg.hasPrefix("--auto-url=") {
                    let raw = String(arg.dropFirst("--auto-url=".count))
                    if let u = URL(string: raw) {
                        urlInput = raw
                        controller.load(u)
                    }
                } else if arg == "--engine=webkit" {
                    controller.switchBackend(to: .webkit)
                }
            }
        }
    }

    private func engineToggleButton(title: String, backend: CREngineBackend) -> some View {
        let active = controller.activeBackend == backend
        return Button {
            controller.switchBackend(to: backend)
        } label: {
            Text(title)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(active ? RunUntilTheme.bg : RunUntilTheme.textDim)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(active ? RunUntilTheme.amber : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 4))
        }
    }

    private func toolbarIcon(_ name: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(enabled ? RunUntilTheme.textPrimary : RunUntilTheme.textDim.opacity(0.35))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .disabled(!enabled)
    }

    private var runUntilDashboard: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Header card
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("OPENSURF // EMBED")
                            .font(.system(.title3, design: .monospaced).weight(.bold))
                            .foregroundStyle(RunUntilTheme.textPrimary)
                        Spacer()
                        Text("EU EBE")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(RunUntilTheme.bg)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(RunUntilTheme.amber)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                    Text("4-process Chromium/Blink BrowserEngineKit host with zero-restart WebKit fallback & live cookie handoff.")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(RunUntilTheme.textDim)

                    Divider().overlay(RunUntilTheme.border).padding(.vertical, 4)

                    HStack(spacing: 12) {
                        telemetryPill("ENGINE", controller.activeBackend == .chromiumBlinkBEK ? "BLINK BEK" : "WKWEBVIEW", RunUntilTheme.amber)
                        telemetryPill("SDK", CRBlinkEngineRegistry.isChromiumWebKitAvailable ? "LINKED" : "FALLBACK", RunUntilTheme.green)
                        telemetryPill("MODE", "EMBEDDED", RunUntilTheme.textPrimary)
                    }
                }
                .padding(14)
                .background(RunUntilTheme.card)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(RunUntilTheme.border, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .shadow(color: .black.opacity(0.45), radius: 14, y: 6)

                Text("SAMPLERS & BENCHMARKS")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(RunUntilTheme.amber)
                    .padding(.top, 4)

                VStack(spacing: 8) {
                    ForEach(curatedLinks, id: \.url) { item in
                        Button {
                            urlInput = item.url
                            if let u = URL(string: item.url) { controller.load(u) }
                        } label: {
                            HStack(spacing: 10) {
                                Text(item.tag)
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundStyle(RunUntilTheme.amber)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 3)
                                    .background(RunUntilTheme.amber.opacity(0.14))
                                    .clipShape(RoundedRectangle(cornerRadius: 4))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                        .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                                        .foregroundStyle(RunUntilTheme.textPrimary)
                                    Text(item.url)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(RunUntilTheme.textDim)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: "arrow.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(RunUntilTheme.amber)
                            }
                            .padding(12)
                            .background(RunUntilTheme.card)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(RunUntilTheme.border, lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }

                Text("RunUntil Technologies GmbH · ChromiumWebKit.xcframework")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(RunUntilTheme.textDim.opacity(0.65))
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 12)
            }
            .padding(14)
        }
    }

    private func telemetryPill(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(RunUntilTheme.textDim)
            Text(value)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func loadInput() {
        let trimmed = urlInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidate = trimmed.contains("://") ? trimmed : "https://\(trimmed)"
        if let u = URL(string: candidate) {
            controller.load(u)
        }
    }
}

@main
struct OpenSurfEmbedApp: App {
    var body: some Scene {
        WindowGroup {
            OpenSurfEmbedRootView()
        }
    }
}
