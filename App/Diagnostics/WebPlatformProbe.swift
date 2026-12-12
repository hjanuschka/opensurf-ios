import Foundation
import UIKit
import WebKit

public struct PlatformCapabilityResult: Identifiable, Codable, Equatable {
    public let id: String
    public let category: String
    public let name: String
    public let available: Bool
    public let detail: String
    public let specReference: String?
}

public struct EngineDiagnosticsReport: Codable {
    public let generatedAtISO8601: String
    public let appVersion: String
    public let buildNumber: String
    public let engineKind: String
    public let osVersion: String
    public let deviceModel: String
    public let userAgent: String
    public let inspectedURL: String
    public let capabilities: [PlatformCapabilityResult]

    public func prettyJSON() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(self),
              let str = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return str
    }
}

/// Evaluates live web-platform standards APIs inside the active engine context.
@MainActor
public final class WebPlatformProbe: NSObject {
    private var hiddenWebView: WKWebView?

    private static let probeJavaScript: String = """
    (function() {
      var results = [];
      function add(id, category, name, available, detail, docUrl) {
        results.push({ id: id, category: category, name: name, available: !!available, detail: String(detail), specReference: docUrl || null });
      }

      // 1. Web Apps & Badging
      add('pwa-badge', 'Web Apps & Notifications', 'Badging API (navigator.setAppBadge)',
          typeof navigator.setAppBadge === 'function',
          typeof navigator.setAppBadge === 'function' ? 'Present' : 'Unavailable in this engine context',
          'https://developer.mozilla.org/en-US/docs/Web/API/Badging_API');

      add('notification-api', 'Web Apps & Notifications', 'Web Notifications (window.Notification)',
          typeof window.Notification !== 'undefined',
          typeof window.Notification !== 'undefined' ? ('permission=' + Notification.permission) : 'Undefined',
          'https://developer.mozilla.org/en-US/docs/Web/API/Notifications_API');

      // 2. Payments
      add('apple-pay', 'Payments', 'ApplePaySession',
          typeof window.ApplePaySession !== 'undefined',
          typeof window.ApplePaySession !== 'undefined' ? 'Exposed' : 'Not exposed',
          'https://developer.apple.com/documentation/apple_pay_on_the_web');

      add('payment-request', 'Payments', 'PaymentRequest API',
          typeof window.PaymentRequest === 'function',
          typeof window.PaymentRequest === 'function' ? 'Constructor available' : 'Unavailable',
          'https://developer.mozilla.org/en-US/docs/Web/API/Payment_Request_API');

      // 3. Web Push & Service Workers
      add('service-worker', 'Web Push & Offline', 'ServiceWorker (navigator.serviceWorker)',
          'serviceWorker' in navigator,
          'serviceWorker' in navigator ? 'Supported' : 'Not available in this context',
          'https://developer.mozilla.org/en-US/docs/Web/API/Service_Worker_API');

      add('push-manager', 'Web Push & Offline', 'PushManager API',
          typeof window.PushManager !== 'undefined',
          typeof window.PushManager !== 'undefined' ? 'Exposed' : 'Unavailable in browser tab',
          'https://developer.mozilla.org/en-US/docs/Web/API/Push_API');

      // 4. Background Execution
      add('background-sync', 'Background Execution', 'Background Sync (SyncManager)',
          typeof window.SyncManager !== 'undefined',
          typeof window.SyncManager !== 'undefined' ? 'Exposed' : 'Unavailable',
          'https://developer.mozilla.org/en-US/docs/Web/API/Background_Synchronization_API');

      add('background-fetch', 'Background Execution', 'BackgroundFetchManager',
          typeof window.BackgroundFetchManager !== 'undefined',
          typeof window.BackgroundFetchManager !== 'undefined' ? 'Exposed' : 'Unavailable',
          'https://developer.mozilla.org/en-US/docs/Web/API/Background_Fetch_API');

      // 5. Media & DRM
      add('eme-drm', 'Media & DRM', 'Encrypted Media Extensions (requestMediaKeySystemAccess)',
          typeof navigator.requestMediaKeySystemAccess === 'function',
          typeof navigator.requestMediaKeySystemAccess === 'function' ? 'API present' : 'Unavailable',
          'https://developer.mozilla.org/en-US/docs/Web/API/Encrypted_Media_Extensions_API');

      add('web-codecs', 'Media & DRM', 'WebCodecs (VideoDecoder)',
          typeof window.VideoDecoder === 'function',
          typeof window.VideoDecoder === 'function' ? 'Available' : 'Unavailable',
          'https://developer.mozilla.org/en-US/docs/Web/API/WebCodecs_API');

      // 6. Hardware & Interop APIs (Bluetooth / USB / HID / Serial / Gamepad)
      add('web-bluetooth', 'Hardware & Interop', 'Web Bluetooth (navigator.bluetooth)',
          'bluetooth' in navigator,
          'bluetooth' in navigator ? 'Available' : 'Unavailable in this engine',
          'https://developer.mozilla.org/en-US/docs/Web/API/Web_Bluetooth_API');

      add('web-usb', 'Hardware & Interop', 'WebUSB (navigator.usb)',
          'usb' in navigator,
          'usb' in navigator ? 'Available' : 'Unavailable in this engine',
          'https://developer.mozilla.org/en-US/docs/Web/API/WebUSB_API');

      add('web-hid', 'Hardware & Interop', 'WebHID (navigator.hid)',
          'hid' in navigator,
          'hid' in navigator ? 'Available' : 'Unavailable in this engine',
          'https://developer.mozilla.org/en-US/docs/Web/API/WebHID_API');

      add('web-serial', 'Hardware & Interop', 'Web Serial (navigator.serial)',
          'serial' in navigator,
          'serial' in navigator ? 'Available' : 'Unavailable in this engine',
          'https://developer.mozilla.org/en-US/docs/Web/API/Web_Serial_API');

      add('gamepad-api', 'Hardware & Interop', 'Gamepad API (navigator.getGamepads)',
          typeof navigator.getGamepads === 'function',
          typeof navigator.getGamepads === 'function' ? 'Available' : 'Unavailable',
          'https://developer.mozilla.org/en-US/docs/Web/API/Gamepad_API');

      // 7. Security, Identity & JIT
      add('webauthn', 'Security & Identity', 'Passkeys / WebAuthn (PublicKeyCredential)',
          typeof window.PublicKeyCredential === 'function',
          typeof window.PublicKeyCredential === 'function' ? 'Available' : 'Unavailable',
          'https://developer.mozilla.org/en-US/docs/Web/API/Web_Authentication_API');

      add('wasm-jit', 'Security & Identity', 'WebAssembly (JIT / Lockdown heuristic)',
          typeof window.WebAssembly === 'object',
          typeof window.WebAssembly === 'object' ? 'WebAssembly object present' : 'Disabled (Lockdown Mode or jitless)',
          'https://developer.mozilla.org/en-US/docs/WebAssembly');

      // 8. Modern HTML & Graphics Interop
      var tpl = document.createElement('template');
      add('sanitizer-api', 'Modern Web Standards', 'Sanitizer API (window.Sanitizer / setHTML)',
          typeof window.Sanitizer === 'function' || typeof Element.prototype.setHTML === 'function',
          typeof Element.prototype.setHTML === 'function' ? 'Element.prototype.setHTML present' : 'Not yet exposed',
          'https://developer.mozilla.org/en-US/docs/Web/API/HTML_Sanitizer_API');

      add('template-for', 'Modern Web Standards', 'Declarative <template for> / Patching',
          'for' in tpl || typeof Element.prototype.patch === 'function',
          ('for' in tpl) ? 'HTMLTemplateElement.for supported' : 'Not yet exposed',
          'https://developer.mozilla.org/en-US/docs/Web/HTML/Reference/Elements/template');

      add('webgpu', 'Modern Web Standards', 'WebGPU (navigator.gpu)',
          'gpu' in navigator,
          'gpu' in navigator ? 'Available' : 'Unavailable',
          'https://developer.mozilla.org/en-US/docs/Web/API/WebGPU_API');

      add('storage-api', 'Privacy & Storage', 'StorageManager & IndexedDB',
          typeof navigator.storage !== 'undefined' && typeof window.indexedDB !== 'undefined',
          'indexedDB=' + (typeof window.indexedDB !== 'undefined') + ', storage=' + (typeof navigator.storage !== 'undefined'),
          'https://developer.mozilla.org/en-US/docs/Web/API/Storage_API');

      return JSON.stringify({
        userAgent: navigator.userAgent,
        url: window.location.href,
        capabilities: results
      });
    })();
    """

