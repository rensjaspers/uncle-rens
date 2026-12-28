import Testing

@testable import FilteringCore

struct HostnameNormalizerTests {
    private let normalizer = HostnameNormalizer()

    @Test(arguments: [
        ("Example.COM.", "example.com"),
        ("bücher.example", "xn--bcher-kva.example"),
        ("BÜCHER.example", "xn--bcher-kva.example"),
        ("例え.テスト", "xn--r8jz45g.xn--zckzah"),
        ("例え。テスト", "xn--r8jz45g.xn--zckzah"),
        ("faß.de", "xn--fa-hia.de"),
        ("пример.испытание", "xn--e1afmkfd.xn--80akhbyknj4f"),
        ("_dmarc.example.com", "_dmarc.example.com")
    ])
    func normalizes(input: String, expected: String) {
        #expect(normalizer.normalize(input) == expected)
    }

    @Test(arguments: ["", ".", "a..b", "-a.com", "a-.com", "a b.com", "a/b", String(repeating: "a", count: 64) + ".com"])
    func rejects(input: String) {
        #expect(normalizer.normalize(input) == nil)
    }

    @Test(arguments: ["bücher.example", "例え.テスト", "пример.испытание"])
    func roundTripsDisplayNames(name: String) throws {
        let ascii = try #require(normalizer.normalize(name))
        #expect(normalizer.makeDisplayName(for: ascii) == name)
    }

    @Test func keepsInvalidPunycodeVisible() {
        #expect(normalizer.makeDisplayName(for: "xn--999999999.com") == "xn--999999999.com")
    }
}
