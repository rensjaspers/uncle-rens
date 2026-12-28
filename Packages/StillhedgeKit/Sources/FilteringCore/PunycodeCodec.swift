public struct PunycodeCodec: Sendable {
    private static let base: UInt32 = 36
    private static let minimumThreshold: UInt32 = 1
    private static let maximumThreshold: UInt32 = 26
    private static let skew: UInt32 = 38
    private static let damping: UInt32 = 700
    private static let initialBias: UInt32 = 72
    private static let initialCodePoint: UInt32 = 128
    private static let maximumInputLength = 63

    public init() {}

    public func encode(_ label: String) -> String? {
        let scalars = label.unicodeScalars.map(\.value)
        guard scalars.count <= Self.maximumInputLength else { return nil }
        var encoder = EncodingState(scalars: scalars)
        while encoder.handledCount < scalars.count {
            encodeNextCodePoint(of: scalars, into: &encoder)
        }
        return String(decoding: encoder.output, as: UTF8.self)
    }

    public func decode(_ encoded: String) -> String? {
        guard encoded.utf8.count <= Self.maximumInputLength else { return nil }
        let bytes = Array(encoded.utf8)
        var decoder = DecodingState(bytes: bytes)
        while decoder.position < bytes.count {
            guard decodeNextCodePoint(from: bytes, into: &decoder) else { return nil }
        }
        return makeString(from: decoder.output)
    }

    private func encodeNextCodePoint(of scalars: [UInt32], into state: inout EncodingState) {
        let next = scalars.filter { $0 >= state.codePoint }.min() ?? state.codePoint
        state.delta += (next - state.codePoint) * UInt32(state.handledCount + 1)
        state.codePoint = next
        for scalar in scalars {
            encodeOccurrence(of: scalar, into: &state)
        }
        state.delta += 1
        state.codePoint += 1
    }

    private func encodeOccurrence(of scalar: UInt32, into state: inout EncodingState) {
        if scalar < state.codePoint { state.delta += 1 }
        guard scalar == state.codePoint else { return }
        appendVariableLengthInteger(state.delta, bias: state.bias, to: &state.output)
        let isFirst = state.handledCount == state.basicCount
        state.bias = adaptBias(delta: state.delta, count: UInt32(state.handledCount + 1), isFirst: isFirst)
        state.delta = 0
        state.handledCount += 1
    }

    private func appendVariableLengthInteger(_ value: UInt32, bias: UInt32, to output: inout [UInt8]) {
        var quotient = value
        var position = Self.base
        while true {
            let threshold = computeThreshold(position: position, bias: bias)
            guard quotient >= threshold else { break }
            output.append(encodeDigit(threshold + (quotient - threshold) % (Self.base - threshold)))
            quotient = (quotient - threshold) / (Self.base - threshold)
            position += Self.base
        }
        output.append(encodeDigit(quotient))
    }

    private func decodeNextCodePoint(from bytes: [UInt8], into state: inout DecodingState) -> Bool {
        let previousIndex = state.insertionIndex
        guard readVariableLengthInteger(from: bytes, into: &state) else { return false }
        let count = UInt32(state.output.count + 1)
        state.bias = adaptBias(delta: state.insertionIndex - previousIndex, count: count, isFirst: previousIndex == 0)
        return state.insertCodePoint(count: count)
    }

    private func readDigit(from bytes: [UInt8], into state: inout DecodingState) -> UInt32? {
        guard state.position < bytes.count, let digit = decodeDigit(bytes[state.position]) else { return nil }
        state.position += 1
        return digit
    }

    private func readVariableLengthInteger(from bytes: [UInt8], into state: inout DecodingState) -> Bool {
        var weight: UInt32 = 1
        var position = Self.base
        while let digit = readDigit(from: bytes, into: &state) {
            guard state.advanceInsertionIndex(digit: digit, weight: weight) else { return false }
            let threshold = computeThreshold(position: position, bias: state.bias)
            if digit < threshold { return true }
            guard increaseWeight(&weight, threshold: threshold) else { return false }
            position += Self.base
        }
        return false
    }

    private func increaseWeight(_ weight: inout UInt32, threshold: UInt32) -> Bool {
        guard weight <= UInt32.max / Self.base else { return false }
        weight *= Self.base - threshold
        return true
    }

    private func makeString(from codePoints: [UInt32]) -> String? {
        var view = String.UnicodeScalarView()
        for codePoint in codePoints {
            guard let scalar = Unicode.Scalar(codePoint) else { return nil }
            view.append(scalar)
        }
        return String(view)
    }

    private func computeThreshold(position: UInt32, bias: UInt32) -> UInt32 {
        if position <= bias { return Self.minimumThreshold }
        return min(position - bias, Self.maximumThreshold)
    }

    private func adaptBias(delta: UInt32, count: UInt32, isFirst: Bool) -> UInt32 {
        var remaining = delta / 2
        if isFirst { remaining = delta / Self.damping }
        remaining += remaining / count
        var position: UInt32 = 0
        while remaining > ((Self.base - Self.minimumThreshold) * Self.maximumThreshold) / 2 {
            remaining /= Self.base - Self.minimumThreshold
            position += Self.base
        }
        return position + (Self.base * remaining) / (remaining + Self.skew)
    }

    private func encodeDigit(_ digit: UInt32) -> UInt8 {
        if digit < 26 { return UInt8(digit) + UInt8(ascii: "a") }
        return UInt8(digit - 26) + UInt8(ascii: "0")
    }

    private func decodeDigit(_ byte: UInt8) -> UInt32? {
        switch byte {
        case UInt8(ascii: "a")...UInt8(ascii: "z"): UInt32(byte - UInt8(ascii: "a"))
        case UInt8(ascii: "A")...UInt8(ascii: "Z"): UInt32(byte - UInt8(ascii: "A"))
        case UInt8(ascii: "0")...UInt8(ascii: "9"): UInt32(byte - UInt8(ascii: "0")) + 26
        default: nil
        }
    }
}

