import SwiftData
import SwiftUI

struct ExpensesTab: View {
    var body: some View {
        NavigationStack {
            ExpenseListView(filter: .thisMonth, showsPeriodTabs: true)
        }
    }
}

private extension ExpenseFilter {
    static var thisMonth: ExpenseFilter {
        var filter = ExpenseFilter()
        filter.setPreset(.thisMonth)
        return filter
    }
}

struct ExpenseListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Expense.date, order: .reverse) private var expenses: [Expense]
    @Query(sort: [SortDescriptor(\ExpenseCategory.sortOrder), SortDescriptor(\ExpenseCategory.name)])
    private var categories: [ExpenseCategory]
    @AppStorage(AppSettings.currencyKey) private var currency = AppSettings.defaultCurrency
    @AppStorage(AppSettings.hidesHeroAmountsKey) private var hidesAmounts = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .title3) private var dateWidth = 48.0

    let title: String
    /// The Expenses tab picks its month and category on the page. Lists opened from other screens arrive filtered.
    let showsPeriodTabs: Bool
    @State private var filter: ExpenseFilter
    @State private var showFilters = false
    @State private var editorRoute: ExpenseEditorRoute?
    @State private var pendingDelete: Expense?

    init(title: String = "Expenses", filter: ExpenseFilter = ExpenseFilter(), showsPeriodTabs: Bool = false) {
        self.title = title
        self.showsPeriodTabs = showsPeriodTabs
        _filter = State(initialValue: filter)
    }

    private struct ExpenseSection: Identifiable {
        let id: String
        let title: String
        let items: [Expense]
        var total: Decimal { items.reduce(0) { $0 + $1.amount } }
    }

    /// On the Expenses tab, a search looks through every month instead of only the open one.
    private var appliedFilter: ExpenseFilter {
        guard showsPeriodTabs, filter.hasSearch, filter.selectedMonth() != nil else { return filter }
        var widened = filter
        widened.datePreset = .allTime
        return widened
    }

    private var presetCategory: ExpenseCategory? {
        guard filter.categoryIDs.count == 1,
              let id = filter.singleCategoryID ?? filter.categoryIDs.first
        else { return nil }
        return categories.first { $0.persistentModelID == id }
    }

    private var budgetCategory: ExpenseCategory? {
        guard !filter.includeUncategorized,
              let id = filter.singleCategoryID,
              let category = categories.first(where: { $0.persistentModelID == id }),
              category.hasBudget
        else { return nil }
        return category
    }

    private var availableTags: [String] {
        Array(Set(expenses.flatMap(\.tags))).sorted()
    }

    var body: some View {
        let applied = appliedFilter
        let results = applied.apply(to: expenses)

        Group {
            if expenses.isEmpty || (results.isEmpty && !showsPeriodTabs) {
                emptyState
            } else {
                List {
                    controls(applied)

                    if results.isEmpty {
                        emptyState
                            .frame(maxWidth: .infinity)
                            .listRowBackground(Color.clear)
                    } else {
                        expenseSections(for: results)
                    }
                }
                .listStyle(.insetGrouped)
                .listSectionSpacing(.compact)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    ExpenseTotalBar(
                        title: periodTitle(applied),
                        total: results.reduce(0) { $0 + $1.amount },
                        currency: currency,
                        details: details(count: results.count, filter: applied)
                    )
                }
            }
        }
        .environment(\.hidesAmounts, hidesAmounts)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(showsPeriodTabs ? .inline : .automatic)
        .searchable(
            text: $filter.searchText,
            placement: showsPeriodTabs ? .navigationBarDrawer(displayMode: .always) : .automatic,
            prompt: "Search title, notes or tags"
        )
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if !showsPeriodTabs {
                    filterButton
                }
                moreMenu(results: results)
                Button {
                    editorRoute = .new
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Add Expense")
            }
        }
        .sheet(isPresented: $showFilters) {
            ExpenseFilterSheet(filter: $filter, categories: categories, availableTags: availableTags)
        }
        .sheet(item: $editorRoute) { route in
            ExpenseEditorView(route: route, presetCategory: presetCategory)
        }
        .confirmationDialog(
            "Delete this expense?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible,
            presenting: pendingDelete
        ) { expense in
            Button("Delete \(expense.displayTitle)", role: .destructive) { delete(expense) }
        } message: { expense in
            if expense.recurrence != .never {
                Text("This also stops the repeat.")
            }
        }
    }

    // MARK: Pieces

    @ViewBuilder
    private func controls(_ applied: ExpenseFilter) -> some View {
        let showsFilterBar = showsPeriodTabs ? filter.hasDetailFilters : filter.isActive
        if showsPeriodTabs || showsFilterBar || budgetCategory != nil {
            Section {
                if showsPeriodTabs {
                    if !filter.hasSearch {
                        PeriodTabs(filter: $filter, months: ExpenseMonths.all(for: expenses))
                    }
                    categoryChips(applied)
                }
                if showsFilterBar {
                    ActiveFilterBar(filter: $filter, categories: categories, currency: currency,
                                    isBelowTabs: showsPeriodTabs)
                }
                if let budgetCategory {
                    budgetCard(for: budgetCategory)
                }
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 6, trailing: 0))
            .listRowSeparator(.hidden)
        }
    }

    /// The categories with spending in the period, highest first. A selected one stays when it has none.
    private func categoryChips(_ applied: ExpenseFilter) -> some View {
        var everyCategory = applied
        everyCategory.clearCategories()
        var totals: [PersistentIdentifier: Decimal] = [:]
        var hasUncategorized = filter.includeUncategorized
        for expense in everyCategory.apply(to: expenses) {
            if let main = expense.category?.mainCategory {
                totals[main.persistentModelID, default: 0] += expense.amount
            } else {
                hasUncategorized = true
            }
        }
        let shown = categories
            .filter { !$0.isSubcategory }
            .filter { totals[$0.persistentModelID] != nil || filter.categoryIDs.contains($0.persistentModelID) }
            .sorted { totals[$0.persistentModelID, default: 0] > totals[$1.persistentModelID, default: 0] }
        return CategoryChipRow(filter: $filter, mainCategories: shown, showsUncategorized: hasUncategorized) {
            showFilters = true
        }
    }

    private func periodTitle(_ applied: ExpenseFilter) -> String {
        if filter.hasSearch { return "Search results" }
        if applied.datePreset == .allTime { return "All time" }
        guard let month = applied.selectedMonth() else { return applied.dateLabel }
        return Calendar.current.isDate(month, equalTo: .now, toGranularity: .year)
            ? month.formatted(.dateTime.month(.wide))
            : month.formatted(.dateTime.month(.wide).year())
    }

    /// From long to short.
    private func details(count: Int, filter: ExpenseFilter) -> [String] {
        let counted = "\(count) \(count == 1 ? "expense" : "expenses")"
        if let change = filter.change(in: expenses) {
            return ["\(counted) · \(change.text)", "\(counted) · \(change.shortText)", counted]
        }
        if !hidesAmounts, let average = filter.monthlyAverage(in: expenses) {
            let amount = average.formattedCurrency(currency, fractionDigits: 0)
            return ["\(counted) · about \(amount) a month", "\(counted) · \(amount) a month", counted]
        }
        return [counted]
    }

    private func expenseSections(for results: [Expense]) -> some View {
        let sections = sections(for: results)
        let isByDay = filter.sort.grouping == .day
        return ForEach(sections) { section in
            Section {
                ForEach(Array(section.items.enumerated()), id: \.element.persistentModelID) { index, expense in
                    if isByDay {
                        dayRow(for: expense, at: index, in: section.items)
                    } else {
                        row(for: expense, showsDay: true)
                    }
                }
            } header: {
                if sections.count > 1 || !isByDay {
                    HStack(alignment: .firstTextBaseline) {
                        Text(section.title)
                            .foregroundStyle(Color.primary)
                        Spacer()
                        Text(section.total.formattedCurrency(currency, hidden: hidesAmounts))
                            .monospacedDigit()
                            .foregroundStyle(Color.secondary)
                    }
                    .font(.subheadline.weight(.semibold))
                    .textCase(nil)
                }
            }
        }
    }

    /// The first expense of a day has the date beside it. At the largest text sizes the date sits in the row instead.
    @ViewBuilder
    private func dayRow(for expense: Expense, at index: Int, in items: [Expense]) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            row(for: expense, showsDay: true)
        } else {
            let calendar = Calendar.current
            let startsDay = index == 0 || !calendar.isDate(items[index - 1].date, inSameDayAs: expense.date)
            let endsDay = index == items.count - 1 || !calendar.isDate(items[index + 1].date, inSameDayAs: expense.date)
            row(for: expense, showsDay: false, showsDate: startsDay)
                .listRowInsets(EdgeInsets(top: 7, leading: 0, bottom: 7, trailing: 14))
                .alignmentGuide(.listRowSeparatorLeading) { _ in endsDay ? 0 : dateWidth }
                .alignmentGuide(.listRowSeparatorTrailing) { $0.width + 14 }
        }
    }

    private func dateLabel(_ date: Date) -> some View {
        let isToday = Calendar.current.isDateInToday(date)
        return VStack(spacing: 0) {
            Text(date.formatted(.dateTime.weekday(.abbreviated)))
                .font(.caption2.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(isToday ? Color.accentColor : Color.secondary)
            Text(date.formatted(.dateTime.day()))
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(isToday ? Color.accentColor : Color.primary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    private func budgetCard(for category: ExpenseCategory) -> some View {
        let month = filter.selectedMonth() ?? .now
        let isCurrent = Calendar.current.isDate(month, equalTo: .now, toGranularity: .month)
        let spent = category.total(in: Calendar.current.monthInterval(for: month))
        let budget = category.monthlyBudget
        let remaining = budget - spent
        let progress = (spent / budget).doubleValue
        return VStack(alignment: .leading, spacing: 8) {
            Text("\(category.path) \(isCurrent ? "this month" : "in \(month.formatted(.dateTime.month(.wide)))")")
                .font(.caption)
                .foregroundStyle(.secondary)
            BudgetBar(progress: progress, tint: category.color)
            HStack(alignment: .firstTextBaseline) {
                if remaining < 0 {
                    Text("\((-remaining).formattedCurrency(currency, hidden: hidesAmounts)) over")
                        .foregroundStyle(.red)
                } else {
                    Text("\(remaining.formattedCurrency(currency, hidden: hidesAmounts)) left")
                }
                Spacer(minLength: 8)
                Text("\(spent.formattedCurrency(currency, hidden: hidesAmounts)) of \(budget.formattedCurrency(currency, fractionDigits: 0, hidden: hidesAmounts))")
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline.weight(.medium))
            .monospacedDigit()
        }
        .padding(Theme.Spacing.gutter)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func row(for expense: Expense, showsDay: Bool, showsDate: Bool = false) -> some View {
        Button {
            editorRoute = .edit(expense)
        } label: {
            HStack(spacing: 0) {
                if !showsDay {
                    ZStack {
                        if showsDate { dateLabel(expense.date) }
                    }
                    .frame(width: dateWidth)
                    .accessibilityHidden(true)
                }
                ExpenseRow(expense: expense, currency: currency, style: .compact, showsDay: showsDay)
            }
            .contentShape(Rectangle())
        }
        .accessibilityValue(showsDay ? "" : DayTitle.string(for: expense.date))
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            // The first action sits at the screen edge, so the order reads Edit, Duplicate, Delete.
            // Not a destructive role: that removes the row before the user confirms.
            Button {
                pendingDelete = expense
            } label: {
                Label("Delete", systemImage: "trash")
            }
            .tint(.red)
            Button {
                editorRoute = .duplicate(expense)
            } label: {
                Label("Duplicate", systemImage: "plus.square.on.square")
            }
            .tint(.gray)
            Button {
                editorRoute = .edit(expense)
            } label: {
                Label("Edit", systemImage: "pencil")
            }
            .tint(Theme.brandFill)
        }
        .contextMenu {
            Button { editorRoute = .edit(expense) } label: { Label("Edit", systemImage: "pencil") }
            Button { editorRoute = .duplicate(expense) } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
            Divider()
            Button(role: .destructive) { pendingDelete = expense } label: { Label("Delete", systemImage: "trash") }
        }
    }

    private var filterButton: some View {
        Button {
            showFilters = true
        } label: {
            Image(systemName: filter.isActive
                  ? "line.3.horizontal.decrease.circle.fill"
                  : "line.3.horizontal.decrease.circle")
        }
        .accessibilityLabel("Filter and Sort")
        .accessibilityValue(filter.isActive ? "\(filter.activeCount) active" : "")
    }

    private func moreMenu(results: [Expense]) -> some View {
        Menu {
            Picker("Sort By", selection: $filter.sort) {
                ForEach(SortOption.allCases) { option in
                    Text(option.title).tag(option)
                }
            }
            .pickerStyle(.inline)

            Section {
                ShareLink(
                    item: CSVDocument(expenses: results, currency: currency),
                    preview: SharePreview("\(results.count) \(results.count == 1 ? "expense" : "expenses") (CSV)")
                ) {
                    Label(
                        "Export \(results.count) \(results.count == 1 ? "Result" : "Results") as CSV",
                        systemImage: "square.and.arrow.up"
                    )
                }
                .disabled(results.isEmpty)
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel("More")
    }

    private var hasClearableFilters: Bool {
        showsPeriodTabs ? filter.hasCategoryFilter || filter.hasDetailFilters : filter.isActive
    }

    @ViewBuilder
    private var emptyState: some View {
        if expenses.isEmpty {
            ContentUnavailableView {
                Label("No Expenses Yet", systemImage: "tray")
            } description: {
                Text("Add your first expense to start tracking where your money goes.")
            } actions: {
                Button("Add Expense") { editorRoute = .new }
                    .buttonStyle(.borderedProminent)
            }
        } else {
            VStack(spacing: 0) {
                if !filter.hasSearch {
                    ContentUnavailableView(
                        hasClearableFilters ? "No Results" : "No Expenses",
                        systemImage: hasClearableFilters ? "magnifyingglass" : "tray",
                        description: Text(hasClearableFilters
                            ? "No expenses match your filters."
                            : "Nothing was spent in this period.")
                    )
                } else {
                    ContentUnavailableView.search(text: filter.searchText)
                }
                if hasClearableFilters {
                    Button("Clear Filters") {
                        filter.clearFilters(keepingDates: showsPeriodTabs)
                    }
                    .buttonStyle(.bordered)
                    .padding(.bottom, 40)
                }
            }
        }
    }

    // MARK: Logic

    private func sections(for items: [Expense]) -> [ExpenseSection] {
        switch filter.sort.grouping {
        case .day:
            let calendar = Calendar.current
            let grouped = Dictionary(grouping: items) { calendar.startOfMonth(for: $0.date) }
            let ascending = filter.sort == .oldest
            let months = grouped.keys.sorted { ascending ? $0 < $1 : $0 > $1 }
            return months.map { month in
                ExpenseSection(id: month.ISO8601Format(), title: month.formatted(.dateTime.month(.wide).year()),
                               items: grouped[month] ?? [])
            }
        case .category:
            var order: [String] = []
            var grouped: [String: [Expense]] = [:]
            for expense in items {
                let name = expense.category?.path ?? "Uncategorized"
                if grouped[name] == nil { order.append(name) }
                grouped[name, default: []].append(expense)
            }
            return order.map { ExpenseSection(id: $0, title: $0, items: grouped[$0] ?? []) }
        case .flat:
            guard !items.isEmpty else { return [] }
            return [ExpenseSection(id: "all", title: filter.sort.title, items: items)]
        }
    }

    private func delete(_ expense: Expense) {
        withAnimation {
            context.delete(expense)
            try? context.save()
        }
    }
}

#if DEBUG
private var previewFiltered: ExpenseFilter {
    var filter = ExpenseFilter()
    filter.datePreset = .thisMonth
    filter.paymentMethods = [.card]
    return filter
}

private var previewNoResults: ExpenseFilter {
    var filter = previewFiltered
    filter.searchText = "zzzzqx"
    return filter
}

@MainActor private func previewSubcategoryFilter() -> ExpenseFilter {
    let context = ModelContext(PreviewData.container)
    let categories = (try? context.fetch(FetchDescriptor<ExpenseCategory>())) ?? []
    return .category(categories.first { $0.name == "Outside" })
}

#Preview("Expenses light") {
    NavigationStack { ExpenseListView(filter: .thisMonth, showsPeriodTabs: true) }
        .modelContainer(PreviewData.container)
        .previewVariant(.light)
}

#Preview("Expenses dark") {
    NavigationStack { ExpenseListView(filter: .thisMonth, showsPeriodTabs: true) }
        .modelContainer(PreviewData.container)
        .previewVariant(.dark)
}

#Preview("Expenses accessibility3") {
    NavigationStack { ExpenseListView(filter: .thisMonth, showsPeriodTabs: true) }
        .modelContainer(PreviewData.container)
        .previewVariant(.accessibility)
}

#Preview("Filtered light") {
    NavigationStack { ExpenseListView(filter: previewFiltered, showsPeriodTabs: true) }
        .modelContainer(PreviewData.container)
        .previewVariant(.light)
}

#Preview("Filtered dark") {
    NavigationStack { ExpenseListView(filter: previewFiltered, showsPeriodTabs: true) }
        .modelContainer(PreviewData.container)
        .previewVariant(.dark)
}

