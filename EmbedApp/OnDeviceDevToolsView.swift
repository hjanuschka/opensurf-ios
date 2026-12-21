import Foundation
import SwiftUI
#if canImport(ChromiumWebKit)
import ChromiumWebKit
#endif

private enum DevToolsTheme {
    static let bg = Color(red: 0x12 / 255.0, green: 0x12 / 255.0, blue: 0x12 / 255.0)
    static let card = Color(red: 0x1E / 255.0, green: 0x1E / 255.0, blue: 0x1E / 255.0)
    static let surface = Color(red: 0x18 / 255.0, green: 0x18 / 255.0, blue: 0x18 / 255.0)
    static let border = Color(red: 0x2A / 255.0, green: 0x2A / 255.0, blue: 0x2A / 255.0)
    static let amber = Color(red: 0xFF / 255.0, green: 0xC1 / 255.0, blue: 0x07 / 255.0)
    static let green = Color(red: 0x4A / 255.0, green: 0xDE / 255.0, blue: 0x80 / 255.0)
    static let red = Color(red: 0xF8 / 255.0, green: 0x71 / 255.0, blue: 0x71 / 255.0)
    static let blue = Color(red: 0x60 / 255.0, green: 0xA5 / 255.0, blue: 0xFA / 255.0)
    static let text = Color(red: 0xF3 / 255.0, green: 0xF4 / 255.0, blue: 0xF6 / 255.0)
    static let dim = Color(red: 0x9C / 255.0, green: 0xA3 / 255.0, blue: 0xAF / 255.0)
}

public struct CDPConsoleEntry: Identifiable {
    public let id = UUID()
    public let level: String
    public let text: String
    public let timestamp: String
}

public struct CDPNetworkEntry: Identifiable {
    public let id: String
    public let method: String
    public let url: String
    public var status: Int?
    public var type: String
    public var failedReason: String?
}

/// Native Swift loopback Chrome DevTools Protocol (`ws://127.0.0.1:9222`) client
/// powering the on-device Web Inspector inside `OpenSurfEmbed`.
@MainActor
public final class OnDeviceCDPClient: ObservableObject {
    @Published public var isConnected: Bool = false
    @Published public var statusText: String = "Connecting to 127.0.0.1:9222..."
    @Published public var targetTitle: String = ""
    @Published public var targetURL: String = ""
    @Published public var consoleEntries: [CDPConsoleEntry] = []
    @Published public var networkEntries: [CDPNetworkEntry] = []
    @Published public var domSummary: String = ""
    @Published public var webAuthnSummary: String = ""

    private var wsTask: URLSessionWebSocketTask?
    private var nextCmdId: Int = 1
    private var pendingCallbacks: [Int: ([String: Any]) -> Void] = [:]
    private let session = URLSession(configuration: .ephemeral)
    private var isReceiving = false

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    public init() {}

