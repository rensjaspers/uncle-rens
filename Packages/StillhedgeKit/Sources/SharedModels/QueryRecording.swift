public protocol QueryRecording: Sendable {
    func record(_ event: ActivityEvent) async
}
