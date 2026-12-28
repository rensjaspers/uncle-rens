import Foundation
import SharedModels
import Storage

struct PauseController: Sendable {
    private let settings: SettingsStore
    private let signal: SharedSignal

    init(settings: SettingsStore, signal: SharedSignal = SharedSignal(.pause)) {
        self.settings = settings
        self.signal = signal
    }

    func pause(for duration: PauseDuration) throws {
        try settings.savePause(PauseWindow(start: .now, duration: duration))
        signal.send()
    }

    func resume() throws {
        try settings.savePause(nil)
        signal.send()
    }
}
