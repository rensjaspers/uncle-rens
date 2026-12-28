import SwiftUI

extension View {
    func presentFailure(_ failure: Binding<OperationFailure?>) -> some View {
        alert(
            "That did not work",
            isPresented: Binding(get: { failure.wrappedValue != nil }, set: { if !$0 { failure.wrappedValue = nil } }),
            presenting: failure.wrappedValue
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { failure in
            Text(failure.message)
        }
    }
}
