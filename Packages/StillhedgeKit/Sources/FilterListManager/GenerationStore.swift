import FilteringCore
import Foundation
import Storage

public struct GenerationStore: Sendable {
    private static let maximumGenerationCount = 4

    private let directory: URL
    private let indexStore: JSONFileStore<GenerationIndex>
    private let writer = FileWriter()

    public init(container: SharedContainer) {
        directory = container.generationsDirectory
        indexStore = JSONFileStore(url: container.activeGenerationURL)
    }

    public func loadIndex() -> GenerationIndex { indexStore.load() ?? GenerationIndex() }

    public func activate(
        _ data: Data, contents: [FilterGeneration.Content], appliedListIDs: Set<String>, createdAt: Date
    ) throws -> FilterGeneration {
        let id = UUID().uuidString
        try writer.write(data, to: makeURL(for: id), protection: .availableAfterBoot)
        do {
            let generation = try makeVerified(id: id, contents: contents, createdAt: createdAt)
            return try register(generation, appliedListIDs: appliedListIDs)
        } catch {
            try? FileManager.default.removeItem(at: makeURL(for: id))
            throw error
        }
    }

    private func makeVerified(id: String, contents: [FilterGeneration.Content], createdAt: Date) throws -> FilterGeneration {
        let database = try FilterDatabase(contentsOf: makeURL(for: id))
        return FilterGeneration(id: id, createdAt: createdAt, ruleCount: database.ruleCount, contents: contents)
    }

    public func restore(_ id: String, appliedListIDs: Set<String>, committing commit: () throws -> Void) throws {
        let previous = loadIndex()
        try pin(id, appliedListIDs: appliedListIDs)
        do {
            try commit()
        } catch {
            try indexStore.save(previous)
            throw error
        }
    }

    private func pin(_ id: String, appliedListIDs: Set<String>) throws {
        _ = try FilterDatabase(contentsOf: makeURL(for: id))
        _ = try indexStore.update(defaultValue: GenerationIndex()) { index in
            index.activeID = id
            index.isPinned = true
            index.appliedListIDs = appliedListIDs
        }
    }

    public func isLatestDamaged() -> Bool {
        let index = loadIndex()
        guard let active = index.active, !index.isPinned else { return false }
        return (try? FilterDatabase(contentsOf: makeURL(for: active.id))) == nil
    }

    public func openActiveDatabase() -> (generation: FilterGeneration, database: FilterDatabase)? {
        let index = loadIndex()
        let others = index.generations.filter { $0.id != index.activeID }.reversed()
        for generation in [index.active].compactMap({ $0 }) + others {
            guard let database = try? FilterDatabase(contentsOf: makeURL(for: generation.id)) else { continue }
            return (generation, database)
        }
        return nil
    }

    private func register(_ generation: FilterGeneration, appliedListIDs: Set<String>) throws -> FilterGeneration {
        try Task.checkCancellation()
        let index = try indexStore.update(defaultValue: GenerationIndex()) { index in
            index.generations.append(generation)
            index.activeID = generation.id
            index.isPinned = false
            index.appliedListIDs = appliedListIDs
            index.generations = index.generations.suffix(Self.maximumGenerationCount)
        }
        removeOrphans(of: index)
        return generation
    }

    private func removeOrphans(of index: GenerationIndex) {
        let known = Set(index.generations.map { makeURL(for: $0.id).lastPathComponent })
        let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        for file in files ?? [] where !known.contains(file.lastPathComponent) {
            try? FileManager.default.removeItem(at: file)
        }
    }

    private func makeURL(for id: String) -> URL {
        directory.appendingPathComponent(id).appendingPathExtension("swdb")
    }
}
