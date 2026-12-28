struct Flow: Hashable, Sendable {
    let clientAddress: [UInt8]
    let clientPort: UInt16
    let serverAddress: [UInt8]
    let serverPort: UInt16
}
