import SwiftUI

struct ProtectionView: View {
    @Environment(ProtectionModel.self) private var protection
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let chooseCategories: () -> Void

    var body: some View {
        @Bindable var protection = protection
        NavigationStack {
            ScrollView { content }
            .navigationTitle("Protection")
            .refreshable { await protection.refresh() }
            .presentFailure($protection.failure)
        }
    }

    private var content: some View {
        VStack(spacing: 24) {
            if dynamicTypeSize.isAccessibilitySize { ProtectionControls() }
            ProtectionStatus()
            if !dynamicTypeSize.isAccessibilitySize { ProtectionControls() }
            ProtectionOverview(chooseCategories: chooseCategories)
            ProtectionIssues()
        }
        .padding()
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
    }
}
