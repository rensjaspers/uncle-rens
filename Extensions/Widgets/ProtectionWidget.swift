import AppIntents
import SwiftUI
import WidgetKit

struct ProtectionWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "protection", provider: ProtectionTimelineProvider()) { entry in
            ProtectionWidgetView(entry: entry)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Protection")
        .description("Shows whether blocking is on and lets you pause it.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular])
    }
}

struct ProtectionWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ProtectionEntry

    var body: some View {
        switch family {
        case .accessoryCircular: accessory
        default: home
        }
    }

    private var accessory: some View {
        ZStack {
            AccessoryWidgetBackground()
            Image(systemName: symbolName).font(.title2)
        }
        .accessibilityLabel(statusText)
    }

    private var home: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(statusText, systemImage: symbolName).font(.headline).foregroundStyle(tint)
            Spacer(minLength: 0)
            Text(entry.snapshot.blockedToday, format: .number).font(.title.bold()).contentTransition(.numericText())
            Text("Blocked today").font(.caption).foregroundStyle(.secondary)
            actionButton
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var actionButton: some View {
        switch entry.snapshot.state {
        case .active: Button("Pause 5 min", intent: PauseProtectionIntent()).font(.caption)
        case .paused: Button("Resume", intent: ResumeProtectionIntent()).font(.caption)
        case .notBlocking, .inactive: EmptyView()
        }
    }

    private var statusText: LocalizedStringKey {
        switch entry.snapshot.state {
        case .active: "On"
        case .paused: "Paused"
        case .notBlocking: "Not blocking"
        case .inactive: "Off"
        }
    }

    private var symbolName: String {
        switch entry.snapshot.state {
        case .active: "checkmark.shield.fill"
        case .paused: "pause.circle.fill"
        case .notBlocking: "exclamationmark.shield.fill"
        case .inactive: "shield.slash"
        }
    }

    private var tint: Color {
        switch entry.snapshot.state {
        case .active: .green
        case .paused, .notBlocking: .orange
        case .inactive: .secondary
        }
    }
}
