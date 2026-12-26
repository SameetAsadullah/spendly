import Foundation
import SwiftData
import Testing
@testable import Spendly

@MainActor
struct TitleIndexTests {
    let container: ModelContainer
    let context: ModelContext
    let food: ExpenseCategory
    let coffee: ExpenseCategory
    let fun: ExpenseCategory

    init() throws {
        container = try ModelContainer.spendly(inMemory: true)
        context = container.mainContext
        food = ExpenseCategory(name: "Food", iconName: "fork.knife", colorHex: "#FF6B6B")
        coffee = ExpenseCategory(name: "Coffee", iconName: "cup.and.saucer.fill", colorHex: "#000000")
        fun = ExpenseCategory(name: "Fun", iconName: "film.fill", colorHex: "#000000")
        for category in [food, coffee, fun] {
            context.insert(category)
        }
        coffee.parent = food
    }

    private func index(_ items: [(String, ExpenseCategory?, Int)]) -> TitleIndex {
        TitleIndex(items.map { title, category, daysAgo in
            let expense = Expense(title: title, amount: 1, date: Date(timeIntervalSince1970: 1_800_000_000 - Double(daysAgo) * 86_400))
            context.insert(expense)
            expense.category = category
            return expense
        })
    }

    @Test func exactTitleIgnoresCaseAccentsAndSpaces() {
        let index = index([("Café", coffee, 5), ("Cafe", fun, 9), ("cafe", nil, 1)])
        #expect(index.match("  CAFE ")?.category === coffee)
    }

    @Test func prefixNeedsThreeCharactersAndTakesTheMostRecent() {
        let index = index([("Cinema", fun, 9), ("Cinnamon bun", food, 2)])
        #expect(index.match("Ci") == nil)
        #expect(index.match("cin")?.category === food)
        #expect(index.match("cine")?.category === fun)
    }

    @Test func exactMatchWinsOverANewerPrefixMatch() {
        let index = index([("Tea", coffee, 9), ("Team lunch", food, 1)])
        #expect(index.match("tea")?.category === coffee)
    }

    @Test func suggestionSelectsAndThenClears() {
        let index = index([("Coffee", coffee, 1)])
        var selection = CategorySelection()

        selection.suggest(for: "coff", from: index)
        #expect(selection.category === food)
        #expect(selection.subcategory === coffee)
        #expect(selection.suggestedFrom == "Coffee")

        selection.suggest(for: "coffin", from: index)
        #expect(selection.selected == nil)
        #expect(selection.suggestedFrom == nil)
    }

    @Test func aPickIsNeverReplaced() {
        let index = index([("Coffee", coffee, 1)])
        var selection = CategorySelection()
        selection.suggest(for: "Coffee", from: index)
        selection.pick(fun)

        selection.suggest(for: "Coffee", from: index)
        #expect(selection.selected === fun)
        #expect(selection.suggestedFrom == nil)
        selection.suggest(for: "", from: index)
        #expect(selection.selected === fun)
    }
}
