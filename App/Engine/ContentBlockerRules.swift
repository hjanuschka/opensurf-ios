import Foundation

/// Lightweight WKContentRuleList JSON ruleset enforcing default third-party cookie
/// and known cross-site tracker blocking (aligned with Apple Addendum LYL232 §3.2).
public enum ContentBlockerRules {
    public static let identifier = "io.github.hjanuschka.opensurf.privacy.v1"

    public static let rulesJSON: String = """
    [
      {
        "trigger": {
          "url-filter": ".*",
          "load-type": ["third-party"]
        },
        "action": {
          "type": "block-cookies"
        }
      },
      {
        "trigger": {
          "url-filter": "^https?://([a-z0-9-]+\\\\.)*(doubleclick\\\\.net|googlesyndication\\\\.com|googleadservices\\\\.com|facebook\\\\.net/signals|connect\\\\.facebook\\\\.net|bat\\\\.bing\\\\.com|analytics\\\\.tiktok\\\\.com|ads-twitter\\\\.com)/",
          "load-type": ["third-party"]
        },
        "action": {
          "type": "block"
        }
      }
    ]
    """
}
