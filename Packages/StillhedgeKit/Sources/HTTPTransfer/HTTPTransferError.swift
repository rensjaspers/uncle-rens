public enum HTTPTransferError: Error, Equatable, Sendable {
    case tooLarge
    case insecureRedirect
    case invalidResponse
}
