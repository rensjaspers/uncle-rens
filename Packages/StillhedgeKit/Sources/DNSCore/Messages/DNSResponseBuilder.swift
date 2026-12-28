struct DNSResponseBuilder {
    private static let blockedTimeToLive: UInt32 = 10
    private static let questionPointer: UInt16 = 0xC00C
    private static let internetClass: UInt16 = 1

    private enum ResponseCode: UInt8 {
        case success = 0
        case formatError = 1
        case serverFailure = 2
        case nameError = 3
    }

    func makeBlockedResponse(to query: DNSQuery) -> [UInt8] {
        switch query.type {
        case DNSRecordType.address: makeAddressResponse(to: query, byteCount: 4)
        case DNSRecordType.ipv6Address: makeAddressResponse(to: query, byteCount: 16)
        default: makeEmptyResponse(to: query)
        }
    }

    func makeEmptyResponse(to query: DNSQuery) -> [UInt8] {
        makeNegativeResponse(to: query, code: .success)
    }

    func makeNameErrorResponse(to query: DNSQuery) -> [UInt8] {
        makeNegativeResponse(to: query, code: .nameError)
    }

    func makeServerFailure(to query: DNSQuery) -> [UInt8] {
        makeHeaderAndQuestion(for: query, code: .serverFailure)
    }

    func makeFormatError(to message: [UInt8]) -> [UInt8]? {
        guard message.count >= DNSQuery.headerSize, message[2] & 0x80 == 0 else { return nil }
        let flags = [message[2] | 0x80, ResponseCode.formatError.rawValue]
        return Array(message.prefix(2)) + flags + [UInt8](repeating: 0, count: 8)
    }

    func truncateIfNeeded(_ response: [UInt8], for query: DNSQuery, pathLimit: Int) -> [UInt8] {
        guard response.count > min(query.maximumResponseSize, pathLimit) else { return response }
        var truncated = makeHeaderAndQuestion(for: query, code: .success)
        truncated[2] |= 0x02
        return truncated
    }

    private func makeAddressResponse(to query: DNSQuery, byteCount: Int) -> [UInt8] {
        var response = makeHeaderAndQuestion(for: query, code: .success)
        response.writeBigEndian(1, at: 6)
        appendRecord(type: query.type, data: [UInt8](repeating: 0, count: byteCount), to: &response)
        return response
    }

    private func makeNegativeResponse(to query: DNSQuery, code: ResponseCode) -> [UInt8] {
        var response = makeHeaderAndQuestion(for: query, code: code)
        response.writeBigEndian(1, at: 8)
        var authority: [UInt8] = [0, 0]
        for _ in 0..<5 { authority.appendBigEndian(Self.blockedTimeToLive) }
        appendRecord(type: DNSRecordType.startOfAuthority, data: authority, to: &response)
        return response
    }

    private func appendRecord(type: UInt16, data: [UInt8], to response: inout [UInt8]) {
        response.appendBigEndian(Self.questionPointer)
        response.appendBigEndian(type)
        response.appendBigEndian(Self.internetClass)
        response.appendBigEndian(Self.blockedTimeToLive)
        response.appendBigEndian(UInt16(data.count))
        response.append(contentsOf: data)
    }

    private func makeHeaderAndQuestion(for query: DNSQuery, code: ResponseCode) -> [UInt8] {
        var response = Array(query.message[..<query.questionEnd])
        response[2] = 0x80 | (query.message[2] & 0x01)
        response[3] = 0x80 | code.rawValue
        for offset in 6..<DNSQuery.headerSize { response[offset] = 0 }
        return response
    }
}
