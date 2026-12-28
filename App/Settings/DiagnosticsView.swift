import Diagnostics
import Storage
import SwiftUI

struct DiagnosticsView: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var report = ""

    var body: some View {
        List {
            BlockingCheckSection()
            Section {
                Text(verbatim: report).font(.footnote.monospaced()).textSelection(.enabled)
            } footer: {
                Text("This report has no domains, addresses or rules. Nothing is sent unless you share it yourself.").foregroundStyle(.explanation)
            }
        }
        .navigationTitle("Diagnostics")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ShareLink(item: report) }
        .task { report = await makeReport() }
    }

    private func makeReport() async -> String {
        await environment.filters.refresh()
        let statistics = StatisticsStore(container: environment.container).load(day: DayFormatter().format(.now))
        return DiagnosticReport(
            configuration: environment.settings.configuration, status: environment.settings.loadStatus(),
            listStates: environment.filters.states, statistics: statistics, environment: describeDevice()
        ).makeText()
    }

    private func describeDevice() -> [(name: String, value: String)] {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        return [("App", version), ("System", ProcessInfo.processInfo.operatingSystemVersionString)]
    }
}
