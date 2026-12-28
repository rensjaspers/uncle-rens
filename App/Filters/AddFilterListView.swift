import SwiftUI

struct AddFilterListView: View {
    @Environment(FilterListsModel.self) private var filters
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var address = ""

    var body: some View {
        @Bindable var filters = filters
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                TextField("https://", text: $address)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            .navigationTitle("Add list")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { add() }.disabled(name.isEmpty || address.isEmpty || filters.isUpdating)
                }
            }
            .presentFailure($filters.failure)
        }
    }

    private func add() {
        Task {
            if await filters.addRemoteList(name: name, address: address) { dismiss() }
        }
    }
}