#Preview("Filtered accessibility3") {
    NavigationStack { ExpenseListView(filter: previewFiltered, showsPeriodTabs: true) }
        .modelContainer(PreviewData.container)
        .previewVariant(.accessibility)
}

#Preview("No results light") {
    NavigationStack { ExpenseListView(filter: previewNoResults, showsPeriodTabs: true) }
        .modelContainer(PreviewData.container)
        .previewVariant(.light)
}

#Preview("No results dark") {
    NavigationStack { ExpenseListView(filter: previewNoResults, showsPeriodTabs: true) }
        .modelContainer(PreviewData.container)
        .previewVariant(.dark)
}

#Preview("No results accessibility3") {
    NavigationStack { ExpenseListView(filter: previewNoResults, showsPeriodTabs: true) }
        .modelContainer(PreviewData.container)
        .previewVariant(.accessibility)
}

#Preview("No expenses light") {
    NavigationStack { ExpenseListView(filter: .thisMonth, showsPeriodTabs: true) }
        .modelContainer(PreviewData.emptyContainer)
        .previewVariant(.light)
}

#Preview("No expenses dark") {
    NavigationStack { ExpenseListView(filter: .thisMonth, showsPeriodTabs: true) }
        .modelContainer(PreviewData.emptyContainer)
        .previewVariant(.dark)
}

#Preview("No expenses accessibility3") {
    NavigationStack { ExpenseListView(filter: .thisMonth, showsPeriodTabs: true) }
        .modelContainer(PreviewData.emptyContainer)
        .previewVariant(.accessibility)
}

#Preview("Subcategory light") {
    NavigationStack { ExpenseListView(filter: previewSubcategoryFilter()) }
        .modelContainer(PreviewData.container)
        .previewVariant(.light)
}

#Preview("Subcategory dark") {
    NavigationStack { ExpenseListView(filter: previewSubcategoryFilter()) }
        .modelContainer(PreviewData.container)
        .previewVariant(.dark)
}
#endif