    public func connect(port: UInt16 = 9222) {
        disconnect()
        #if canImport(ChromiumWebKit)
        if !CWKRuntime.isRemoteDebuggingEnabled {
            CWKRuntime.startRemoteDebugging(onPort: port)
        }
        #endif
        statusText = "Discovering CDP page target on 127.0.0.1:\(port)..."
        Task { [weak self] in
            guard let self else { return }
            let listURL = URL(string: "http://127.0.0.1:\(port)/json/list")!
            for attempt in 1...12 {
                do {
                    let (data, _) = try await self.session.data(from: listURL)
                    if let arr = try JSONSerialization.jsonObject(with: data) as? [[String: Any]],
                       let target = arr.first(where: { ($0["type"] as? String) == "page" && ($0["webSocketDebuggerUrl"] as? String) != nil }),
                       let wsStr = target["webSocketDebuggerUrl"] as? String,
                       let wsURL = URL(string: wsStr) {
                        self.targetTitle = (target["title"] as? String) ?? "Active Blink Tab"
                        self.targetURL = (target["url"] as? String) ?? ""
                        self.openWebSocket(wsURL)
                        return
                    }
                } catch {
                    if attempt == 12 {
                        self.statusText = "CDP unavailable on :\(port) — load a Blink page first."
                    }
                }
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
        }
    }

    public func disconnect() {
        isReceiving = false
        wsTask?.cancel(with: .goingAway, reason: nil)
        wsTask = nil
        isConnected = false
        pendingCallbacks.removeAll()
    }

    private func openWebSocket(_ url: URL) {
        let task = session.webSocketTask(with: url)
        self.wsTask = task
        task.resume()
        self.isConnected = true
        self.statusText = "Connected · \(url.lastPathComponent.prefix(12))"
        self.isReceiving = true
        receiveLoop()

        send(method: "Runtime.enable")
        send(method: "Network.enable")
        send(method: "DOM.enable")
        appendConsole(level: "info", text: "Attached to Blink DevTools over loopback CDP (\(url.absoluteString))")
        refreshDOMAndPasskeys()
        evaluate("navigator.userAgent")
        evaluate("PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable()")
    }

    private func receiveLoop() {
        guard isReceiving, let wsTask else { return }
        wsTask.receive { [weak self] result in
            Task { @MainActor [weak self] in
                guard let self, self.isReceiving else { return }
                switch result {
                case .success(let message):
                    switch message {
                    case .string(let s):
                        self.handleIncomingJSON(s)
                    case .data(let d):
                        if let s = String(data: d, encoding: .utf8) {
                            self.handleIncomingJSON(s)
                        }
                    @unknown default:
                        break
                    }
                    self.receiveLoop()
                case .failure(let err):
                    self.isConnected = false
                    self.statusText = "Disconnected: \(err.localizedDescription)"
                }
            }
        }
    }

    private func handleIncomingJSON(_ jsonStr: String) {
        guard let data = jsonStr.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return
        }
        if let id = obj["id"] as? Int, let cb = pendingCallbacks.removeValue(forKey: id) {
            cb(obj)
            return
        }
        guard let method = obj["method"] as? String,
              let params = obj["params"] as? [String: Any] else {
            return
        }
        switch method {
        case "Runtime.consoleAPICalled":
            let type = (params["type"] as? String) ?? "log"
            let args = (params["args"] as? [[String: Any]]) ?? []
            let msg = args.map { arg -> String in
                if let val = arg["value"] { return "\(val)" }
                if let desc = arg["description"] as? String { return desc }
                return (arg["type"] as? String) ?? "undefined"
            }.joined(separator: " ")
            appendConsole(level: type, text: msg)

        case "Network.requestWillBeSent":
            let reqId = (params["requestId"] as? String) ?? UUID().uuidString
            let req = params["request"] as? [String: Any]
            let url = (req?["url"] as? String) ?? ""
            let httpMethod = (req?["method"] as? String) ?? "GET"
            let type = (params["type"] as? String) ?? "Other"
            if !url.isEmpty {
                networkEntries.insert(
                    CDPNetworkEntry(id: reqId, method: httpMethod, url: url, status: nil, type: type, failedReason: nil),
                    at: 0
                )
                if networkEntries.count > 120 { networkEntries.removeLast() }
            }

        case "Network.responseReceived":
            if let reqId = params["requestId"] as? String,
               let resp = params["response"] as? [String: Any],
               let status = resp["status"] as? Int,
               let idx = networkEntries.firstIndex(where: { $0.id == reqId }) {
                networkEntries[idx].status = status
            }

        case "Network.loadingFailed":
            if let reqId = params["requestId"] as? String,
               let idx = networkEntries.firstIndex(where: { $0.id == reqId }) {
                let errText = (params["errorText"] as? String) ?? "BLOCKED"
                let blocked = params["blockedReason"] as? String
                networkEntries[idx].failedReason = blocked ?? errText
            }

        default:
            break
        }
    }

    public func send(method: String, params: [String: Any] = [:], completion: (([String: Any]) -> Void)? = nil) {
        guard let wsTask else { return }
        let id = nextCmdId
        nextCmdId += 1
        if let completion {
            pendingCallbacks[id] = completion
        }
        let payload: [String: Any] = ["id": id, "method": method, "params": params]
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let str = String(data: data, encoding: .utf8) else {
            return
        }
        wsTask.send(.string(str)) { _ in }
    }

    public func evaluate(_ expression: String) {
        let trimmed = expression.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        appendConsole(level: "eval", text: "> \(trimmed)")
        send(
            method: "Runtime.evaluate",
            params: [
                "expression": trimmed,
                "awaitPromise": true,
                "returnByValue": true
            ]
        ) { [weak self] resp in
            guard let self else { return }
            if let result = resp["result"] as? [String: Any] {
                if let ex = result["exceptionDetails"] as? [String: Any] {
                    let msg = (ex["text"] as? String) ?? "Exception"
                    self.appendConsole(level: "error", text: msg)
                    return
                }
                if let r = result["result"] as? [String: Any] {
                    if let v = r["value"] {
                        self.appendConsole(level: "result", text: "\(v)")
                    } else if let desc = r["description"] as? String {
                        self.appendConsole(level: "result", text: desc)
                    } else {
                        self.appendConsole(level: "result", text: (r["type"] as? String) ?? "undefined")
                    }
                }
            }
        }
    }