extension PunycodeCodec {
    private struct EncodingState {
        var output: [UInt8]
        var codePoint = PunycodeCodec.initialCodePoint
        var delta: UInt32 = 0
        var bias = PunycodeCodec.initialBias
        var handledCount: Int
        let basicCount: Int

        init(scalars: [UInt32]) {
            output = scalars.filter { $0 < PunycodeCodec.initialCodePoint }.map(UInt8.init)
            basicCount = output.count
            handledCount = output.count
            if !output.isEmpty { output.append(UInt8(ascii: "-")) }
        }
    }

    private struct DecodingState {
        var output: [UInt32] = []
        var codePoint = PunycodeCodec.initialCodePoint
        var insertionIndex: UInt32 = 0
        var bias = PunycodeCodec.initialBias
        var position = 0

        init(bytes: [UInt8]) {
            guard let delimiter = bytes.lastIndex(of: UInt8(ascii: "-")), delimiter > 0 else { return }
            output = bytes[..<delimiter].map(UInt32.init)
            position = delimiter + 1
        }

        mutating func insertCodePoint(count: UInt32) -> Bool {
            let (next, overflow) = codePoint.addingReportingOverflow(insertionIndex / count)
            guard !overflow else { return false }
            codePoint = next
            insertionIndex %= count
            output.insert(next, at: Int(insertionIndex))
            insertionIndex += 1
            return true
        }

        mutating func advanceInsertionIndex(digit: UInt32, weight: UInt32) -> Bool {
            let (product, productOverflow) = digit.multipliedReportingOverflow(by: weight)
            let (sum, sumOverflow) = insertionIndex.addingReportingOverflow(product)
            insertionIndex = sum
            return !productOverflow && !sumOverflow
        }
    }
}
