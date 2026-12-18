import SwiftUI
import UIKit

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
    @Published public var activeBackend: CREngineBackend = .webkit

    public let webView: CRWebView

    public init(backend: CREngineBackend = .webkit) {
        let cfg = CRWebViewConfiguration(engineBackend: backend)
        cfg.blockThirdPartyCookiesByDefault = true
        self.webView = CRWebView(configuration: cfg)
        self.activeBackend = webView.activeBackend
        self.webView.navigationDelegate = self
    }

    public func load(_ url: URL) {
        currentURL = url
        webView.load(URLRequest(url: url))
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
        currentURL = url ?? webView.url
        currentTitle = webView.title ?? ""
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
    }

    public func webView(_ webView: CRWebView, didFailWithError error: Error) {
        isLoading = false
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

    private let curatedLinks: [(String, String)] = [
        ("WPT Web Platform Samplers", "https://www.januschka.com/ios-samplers/"),
        ("OpenSurf Engine Architecture", "https://www.januschka.com/opensurf-ios/engine.html"),
        ("MDN Web Docs", "https://developer.mozilla.org/"),
        ("Web Platform Tests (wpt.fyi)", "https://wpt.fyi/")
    ]

    public init() {}

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Mandatory EBE Rule #2 & #3: visible URL/domain bar + Open in Default Browser button
                HStack(spacing: 8) {
                    Image(systemName: (controller.currentURL?.scheme == "https") ? "lock.fill" : "globe")
                        .font(.footnote)
                        .foregroundStyle((controller.currentURL?.scheme == "https") ? .green : .secondary)

                    TextField("Enter https:// URL", text: $urlInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                        .keyboardType(.URL)
                        .submitLabel(.go)
                        .onSubmit { loadInput() }

                    Button {
                        controller.openInDefaultBrowser()
                    } label: {
                        Image(systemName: "safari")
                    }
                    .disabled(controller.currentURL == nil)
                    .accessibilityLabel("Open in Default Browser")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Color(.secondarySystemBackground))

                if controller.isLoading {
                    ProgressView()
                        .progressViewStyle(.linear)
                        .frame(height: 2)
                }

                // Mandatory EBE Rule #1: embedded browser viewport occupies majority of screen
                if controller.currentURL != nil {
                    CRWebViewRepresentable(webView: controller.webView)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        Section("OpenSurf Embed (EU In-App Browsing PoC)") {
                            LabeledContent("Active Backend", value: controller.activeBackend.rawValue)
                            LabeledContent("Default Browser Entitlement", value: "None (Embedded Only)")
                        }
                        Section("Load in Embedded Browser") {
                            ForEach(curatedLinks, id: \.1) { title, link in
                                Button(title) {
                                    urlInput = link
                                    if let u = URL(string: link) { controller.load(u) }
                                }
                            }
                        }
                    }
                }

                Divider()
                HStack {
                    Button { controller.webView.goBack() } label: { Image(systemName: "chevron.backward").frame(maxWidth: .infinity) }
                        .disabled(!controller.canGoBack)
                    Button { controller.webView.goForward() } label: { Image(systemName: "chevron.forward").frame(maxWidth: .infinity) }
                        .disabled(!controller.canGoForward)
                    Button { controller.webView.reload() } label: { Image(systemName: "arrow.clockwise").frame(maxWidth: .infinity) }
                        .disabled(controller.currentURL == nil)
                    Button {
                        controller.openInDefaultBrowser()
                    } label: {
                        Label("Default Browser", systemImage: "arrow.up.right.square")
                            .font(.footnote.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(controller.currentURL == nil)
                }
                .padding(.vertical, 10)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(controller.currentURL?.host ?? "OpenSurf Embed")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                }
            }
        }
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
