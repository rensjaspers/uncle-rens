import SharedModels
import Testing

@testable import DNSCore

struct DNSMessageTests {
    @Test func parsesQueryCaseInsensitively() throws {
        let query = try #require(DNSQuery(message: makeQuery("Ads.EXAMPLE.com", type: 28, responseSize: 1232)))
        #expect(query.hostname == "ads.example.com")
        #expect(query.type == 28)
        #expect(query.maximumResponseSize == 1232)
    }

    @Test func rejectsMalformedQueries() {
        let valid = makeQuery("example.com")
        for length in 0..<valid.count {
            #expect(DNSQuery(message: Array(valid.prefix(length))) == nil)
        }
        var response = valid
        response[2] |= 0x80
        #expect(DNSQuery(message: response) == nil)
    }

    @Test func preservesIDAndFlagsInFormatError() {
        let request: [UInt8] = [0x12, 0x34, 0x01, 0, 0, 1, 0, 0, 0, 0, 0, 0]
        let reply = DNSResponseBuilder().makeFormatError(to: request)
        #expect(reply == [0x12, 0x34, 0x81, 1, 0, 0, 0, 0, 0, 0, 0, 0])
    }

    @Test func survivesPointerLoopsAndRandomBytes() {
        var looping = makeQuery("a.b")
        looping[12] = 0xC0
        looping[13] = 0x0C
        #expect(DNSQuery(message: looping) == nil)
        for _ in 0..<20_000 {
            let bytes = (0..<Int.random(in: 0...80)).map { _ in UInt8.random(in: .min ... .max) }
            _ = DNSQuery(message: bytes)
            _ = DNSResponseInspector().readCanonicalNames(from: bytes)
            _ = IPPacketCodec().decode(bytes)
        }
    }

    @Test(arguments: [(UInt16(1), 4), (28, 16)])
    func buildsUnspecifiedAddressForBlockedName(type: UInt16, length: Int) throws {
        let query = try #require(DNSQuery(message: makeQuery("ads.example.com", type: type, responseSize: 1232)))
        let response = DNSResponseBuilder().makeBlockedResponse(to: query)
        #expect(response.prefix(2) == query.message.prefix(2))
        #expect(response[3] & 0x0F == 0)
        #expect(response.readUInt16(at: 6) == 1)
        #expect(response.suffix(length) == ArraySlice(repeatElement(0, count: length)))
        #expect(DNSResponseInspector().isResponse(response, to: query.message))
    }

    @Test func buildsEmptyAnswerForBlockedServiceBinding() throws {
        let query = try #require(DNSQuery(message: makeQuery("ads.example.com", type: 65)))
        let response = DNSResponseBuilder().makeBlockedResponse(to: query)
        #expect(response.readUInt16(at: 6) == 0)
        #expect(response.readUInt16(at: 8) == 1)
    }

    @Test func ignoresAliasesOutsideTheChain() throws {
        let query = try #require(DNSQuery(message: makeQuery("shop.example.com")))
        var response = makeAnswer(to: query)
        response.writeBigEndian(2, at: 6)
        appendRecord(owner: encodeName("other.com"), type: 5, data: encodeName("a.tracker.net"), to: &response)
        #expect(DNSResponseInspector().readCanonicalNames(from: response).isEmpty)
    }

    @Test func acceptsOnlyAnswersToTheSameQuestion() throws {
        let message = makeQuery("Example.com")
        let answer = makeAnswer(to: try #require(DNSQuery(message: message)))
        let other = makeAnswer(to: try #require(DNSQuery(message: makeQuery("evil.com"))))
        #expect(DNSResponseInspector().isResponse(answer, to: message))
        #expect(!DNSResponseInspector().isResponse(other, to: message))
    }

    @Test(arguments: [(28, UInt8(3)), (26, 28), (2, 0xA8), (0, 0), (5, 0)])
    func rejectsAlteredAnswers(offset: Int, value: UInt8) throws {
        let message = makeQuery("Example.com")
        var answer = makeAnswer(to: try #require(DNSQuery(message: message)))
        answer[offset] = value
        #expect(!DNSResponseInspector().isResponse(answer, to: message))
    }

    @Test func acceptsErrorWithoutQuestionOnlyWithoutRecords() {
        let message = makeQuery("example.com")
        let refusal: [UInt8] = Array(message.prefix(2)) + [0x81, 0x85, 0, 0, 0, 0, 0, 0, 0, 0]
        #expect(DNSResponseInspector().isResponse(refusal, to: message))
        #expect(!DNSResponseInspector().isResponse(refusal + [0], to: message))
        for offset in [7, 9, 11] {
            var altered = refusal
            altered[offset] = 1
            #expect(!DNSResponseInspector().isResponse(altered, to: message))
        }
    }

    @Test func keepsLabelBoundaries() throws {
        let joined = [9] + Array("x.tracker".utf8) + encodeName("com")
        let name = try #require(DNSNameReader().readName(from: joined, at: 0))
        #expect(name.text == "x\\COtracker.com")
        #expect(name.end == joined.count)
        #expect(!(try makeEngine([makeBlockRule("tracker.com")]).evaluate(name.text).isBlocked))
    }

    @Test func distinguishesNamesThatAreNotText() throws {
        let names = [UInt8(0xFE), 0xFF].map { DNSNameReader().readName(from: [1, $0, 0], at: 0)?.text }
        let wildcard = FilterRule(pattern: "*4", scope: .wildcard, action: .block)
        #expect(try !makeEngine([wildcard]).evaluate(try #require(names.first ?? nil)).isBlocked)
        #expect(names == ["\\PO", "\\PP"])
    }

    @Test func readsAliasesFromResponse() throws {
        let query = try #require(DNSQuery(message: makeQuery("shop.example.com")))
        let response = makeAnswer(to: query, aliases: ["a.tracker.net", "b.tracker.net"])
        #expect(DNSResponseInspector().readCanonicalNames(from: response) == ["a.tracker.net", "b.tracker.net"])
    }
}
