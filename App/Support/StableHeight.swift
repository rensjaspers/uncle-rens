import SwiftUI

struct StableHeight<Alternatives: View, Content: View>: View {
    @ViewBuilder let alternatives: Alternatives
    @ViewBuilder let content: Content

    var body: some View {
        ZStack(alignment: .top) {
            ZStack { alternatives }.hidden().accessibilityHidden(true)
            content
        }
    }
}
