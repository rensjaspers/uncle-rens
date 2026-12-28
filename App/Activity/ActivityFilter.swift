import Foundation
import SharedModels

struct ActivityFilter {
    enum Scope {
        case all
        case blocked
        case allowed
    }

    var scope = Scope.all
    var searchText = ""

    func apply(to events: [ActivityEvent]) -> [ActivityEvent] {
        events.filter { matchesScope($0) && matchesSearch($0) }
    }

    private func matchesScope(_ event: ActivityEvent) -> Bool {
        switch scope {
        case .all: true
        case .blocked: event.outcome == .blocked
        case .allowed: event.outcome == .allowed
        }
    }

    private func matchesSearch(_ event: ActivityEvent) -> Bool {
        searchText.isEmpty || event.hostname.localizedCaseInsensitiveContains(searchText)
    }
}
