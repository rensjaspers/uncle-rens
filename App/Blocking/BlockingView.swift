import SharedModels
import SwiftUI

struct BlockingView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        NavigationStack {
            List {
                if !dynamicTypeSize.isAccessibilitySize { BlockingNotice() }
                Section {
                    CategoryToggle(category: .adsAndTrackers)
                    CategoryToggle(category: .harmfulSites)
                } header: {
                    Text("Recommended")
                }
                Section {
                    CategoryToggle(category: .socialMedia)
                    CategoryToggle(category: .gambling)
                    CategoryToggle(category: .adultContent)
                } header: {
                    Text("Your choice")
                } footer: {
                    Text("Your choices apply only to this device.").foregroundStyle(.explanation)
                }
                if dynamicTypeSize.isAccessibilitySize { BlockingNotice() }
                BlockingDetailsSection()
            }
            .navigationTitle("Blocking")
        }
    }
}

struct BlockingNotice: View {
    @Environment(ProtectionModel.self) private var protection

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 14) {
                StableHeight {
                    ForEach(ProtectionState.examples, id: \.self) { BlockingNoticeText(state: $0) }
                } content: {
                    BlockingNoticeText(state: protection.state)
                }
                ProtectionControls()
            }
        }
    }
}

struct BlockingNoticeText: View {
    let state: ProtectionState

    var body: some View {
        Label { Text(text) } icon: {
            Image(systemName: appearance.symbolName).foregroundStyle(appearance.tint).accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var appearance: ProtectionAppearance { ProtectionAppearance(state: state) }

    private var text: LocalizedStringResource {
        switch state {
        case .on: "Protection is on."
        case .off, .replacedByOtherVPN: "Protection is off. Nothing is blocked now."
        case .paused: "Protection is paused. Nothing is blocked now."
        default: appearance.title
        }
    }
}

struct BlockingDetailsSection: View {
    var body: some View {
        Section {
            NavigationLink { BlockingLimitsView() } label: { Label("What this app does and does not do", systemImage: "questionmark.circle") }
            NavigationLink { UserRulesView() } label: { Label("Websites you choose", systemImage: "slider.horizontal.3") }
            NavigationLink { FilterListsView() } label: { Label("Filter lists", systemImage: "line.3.horizontal.decrease.circle") }
        } header: {
            Text("More")
        }
    }
}
