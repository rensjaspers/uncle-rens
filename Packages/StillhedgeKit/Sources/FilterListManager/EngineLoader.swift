import FilteringCore
import Storage

public struct EngineLoader: Sendable {
    public struct LoadedEngine: Sendable {
        public let engine: FilterEngine
        public let generationID: String?
    }

    private let container: SharedContainer
    private let generationStore: GenerationStore

    public init(container: SharedContainer) {
        self.container = container
        generationStore = GenerationStore(container: container)
    }

    public func load() -> LoadedEngine {
        let active = generationStore.openActiveDatabase()
        let engine = FilterEngine(
            userRules: try? FilterDatabase(contentsOf: container.userRulesURL),
            essentialRules: try? FilterDatabase(contentsOf: container.essentialRulesURL),
            listRules: active?.database)
        return LoadedEngine(engine: engine, generationID: active?.generation.id)
    }
}
