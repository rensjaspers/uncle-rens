import FilterListManager
import SharedModels
import SwiftUI

struct LicensesView: View {
    private let sources = FilterListCatalog().builtInLists

    var body: some View {
        List {
            Section {
                NavigationLink("GNU General Public License v3") { LicenseTextView() }
            } footer: {
                Text("This app is free software and contains no third-party code.").foregroundStyle(.explanation)
            }
            Section("Filter lists") {
                ForEach(sources) { source in
                    LabeledContent(source.name) { Text(verbatim: source.license ?? "").foregroundStyle(.explanation) }
                }
            }
        }
        .navigationTitle("Licenses")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct LicenseTextView: View {
    @State private var text = ""

    var body: some View {
        ScrollView {
            Text(verbatim: text).font(.footnote.monospaced()).padding().frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle("License")
        .navigationBarTitleDisplayMode(.inline)
        .task { text = loadText() }
    }

    private func loadText() -> String {
        guard let url = Bundle.main.url(forResource: "LICENSE", withExtension: nil) else { return "" }
        return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }
}
