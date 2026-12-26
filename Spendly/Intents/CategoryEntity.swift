import AppIntents
import Foundation
import SwiftData

extension ExpenseCategory {
    /// The same text for the same stored category at every launch, because Shortcuts keeps it.
    var shortcutID: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = (try? encoder.encode(persistentModelID)) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }

    /// Main categories in their order, each followed by its subcategories.
    static func inMenuOrder(in context: ModelContext) throws -> [ExpenseCategory] {
        try context.fetch(FetchDescriptor<ExpenseCategory>(sortBy: [SortDescriptor(\.sortOrder), SortDescriptor(\.name)]))
            .filter { !$0.isSubcategory }
            .flatMap { [$0] + $0.sortedSubcategories }
    }
}

struct CategoryEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Category"
    static let defaultQuery = CategoryQuery()

    let id: String
    let path: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(path)") }
}

struct CategoryQuery: EnumerableEntityQuery {
    @MainActor
    func allEntities() async throws -> [CategoryEntity] {
        try ExpenseCategory.inMenuOrder(in: ModelContainer.app.mainContext)
            .map { CategoryEntity(id: $0.shortcutID, path: $0.path) }
    }

    @MainActor
    func entities(for identifiers: [String]) async throws -> [CategoryEntity] {
        try await allEntities().filter { identifiers.contains($0.id) }
    }
}