    public func runProbe(using engine: WebKitBrowserEngine, activeTabID: UUID, hasLoadedPage: Bool) async -> EngineDiagnosticsReport {
        let rawJSON: String?
        if hasLoadedPage,
           let val = try? await engine.evaluateJavaScript(Self.probeJavaScript, in: activeTabID) as? String {
            rawJSON = val
        } else {
            rawJSON = await runInFallbackWebView()
        }

        let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let buildNumber = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        let osVersion = "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)"
        let deviceModel = UIDevice.current.model
        let isoNow = ISO8601DateFormatter().string(from: Date())

        struct RawPayload: Decodable {
            let userAgent: String
            let url: String
            let capabilities: [PlatformCapabilityResult]
        }

        if let rawJSON,
           let data = rawJSON.data(using: .utf8),
           let parsed = try? JSONDecoder().decode(RawPayload.self, from: data) {
            return EngineDiagnosticsReport(
                generatedAtISO8601: isoNow,
                appVersion: appVersion,
                buildNumber: buildNumber,
                engineKind: engine.engineKind.rawValue,
                osVersion: osVersion,
                deviceModel: deviceModel,
                userAgent: parsed.userAgent,
                inspectedURL: parsed.url,
                capabilities: parsed.capabilities
            )
        }

        return EngineDiagnosticsReport(
            generatedAtISO8601: isoNow,
            appVersion: appVersion,
            buildNumber: buildNumber,
            engineKind: engine.engineKind.rawValue,
            osVersion: osVersion,
            deviceModel: deviceModel,
            userAgent: "Unavailable",
            inspectedURL: "about:blank",
            capabilities: []
        )
    }

    private func runInFallbackWebView() async -> String? {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let wv = WKWebView(frame: .zero, configuration: config)
        self.hiddenWebView = wv
        wv.loadHTMLString("<!doctype html><html><body></body></html>", baseURL: URL(string: "https://opensurf.local/"))
        try? await Task.sleep(nanoseconds: 250_000_000)
        let output = try? await wv.evaluateJavaScript(Self.probeJavaScript) as? String
        self.hiddenWebView = nil
        return output
    }
}
