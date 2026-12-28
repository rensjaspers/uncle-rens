import SharedModels
import SwiftUI

struct UserRulesView: View {
    @Environment(FilterListsModel.self) private var filters
    @Environment(SettingsModel.self) private var settings
    @State private var text = ""
    @State private var problem: UnsupportedRuleReason?

    var body: some View {
        List {
            Section {
                TextField("example.com", text: $text)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .onSubmit { add(text) }
                Button("Block") { add(text) }.disabled(text.isEmpty)
                Button("Always allow") { add("@@||\(text)^") }.disabled(text.isEmpty)
                if let problem { Text(problem.explanation).foregroundStyle(.red) }
            } footer: {
                Text("Enter a website, such as example.com, and choose whether to block or always allow it. Your choice wins over all lists and includes subdomains. Rules in AdGuard format also work.").foregroundStyle(.explanation)
            }
            Section("Your rules") {
                ForEach(settings.configuration.userRules, id: \.self) { Text(verbatim: $0).textSelection(.enabled) }
                    .onDelete { offsets in Task { await filters.removeUserRules(at: offsets) } }
            }
        }
        .navigationTitle("Websites you choose")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { EditButton() }
    }

    private func add(_ rule: String) {
        Task {
            problem = await filters.addUserRule(rule)
            if problem == nil { text = "" }
        }
    }
}
