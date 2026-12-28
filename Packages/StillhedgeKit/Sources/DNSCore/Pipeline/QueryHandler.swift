import Foundation
import SharedModels

public struct QueryHandler: Sendable {
    private let policyStore: FilterPolicyStore
    private let resolver: any DNSResolving
    private let recorder: any QueryRecording
    private let readDate: @Sendable () -> Date
    private let responseBuilder = DNSResponseBuilder()
    private let inspector = DNSResponseInspector()
    private let signalingHostnames = SignalingHostnames()

    public init(
        policyStore: FilterPolicyStore, resolver: any DNSResolving, recorder: any QueryRecording,
        readDate: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.policyStore = policyStore
        self.resolver = resolver
        self.recorder = recorder
        self.readDate = readDate
    }

    public func answer(_ message: [UInt8]) async -> [UInt8]? {
        guard let query = DNSQuery(message: message) else { return responseBuilder.makeFormatError(to: message) }
        return await answer(query)
    }

    func answer(_ query: DNSQuery) async -> [UInt8] {
        let policy = policyStore.current
        let isPaused = policy.pause?.isActive(at: readDate()) == true
        if let answer = signalingHostnames.findAnswer(for: query.hostname, policy: policy, isPaused: isPaused) {
            return makeResponse(answer, to: query)
        }
        if isPaused || policy.requiredHostnames.contains(query.hostname) { return await forwardUnfiltered(query) }
        let decision = policy.engine.evaluate(query.hostname)
        if case .blocked(let match) = decision { return await block(query, match: match, canonicalName: nil) }
        return await forward(query, decision: decision, policy: policy)
    }

    private func makeResponse(_ answer: SignalingHostnames.Answer, to query: DNSQuery) -> [UInt8] {
        switch answer {
        case .nameError: responseBuilder.makeNameErrorResponse(to: query)
        case .empty: responseBuilder.makeEmptyResponse(to: query)
        }
    }

    private func forwardUnfiltered(_ query: DNSQuery) async -> [UInt8] {
        do {
            return try await resolver.resolve(query)
        } catch {
            return responseBuilder.makeServerFailure(to: query)
        }
    }

    private func forward(_ query: DNSQuery, decision: FilterDecision, policy: FilterPolicy) async -> [UInt8] {
        guard let response = await resolveRecordingFailure(query) else {
            return responseBuilder.makeServerFailure(to: query)
        }
        if let hidden = findHiddenTracker(in: response, decision: decision, policy: policy) {
            return await block(query, match: hidden.match, canonicalName: hidden.name)
        }
        await record(query, outcome: .allowed, match: decision.match)
        return response
    }

    private func resolveRecordingFailure(_ query: DNSQuery) async -> [UInt8]? {
        do {
            return try await resolver.resolve(query)
        } catch is CancellationError {
            return nil
        } catch {
            await record(query, outcome: .failed, match: nil)
            return nil
        }
    }

    private func findHiddenTracker(
        in response: [UInt8], decision: FilterDecision, policy: FilterPolicy
    ) -> (name: String, match: RuleMatch)? {
        guard policy.inspectsCanonicalNames, case .unmatched = decision else { return nil }
        for name in inspector.readCanonicalNames(from: response) {
            if case .blocked(let match) = policy.engine.evaluate(name) { return (name, match) }
        }
        return nil
    }

    private func block(_ query: DNSQuery, match: RuleMatch, canonicalName: String?) async -> [UInt8] {
        await record(query, outcome: .blocked, match: match, canonicalName: canonicalName)
        return responseBuilder.makeBlockedResponse(to: query)
    }

    private func record(
        _ query: DNSQuery, outcome: QueryOutcome, match: RuleMatch?, canonicalName: String? = nil
    ) async {
        await recorder.record(
            ActivityEvent(
                date: readDate(), hostname: query.hostname, outcome: outcome, match: match, canonicalName: canonicalName))
    }
}