    public func refreshDOMAndPasskeys() {
        let domJS = """
        (() => {
          const els = document.getElementsByTagName('*').length;
          const scripts = document.scripts.length;
          const links = document.links.length;
          const cookies = document.cookie ? document.cookie.split(';').length : 0;
          const lsKeys = (() => { try { return Object.keys(localStorage).length; } catch { return 0; } })();
          return JSON.stringify({
            title: document.title,
            url: location.href,
            origin: location.origin,
            elements: els,
            scripts,
            links,
            cookies,
            localStorageKeys: lsKeys,
            userAgent: navigator.userAgent
          }, null, 2);
        })()
        """
        send(method: "Runtime.evaluate", params: ["expression": domJS, "returnByValue": true]) { [weak self] resp in
            if let r = (resp["result"] as? [String: Any])?["result"] as? [String: Any],
               let v = r["value"] as? String {
                self?.domSummary = v
            }
        }

        let authnJS = """
        (async () => {
          if (typeof PublicKeyCredential === 'undefined') return 'PublicKeyCredential unavailable';
          const uvpaa = await PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable();
          const cma = await PublicKeyCredential.isConditionalMediationAvailable();
          let caps = {};
          if (typeof PublicKeyCredential.getClientCapabilities === 'function') {
            caps = await PublicKeyCredential.getClientCapabilities();
          }
          return JSON.stringify({
            bridge: 'CWKAuthenticatorImpl -> ASAuthorizationController',
            isSecureContext: window.isSecureContext,
            userVerifyingPlatformAuthenticator: uvpaa,
            conditionalMediation: cma,
            passkeyPlatformAuthenticator: caps.passkeyPlatformAuthenticator ?? null,
            hybridTransport: caps.hybridTransport ?? null
          }, null, 2);
        })()
        """
        send(method: "Runtime.evaluate", params: ["expression": authnJS, "awaitPromise": true, "returnByValue": true]) { [weak self] resp in
            if let r = (resp["result"] as? [String: Any])?["result"] as? [String: Any],
               let v = r["value"] as? String {
                self?.webAuthnSummary = v
            }
        }
    }

    private func appendConsole(level: String, text: String) {
        let ts = Self.timeFormatter.string(from: Date())
        consoleEntries.append(CDPConsoleEntry(level: level, text: text, timestamp: ts))
        if consoleEntries.count > 200 {
            consoleEntries.removeFirst()
        }
    }
}

public struct OnDeviceDevToolsSheet: View {
    @StateObject private var cdp = OnDeviceCDPClient()
    @State private var selectedTab: Int = 0
    @State private var jsInput: String = "navigator.userAgent"
    let onClose: () -> Void

    private let quickSnippets: [(label: String, js: String)] = [
        ("UA", "navigator.userAgent"),
        ("Passkeys", "PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable()"),
        ("DOM Count", "document.querySelectorAll('*').length"),
        ("Highlight H1", "document.querySelectorAll('h1,h2').forEach(e=>e.style.outline='2px solid #FFC107'); 'Highlighted headings'")
    ]

