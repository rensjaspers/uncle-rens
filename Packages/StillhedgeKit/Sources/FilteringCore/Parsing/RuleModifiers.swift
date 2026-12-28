import SharedModels

struct RuleModifiers: Sendable {
    private static let contextNames: Set<String> = [
        "third-party", "3p", "first-party", "1p", "domain", "from", "to", "denyallow", "script", "image",
        "stylesheet", "css", "object", "xmlhttprequest", "xhr", "subdocument", "frame", "ping", "beacon",
        "websocket", "webrtc", "document", "doc", "elemhide", "ehide", "generichide", "ghide", "genericblock",
        "popup", "popunder", "font", "media", "other", "match-case", "all", "client", "dnstype", "ctag", "app",
        "network", "method", "strict1p", "strict3p", "inline-script", "inline-font"
    ]
    private static let redirectNames: Set<String> = [
        "dnsrewrite", "redirect", "redirect-rule", "rewrite", "csp", "removeparam", "replace", "removeheader",
        "permissions", "header", "cookie", "hls", "jsonprune", "urltransform"
    ]

    private(set) var isImportant = false
    private(set) var isExclusion = false

    init(parsing text: Substring?) throws(UnsupportedRuleReason) {
        guard let text else { return }
        for field in text.split(separator: ",", omittingEmptySubsequences: false) {
            try apply(field)
        }
    }

    private mutating func apply(_ field: Substring) throws(UnsupportedRuleReason) {
        switch field {
        case "important": isImportant = true
        case "badfilter": isExclusion = true
        default: throw classify(field)
        }
    }

    private func classify(_ field: Substring) -> UnsupportedRuleReason {
        let name = String(field.drop { $0 == "~" }.prefix { $0 != "=" })
        if Self.contextNames.contains(name) { return .contextModifier }
        if Self.redirectNames.contains(name) { return .redirect }
        return .unknownModifier
    }
}
