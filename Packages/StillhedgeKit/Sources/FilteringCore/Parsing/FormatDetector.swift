import SharedModels

struct FormatDetector: Sendable {
    private static let sampleSize = 200

    private let addressDetector = IPAddressDetector()

    func detectFormat(of lines: some Sequence<Substring>) -> FilterListFormat {
        var counts: [FilterListFormat: Int] = [:]
        for format in lines.lazy.filter({ !$0.isEmpty }).compactMap(classify).prefix(Self.sampleSize) {
            counts[format, default: 0] += 1
        }
        if counts[.adblock] != nil { return .adblock }
        if counts[.hosts, default: 0] > counts[.domains, default: 0] { return .hosts }
        return .domains
    }

    private func classify(_ line: Substring) -> FilterListFormat? {
        if line.first == "!" || line.first == "[" || line.contains("^") || line.hasPrefix("@@") { return .adblock }
        if line.contains("##") || line.hasPrefix("||") { return .adblock }
        if line.first == "#" { return nil }
        let fields = line.split { $0 == " " || $0 == "\t" }
        if fields.count > 1, addressDetector.isIPAddress(fields[0]) { return .hosts }
        return .domains
    }
}
