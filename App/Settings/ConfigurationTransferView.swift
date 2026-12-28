import FilterListManager
import SharedModels
import SwiftUI
import UniformTypeIdentifiers

struct ConfigurationDocument: FileDocument {
    static let readableContentTypes = [UTType.json]
    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct ConfigurationTransferView: View {
    @Environment(SettingsModel.self) private var settings
    @Environment(FilterListsModel.self) private var filters
    @Environment(ActivityModel.self) private var activity
    @State private var exportedDocument: ConfigurationDocument?
    @State private var isExporting = false
    @State private var isImporting = false
    @State private var pendingConfiguration: AppConfiguration?

    private let archive = ConfigurationArchive()

    var body: some View {
        @Bindable var filters = filters
        Form {
            Section {
                Button("Export settings") { startExport() }
                Button("Import settings") { isImporting = true }
            } footer: {
                Text("The file contains your settings, rules and list addresses. It does not contain activity or imported list files.").foregroundStyle(.explanation)
            }
        }
        .navigationTitle("Import and export")
        .navigationBarTitleDisplayMode(.inline)
        .fileExporter(isPresented: $isExporting, document: exportedDocument, contentType: .json, defaultFilename: "Settings") { _ in }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json]) { readImport($0) }
        .confirmationDialog("Replace your current settings?", isPresented: isConfirming, titleVisibility: .visible) {
            Button("Replace", role: .destructive) { applyImport() }
        } message: {
            if let pendingConfiguration { Text(describe(pendingConfiguration)) }
        }
        .presentFailure($filters.failure)
    }

    private var isConfirming: Binding<Bool> {
        Binding(get: { pendingConfiguration != nil }, set: { if !$0 { pendingConfiguration = nil } })
    }

    private func describe(_ configuration: AppConfiguration) -> String {
        let resolver = format(configuration.upstream)
        return [
            String(localized: "DNS server: \(resolver)."),
            describeFallback(configuration), describeLog(configuration)
        ].joined(separator: "\n")
    }

    private func format(_ resolver: UpstreamSettings) -> String {
        let address = UpstreamAddressParser().format(resolver)
        if address.isEmpty { return String(localized: "Network default") }
        return address
    }

    private func describeFallback(_ configuration: AppConfiguration) -> String {
        if configuration.fallsBackToNetworkResolver {
            return String(localized: "The DNS server of the network is used when yours fails.")
        }
        return String(localized: "The DNS server of the network is not used when yours fails.")
    }

    private func describeLog(_ configuration: AppConfiguration) -> String {
        if configuration.isActivityLogEnabled { return String(localized: "The activity log will be on.") }
        return String(localized: "The activity log will be off.")
    }

    private func startExport() {
        guard let data = try? archive.export(settings.configuration) else { return }
        exportedDocument = ConfigurationDocument(data: data)
        isExporting = true
    }

    private func readImport(_ result: Result<URL, any Error>) {
        do {
            pendingConfiguration = try archive.restore(from: SecurityScopedFileReader().read(result.get()))
        } catch {
            filters.failure = OperationFailure(error: error)
        }
    }

    private func applyImport() {
        guard let configuration = pendingConfiguration else { return }
        Task {
            await settings.replace(with: configuration)
            activity.removeExpired()
            await filters.applyReplacedConfiguration()
        }
    }
}