    public var body: some View {
        ZStack {
            DevToolsTheme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                // Header
                HStack(spacing: 10) {
                    Circle()
                        .fill(cdp.isConnected ? DevToolsTheme.green : DevToolsTheme.amber)
                        .frame(width: 8, height: 8)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("ON-DEVICE CHROME DEVTOOLS")
                            .font(.system(.subheadline, design: .monospaced).weight(.bold))
                            .foregroundStyle(DevToolsTheme.amber)
                        Text(cdp.statusText)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(DevToolsTheme.dim)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button("Done") {
                        cdp.disconnect()
                        onClose()
                    }
                    .font(.system(.subheadline, design: .monospaced).weight(.bold))
                    .foregroundStyle(DevToolsTheme.amber)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(DevToolsTheme.surface)

                // Tab bar
                HStack(spacing: 6) {
                    tabButton("Console (\(cdp.consoleEntries.count))", index: 0)
                    tabButton("Network (\(cdp.networkEntries.count))", index: 1)
                    tabButton("DOM & Passkeys", index: 2)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(DevToolsTheme.bg)

                Rectangle().fill(DevToolsTheme.border).frame(height: 1)

                if selectedTab == 0 {
                    consoleTab
                } else if selectedTab == 1 {
                    networkTab
                } else {
                    domTab
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            cdp.connect(port: 9222)
        }
        .onDisappear {
            cdp.disconnect()
        }
    }

    private func tabButton(_ title: String, index: Int) -> some View {
        let active = selectedTab == index
        return Button {
            selectedTab = index
            if index == 2 { cdp.refreshDOMAndPasskeys() }
        } label: {
            Text(title)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(active ? DevToolsTheme.bg : DevToolsTheme.dim)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(active ? DevToolsTheme.amber : DevToolsTheme.card)
                .clipShape(RoundedRectangle(cornerRadius: 6))
        }
    }

    private var consoleTab: some View {
        VStack(spacing: 0) {
            // Quick eval chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(quickSnippets, id: \.label) { chip in
                        Button {
                            jsInput = chip.js
                            cdp.evaluate(chip.js)
                        } label: {
                            Text(chip.label)
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(DevToolsTheme.amber)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(DevToolsTheme.amber.opacity(0.14))
                                .clipShape(Capsule())
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    ForEach(cdp.consoleEntries) { entry in
                        HStack(alignment: .top, spacing: 8) {
                            Text(entry.timestamp)
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundStyle(DevToolsTheme.dim)
                            Text(entry.text)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(colorForLevel(entry.level))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(8)
                        .background(DevToolsTheme.card)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            }

            Rectangle().fill(DevToolsTheme.border).frame(height: 1)

            HStack(spacing: 8) {
                Text(">")
                    .font(.system(.footnote, design: .monospaced).weight(.bold))
                    .foregroundStyle(DevToolsTheme.amber)
                TextField("Evaluate JS in Blink V8...", text: $jsInput)
                    .font(.system(.footnote, design: .monospaced))
                    .foregroundStyle(DevToolsTheme.text)
                    .tint(DevToolsTheme.amber)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .submitLabel(.send)
                    .onSubmit { cdp.evaluate(jsInput) }
                Button("Run") {
                    cdp.evaluate(jsInput)
                }
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(DevToolsTheme.bg)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(DevToolsTheme.amber)
                .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .padding(10)
            .background(DevToolsTheme.surface)
        }
    }

    private var networkTab: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 6) {
                if cdp.networkEntries.isEmpty {
                    Text("Reload or navigate the page to stream live Blink network & MV3 DNR blocked requests.")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(DevToolsTheme.dim)
                        .padding(16)
                }
                ForEach(cdp.networkEntries) { req in
                    HStack(spacing: 8) {
                        Text(req.failedReason != nil ? "BLK" : (req.status.map { "\($0)" } ?? "..."))
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(req.failedReason != nil ? DevToolsTheme.red : DevToolsTheme.green)
                            .frame(width: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(req.url)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(DevToolsTheme.text)
                                .lineLimit(2)
                            Text("\(req.method) · \(req.type)\(req.failedReason.map { " · \($0)" } ?? "")")
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundStyle(req.failedReason != nil ? DevToolsTheme.red : DevToolsTheme.dim)
                        }
                        Spacer()
                    }
                    .padding(8)
                    .background(DevToolsTheme.card)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }
            .padding(12)
        }
    }

    private var domTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("CP52 WEBAUTHN / PASSKEYS MOJO BRIDGE")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(DevToolsTheme.green)
                        Spacer()
                        Button("Refresh") { cdp.refreshDOMAndPasskeys() }
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(DevToolsTheme.amber)
                    }
                    Text(cdp.webAuthnSummary.isEmpty ? "Probing navigator.credentials..." : cdp.webAuthnSummary)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(DevToolsTheme.text)
                        .textSelection(.enabled)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DevToolsTheme.card)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(DevToolsTheme.green.opacity(0.45), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 8))

                VStack(alignment: .leading, spacing: 6) {
                    Text("LIVE DOM & STORAGE TELEMETRY")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(DevToolsTheme.amber)
                    Text(cdp.domSummary.isEmpty ? "Inspecting document..." : cdp.domSummary)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(DevToolsTheme.text)
                        .textSelection(.enabled)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DevToolsTheme.card)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(DevToolsTheme.border, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .padding(12)
        }
    }

    private func colorForLevel(_ level: String) -> Color {
        switch level {
        case "error": return DevToolsTheme.red
        case "warning", "warn": return DevToolsTheme.amber
        case "eval": return DevToolsTheme.blue
        case "result": return DevToolsTheme.green
        default: return DevToolsTheme.text
        }
    }
}
