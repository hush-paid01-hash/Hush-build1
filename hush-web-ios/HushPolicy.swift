import Foundation
import WebKit

enum HushPolicy {
    static let trackers = ["doubleclick.net", "google-analytics.com", "googlesyndication.com", "adservice.google.com", "pixel.facebook.com", "connect.facebook.net", "analytics.tiktok.com", "scorecardresearch.com", "quantserve.com", "adnxs.com", "criteo.com", "taboola.com", "outbrain.com"]
    static func isTracker(_ url: URL) -> Bool {
        guard let raw = url.host?.lowercased() else { return false }
        let host = raw.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return trackers.contains { host == $0 || host.hasSuffix("." + $0) }
    }
    static func rules() -> String? {
        let rules: [[String: Any]] = trackers.flatMap { host -> [[String: Any]] in
            let escaped = host.replacingOccurrences(of: ".", with: "\\.")
            let prefix = "^https?://([a-z0-9-]+\\.)*" + escaped
            return ["[/:]", "$"].map { suffix in
                let trigger: [String: Any] = ["url-filter": prefix + suffix, "load-type": ["third-party"]]
                return ["trigger":trigger, "action":["type":"block"]]
            }
        }
        guard let data = try? JSONSerialization.data(withJSONObject: rules) else { return nil }
        return String(data: data, encoding: .utf8)
    }
    static func clean(_ url: URL) -> URL {
        guard var c = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let query = c.percentEncodedQuery else { return url }
        let parts = query.split(separator: "&", omittingEmptySubsequences: false).map(String.init)
        let pairs = parts.map { part -> (String, String) in
            let key = String(part.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).first ?? "")
            return (part, (key.removingPercentEncoding ?? key).lowercased())
        }
        if pairs.contains(where: { ["sig","signature","token","auth","code"].contains($0.1) || $0.1.hasPrefix("x-amz-") || $0.1.hasPrefix("x-goog-") }) { return url }
        let fields = Set(["fbclid","gclid","dclid","msclkid","twclid","ttclid","igshid","mc_cid","mc_eid","yclid","_ga","_gl","gbraid","wbraid"])
        let keep = pairs.filter { !$0.1.hasPrefix("utm_") && !fields.contains($0.1) }.map { $0.0 }
        guard keep.count != parts.count else { return url }
        c.percentEncodedQuery = keep.isEmpty ? nil : keep.joined(separator: "&")
        return c.url ?? url
    }
}
