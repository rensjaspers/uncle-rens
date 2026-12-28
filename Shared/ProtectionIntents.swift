import AppIntents
import SharedModels
import Storage

enum PauseLength: String, AppEnum {
    case fiveMinutes
    case fifteenMinutes
    case oneHour

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Pause length"
    static let caseDisplayRepresentations: [PauseLength: DisplayRepresentation] = [
        .fiveMinutes: "5 minutes", .fifteenMinutes: "15 minutes", .oneHour: "1 hour"
    ]

    var duration: PauseDuration {
        switch self {
        case .fiveMinutes: .fiveMinutes
        case .fifteenMinutes: .fifteenMinutes
        case .oneHour: .oneHour
        }
    }
}

struct IntentEnvironment {
    let settings: SettingsStore
    let pauseController: PauseController

    init() throws {
        guard let container = AppIdentity().openContainer() else { throw IntentError.unavailable }
        settings = SettingsStore(container: container)
        pauseController = PauseController(settings: settings)
    }

    func requireRunningTunnel() throws {
        guard let status = settings.loadStatus(), status.condition != .stopped else {
            throw IntentError.protectionIsOff
        }
    }
}

struct PauseProtectionIntent: AppIntent {
    static let title: LocalizedStringResource = "Pause protection"
    static let description = IntentDescription("Temporarily stops blocking.")

    @Parameter(title: "Pause length", default: .fiveMinutes)
    var length: PauseLength

    func perform() async throws -> some IntentResult {
        let environment = try IntentEnvironment()
        try environment.requireRunningTunnel()
        try environment.pauseController.pause(for: length.duration)
        WidgetRefresher().refresh()
        return .result()
    }
}

struct ResumeProtectionIntent: AppIntent {
    static let title: LocalizedStringResource = "Resume protection"
    static let description = IntentDescription("Starts blocking again after a pause.")

    func perform() async throws -> some IntentResult {
        let environment = try IntentEnvironment()
        try environment.requireRunningTunnel()
        try environment.pauseController.resume()
        WidgetRefresher().refresh()
        return .result()
    }
}

struct SetProtectionIntent: SetValueIntent {
    static let title: LocalizedStringResource = "Pause or resume protection"
    static let description = IntentDescription("Resumes blocking, or pauses it until you resume it. Turn protection on in the app first.")

    @Parameter(title: "Blocking")
    var value: Bool

    func perform() async throws -> some IntentResult {
        let environment = try IntentEnvironment()
        try environment.requireRunningTunnel()
        if value {
            try environment.pauseController.resume()
        } else {
            try environment.pauseController.pause(for: .untilResumed)
        }
        WidgetRefresher().refresh()
        return .result()
    }
}
