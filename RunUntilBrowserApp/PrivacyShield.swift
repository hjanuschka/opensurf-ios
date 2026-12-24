import Foundation
import WebKit
import ChromiumWebKit

// MARK: - Built-In Ad & Tracker Blocker (App-Layer Ruleset on CWKContentRuleList)
public enum RunUntilPrivacyShield {
    public static let ruleListIdentifier = "com.rununtil.browser.shield.ads-trackers.v1"

    /// Curated high-precision ad & tracker domain blocklist (zero false-positive breakage on normal web media/CDNs).
    public static let blockedDomains: [String] = [
        "doubleclick.net",
        "googlesyndication.com",
        "googleadservices.com",
        "pagead2.googlesyndication.com",
        "adservice.google.com",
        "adnxs.com",
        "taboola.com",
        "outbrain.com",
        "criteo.com",
        "criteo.net",
        "scorecardresearch.com",
        "quantserve.com",
        "hotjar.com",
        "clarity.ms",
        "amazon-adsystem.com",
        "ads-twitter.com",
        "pubmatic.com",
        "rubiconproject.com",
        "openx.net",
        "casalemedia.com",
        "advertising.com",
        "adform.net",
        "smartadserver.com",
        "moatads.com",
        "chartbeat.net",
        "newrelic.com",
        "nr-data.net",
        "branch.io",
        "appsflyer.com",
        "adjust.com",
    ]

    public static var ruleCount: Int { blockedDomains.count + 2 }

    public static func encodedRulesJSON() -> String {
        var rules: [[String: Any]] = blockedDomains.map { domain in
            let escaped = domain.replacingOccurrences(of: ".", with: "\\.")
            return [
                "trigger": [
                    "url-filter": "^https?://([^/]+\\.)?\(escaped)(/|$)",
                    "load-type": ["third-party"],
                ],
                "action": ["type": "block"],
            ]
        }
        // Block Facebook pixel & Google Analytics collect endpoints on third-party sites
        rules.append([
            "trigger": [
                "url-filter": "^https?://connect\\.facebook\\.net/.*/fbevents\\.js",
                "load-type": ["third-party"],
            ],
            "action": ["type": "block"],
        ])
        rules.append([
            "trigger": [
                "url-filter": "^https?://(www\\.)?google-analytics\\.com/(g/)?collect",
                "load-type": ["third-party"],
            ],
            "action": ["type": "block"],
        ])
        guard let data = try? JSONSerialization.data(withJSONObject: rules, options: []),
              let json = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return json
    }

    @MainActor
    public static func attachIfEnabled(_ enabled: Bool, to controller: CWKUserContentController) {
        guard enabled else { return }
        let json = encodedRulesJSON()
        CWKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: ruleListIdentifier,
            encodedContentRuleList: json
        ) { list, _ in
            if let list {
                controller.add(list)
            }
        }
    }

    /// Surgically removes cookies for a single host across both Blink (CWK) and Apple WebKit stores.
    @MainActor
    public static func clearCookies(forHost host: String) async -> Int {
        let target = host.lowercased()
        guard !target.isEmpty else { return 0 }
        var removed = 0

        let cwkStore = CWKWebsiteDataStore.default().httpCookieStore
        let cwkCookies: [HTTPCookie] = await withCheckedContinuation { c in
            cwkStore.getAllCookies { c.resume(returning: $0) }
        }
        for cookie in cwkCookies where cookieMatches(cookie.domain, host: target) {
            await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
                cwkStore.delete(cookie) { c.resume() }
            }
            removed += 1
        }

        let wkStore = WKWebsiteDataStore.default().httpCookieStore
        let wkCookies: [HTTPCookie] = await withCheckedContinuation { c in
            wkStore.getAllCookies { c.resume(returning: $0) }
        }
        for cookie in wkCookies where cookieMatches(cookie.domain, host: target) {
            await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
                wkStore.delete(cookie) { c.resume() }
            }
            removed += 1
        }
        return removed
    }

    public static func cookieMatches(_ cookieDomain: String, host: String) -> Bool {
        let cleanCookie = cookieDomain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        let cleanHost = host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard !cleanCookie.isEmpty && !cleanHost.isEmpty else { return false }
        return cleanHost == cleanCookie || cleanHost.hasSuffix("." + cleanCookie)
    }
}
