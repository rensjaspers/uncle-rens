import SharedModels
import SwiftUI

struct ProtectionStatus: View {
    @Environment(FilterListsModel.self) private var filters
    @Environment(ProtectionModel.self) private var protection

    var body: some View {
        VStack(spacing: 14) {
            ProtectionSymbol(appearance: ProtectionAppearance(state: protection.state))
            StableHeight {
                ForEach(ProtectionState.examples, id: \.self) { ProtectionStatusText(state: $0, isDownloading: false) }
                ProtectionStatusText(state: .off, isDownloading: true)
            } content: {
                ProtectionStatusText(state: protection.state, isDownloading: protection.isBusy && filters.isUpdating)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("protection-status")
    }
}

struct ProtectionStatusText: View {
    let state: ProtectionState
    let isDownloading: Bool

    var body: some View {
        VStack(spacing: 6) {
            Text(ProtectionAppearance(state: state).title).font(.title.bold())
            detail.font(.body).foregroundStyle(.explanation)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var detail: some View {
        if isDownloading {
            Text("Downloading the lists. This can take a minute.")
        } else {
            explanation
        }
    }

    @ViewBuilder private var explanation: some View {
        switch state {
        case .on: Text("Your choices are blocked in apps and browsers. Some ads stay, such as those in YouTube.")
        case .off: Text("Nothing is blocked in your apps now.")
        case .turningOn: Text("This takes a moment.")
        case .paused(let end?): Text("Blocking resumes at \(end, format: .dateTime.hour().minute()).")
        case .paused(nil): Text("Blocking stays off until you resume it.")
        case .waitingForNetwork: Text("Blocking continues as soon as you are online.")
        case .notFiltering: Text("Your connection works, but nothing is blocked right now.")
        case .nothingSelected: Text("You have not chosen anything to block.")
        case .resolverUnreachable: Text("Websites may not load. Check your connection or the DNS server in Settings.")
        case .replacedByOtherVPN: Text("iOS turned this app off, for example because another VPN was turned on. Turn on protection to block again.")
        }
    }
}

struct ProtectionSymbol: View {
    let appearance: ProtectionAppearance
    @ScaledMetric(relativeTo: .largeTitle) private var size = 72

    var body: some View {
        Image(systemName: appearance.symbolName)
            .font(.system(size: min(size, 110)))
            .contentTransition(.symbolEffect(.replace))
            .foregroundStyle(appearance.tint)
            .frame(height: min(size, 110) * 1.25)
            .accessibilityHidden(true)
    }
}
