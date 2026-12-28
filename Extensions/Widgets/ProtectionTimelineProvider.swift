import WidgetKit

struct ProtectionEntry: TimelineEntry {
    let date: Date
    let snapshot: ProtectionSnapshot
}

struct ProtectionTimelineProvider: TimelineProvider {
    private static let refreshInterval = 1800.0

    func placeholder(in context: Context) -> ProtectionEntry {
        ProtectionEntry(date: .now, snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (ProtectionEntry) -> Void) {
        completion(makeEntry(at: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ProtectionEntry>) -> Void) {
        let entry = makeEntry(at: .now)
        var entries = [entry]
        if case .paused(let end?) = entry.snapshot.state { entries.append(makeEntry(at: end)) }
        completion(Timeline(entries: entries, policy: .after(.now.addingTimeInterval(Self.refreshInterval))))
    }

    private func makeEntry(at date: Date) -> ProtectionEntry {
        guard let container = AppIdentity().openContainer() else {
            return ProtectionEntry(date: date, snapshot: ProtectionSnapshot(state: .inactive, blockedToday: 0))
        }
        return ProtectionEntry(date: date, snapshot: ProtectionSnapshotReader(container: container).read(at: date))
    }
}
