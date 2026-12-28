import Foundation
import SharedModels

public struct FilterListParser: Sendable {
    private static let maximumLineLength = 4096
    private static let lineFeed = UInt8(ascii: "\n")

    private let formatDetector = FormatDetector()
    private let adblockParser = AdblockLineParser()
    private let hostsParser = HostsLineParser()
    private let domainParser = DomainLineParser()

    public init() {}

    public func detectFormat(of text: String) -> FilterListFormat {
        formatDetector.detectFormat(of: text.prefix(100_000).split(whereSeparator: \.isNewline))
    }

    public func parse(_ text: String, handler: (ParsedLine) -> Void) -> ParseReport {
        var report = ParseReport(format: detectFormat(of: text))
        var number = 0
        scanLines(of: text) { line in
            number += 1
            let parsed = parseLine(line, format: report.format)
            record(parsed, line: line, number: number, in: &report)
            handler(parsed)
        }
        return report
    }

    private func scanLines(of text: String, handler: (Substring) -> Void) {
        var remainder = text.utf8[...]
        while let end = remainder.firstIndex(of: Self.lineFeed) {
            handler(Substring(remainder[..<end]))
            remainder = remainder[remainder.index(after: end)...]
        }
        handler(Substring(remainder))
    }

    public func parseLine(_ line: Substring, format: FilterListFormat) -> ParsedLine {
        let trimmed = trimWhitespace(line)
        if trimmed.isEmpty { return .ignored }
        guard trimmed.utf8.count <= Self.maximumLineLength else { return .unsupported(.lineTooLong) }
        switch format {
        case .adblock: return adblockParser.parse(trimmed)
        case .hosts: return hostsParser.parse(trimmed)
        case .domains: return domainParser.parse(trimmed)
        }
    }

    private func trimWhitespace(_ line: Substring) -> Substring {
        var bytes = line.utf8.drop(while: isWhitespace)
        while let last = bytes.last, isWhitespace(last) { bytes.removeLast() }
        return Substring(bytes)
    }

    private func isWhitespace(_ byte: UInt8) -> Bool {
        byte == UInt8(ascii: " ") || (9...13).contains(byte)
    }

    private func record(_ parsed: ParsedLine, line: Substring, number: Int, in report: inout ParseReport) {
        switch parsed {
        case .ignored: break
        case .rules(let rules): report.recordAccepted(rules.count)
        case .exclusion: report.recordAccepted(1)
        case .unsupported(let reason): report.recordUnsupported(reason, line: number, text: String(line))
        }
    }
}
