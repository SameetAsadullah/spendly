import SwiftData
import SwiftUI

enum PeriodUnit: String, CaseIterable, Identifiable {
    case week, month, year

    var id: String { rawValue }

    var title: String {
        switch self {
        case .week: "Weeks"
        case .month: "Months"
        case .year: "Years"
        }
    }

    private var component: Calendar.Component {
        switch self {
        case .week: .weekOfYear
        case .month: .month
        case .year: .year
        }
    }

    func period(containing date: Date, calendar: Calendar) -> DateInterval {
        calendar.dateInterval(of: component, for: date) ?? DateInterval(start: calendar.startOfDay(for: date), duration: 86_400)
    }

    func period(before period: DateInterval, calendar: Calendar) -> DateInterval {
        let earlier = calendar.date(byAdding: component, value: -1, to: period.start) ?? period.start
        return self.period(containing: earlier, calendar: calendar)
    }

    /// `period` cut to as far as `now` is into its own period, today included, never past the end of `period`.
    /// Years are cut by month and day, so that Mar 1 matches Mar 1 across leap years.
    func sameDays(of period: DateInterval, asOf now: Date, calendar: Calendar) -> DateInterval {
        let lastDay: Date?
        if self == .year {
            var parts = calendar.dateComponents([.era, .year], from: period.start)
            parts.month = calendar.component(.month, from: now)
            let month = calendar.date(from: parts)
            let days = month.flatMap { calendar.range(of: .day, in: .month, for: $0)?.count } ?? 28
            parts.day = min(calendar.component(.day, from: now), days)
            lastDay = calendar.date(from: parts)
        } else {
            let start = self.period(containing: now, calendar: calendar).start
            let elapsed = calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: now)).day ?? 0
            lastDay = calendar.date(byAdding: .day, value: elapsed, to: period.start)
        }
        guard let lastDay, let end = calendar.date(byAdding: .day, value: 1, to: lastDay) else { return period }
        return DateInterval(start: period.start, end: min(end, period.end))
    }
}

/// What the Compare screen has selected. Periods are named by their start date.
struct CompareSelection {
    static let weekLimit = 104

    private(set) var unit: PeriodUnit
    /// The "Compare" side.
    private(set) var first: Date
    /// The "With" side.
    private(set) var second: Date
    var sameDaysOnly = true
    private let now: Date
    private let calendar: Calendar

    init(month: Date, now: Date = .now, calendar: Calendar = .current) {
        let period = PeriodUnit.month.period(containing: min(month, now), calendar: calendar)
        unit = .month
        first = period.start
        second = PeriodUnit.month.period(before: period, calendar: calendar).start
        self.now = now
        self.calendar = calendar
    }

    mutating func changeUnit(to newUnit: PeriodUnit) {
        let isRunning = unit.period(containing: first, calendar: calendar)
            == unit.period(containing: now, calendar: calendar)
        let period = newUnit.period(containing: isRunning ? now : min(first, now), calendar: calendar)
        unit = newUnit
        first = period.start
        second = newUnit.period(before: period, calendar: calendar).start
    }

    mutating func chooseFirst(_ start: Date) {
        if start == second { second = first }
        first = start
    }

    mutating func chooseSecond(_ start: Date) {
        if start == first { first = second }
        second = start
    }

    /// Newest first, from the first expense to now. Always holds the current and previous period, and `selected`.
    func periods(firstExpense: Date?, selected: Date) -> [Date] {
        var period = unit.period(containing: now, calendar: calendar)
        let previous = unit.period(before: period, calendar: calendar)
        let earliest = min(firstExpense ?? now, previous.start)
        var starts = [period.start]
        while period.start > earliest, unit != .week || starts.count < Self.weekLimit {
            period = unit.period(before: period, calendar: calendar)
            starts.append(period.start)
        }
        if !starts.contains(selected) {
            starts.append(selected)
            starts.sort(by: >)
        }
        return starts
    }

    func comparison(of expenses: [Expense]) -> PeriodComparison {
        PeriodComparison(unit: unit, first: first, second: second, sameDaysOnly: sameDaysOnly,
                         expenses: expenses, now: now, calendar: calendar)
    }
}

enum CompareGrouping: String, CaseIterable, Identifiable {
    case category = "Category"
    case subcategory = "Subcategory"
    case payment = "Payment"

    var id: String { rawValue }
}

struct CompareRow: Identifiable {
    enum ID: Hashable {
        case category(PersistentIdentifier?)
        case noSubcategory(PersistentIdentifier)
        case payment(PaymentMethod)
    }

    let id: ID
    let name: String
    let iconName: String
    let color: Color
    /// Without dates.
    let filter: ExpenseFilter
    var first: Decimal = 0
    var second: Decimal = 0
    var firstCount = 0
    var secondCount = 0

    var difference: Decimal { first - second }
}

struct PeriodComparison {
    struct Period {
        /// The whole period.
        let interval: DateInterval
        /// The days that count toward the total.
        let range: DateInterval
        let isRunning: Bool
        /// The expenses in `range`.
        let expenses: [Expense]
        let total: Decimal
        /// Whether the whole period has any expense.
        let hasSpending: Bool
        /// One entry per day from the start, up to today for the running period.
        let runningTotals: [Decimal]
        let dayCount: Int
    }

    let unit: PeriodUnit
    let first: Period
    let second: Period
    let now: Date
    let calendar: Calendar

    init(
        unit: PeriodUnit,
        first: Date,
        second: Date,
        sameDaysOnly: Bool,
        expenses: [Expense],
        now: Date = .now,
        calendar: Calendar = .current
    ) {
        let intervals = [first, second].map { unit.period(containing: $0, calendar: calendar) }
        let cutsDays = sameDaysOnly && intervals.contains { $0.containsHalfOpen(now) }

        func period(_ interval: DateInterval) -> Period {
            let range = cutsDays ? unit.sameDays(of: interval, asOf: now, calendar: calendar) : interval
            let whole = expenses.filter { interval.containsHalfOpen($0.date) }
            let counted = whole.filter { range.containsHalfOpen($0.date) }
            let isRunning = interval.containsHalfOpen(now)

            func days(to date: Date) -> Int {
                calendar.dateComponents([.day], from: interval.start, to: date).day ?? 0
            }
            let dayCount = days(to: interval.end)
            let drawn = isRunning ? days(to: calendar.startOfDay(for: now)) + 1 : dayCount
            var daily = Array(repeating: Decimal(0), count: drawn)
            for expense in whole {
                let index = days(to: calendar.startOfDay(for: expense.date))
                if daily.indices.contains(index) { daily[index] += expense.amount }
            }
            var sum = Decimal(0)

            return Period(
                interval: interval,
                range: range,
                isRunning: isRunning,
                expenses: counted,
                total: counted.reduce(0) { $0 + $1.amount },
                hasSpending: !whole.isEmpty,
                runningTotals: daily.map { sum += $0; return sum },
                dayCount: dayCount
            )
        }

        self.unit = unit
        self.first = period(intervals[0])
        self.second = period(intervals[1])
        self.now = now
        self.calendar = calendar
    }

    /// Whether "Same days only" has something to cut.
    var hasRunningPeriod: Bool { first.isRunning || second.isRunning }

    var difference: Decimal { first.total - second.total }

    // MARK: Text

    /// "December", "December 2025", "Dec 14 – 20" or "2026".
    func name(of period: Period) -> String {
        let start = period.interval.start
        switch unit {
        case .week, .year:
            return PeriodLabel.title(of: period.interval, unit: unit, now: now, calendar: calendar)
        case .month:
            let style = PeriodLabel.style(calendar).month(.wide)
            return start.formatted(calendar.isDate(start, equalTo: now, toGranularity: .year) ? style : style.year())
        }
    }

    var runningCaption: String {
        let running = first.isRunning ? first : second
        return "\(unit == .week ? "This week" : name(of: running)) isn't over yet"
    }

    func differenceSentence(currency: String) -> String {
        if first.total == 0, second.total == 0 { return "No expenses in either period" }
        if difference == 0 { return "You spent the same" }
        var sentence = "You spent \(abs(difference).formattedCurrency(currency)) \(difference > 0 ? "more" : "less")"
        if second.total != 0 {
            let ratio = abs(difference / second.total).doubleValue
            sentence += " (\(ratio.formatted(.percent.precision(.fractionLength(0)))))"
        }
        return sentence
    }

    /// The first period against the second, for the Overview.
    func paceSubtitle(currency: String, hidden: Bool) -> String {
        let previous = name(of: second)
        guard second.hasSpending else { return "Nothing in \(previous) to compare with" }
        let amount = abs(difference).formattedCurrency(currency, hidden: hidden)
        let comparison = difference == 0 ? "Same as" : "\(amount) \(difference > 0 ? "more" : "less") than"
        guard first.isRunning else { return "\(comparison) \(previous)" }
        return "\(comparison) \(previous) by day \(first.runningTotals.count)"
    }

    // MARK: Rows

    /// Largest absolute difference first, then the largest first amount.
    func rows(by grouping: CompareGrouping) -> [CompareRow] {
        var rows: [CompareRow.ID: CompareRow] = [:]
        func add(_ expense: Expense, _ update: (inout CompareRow) -> Void) {
            let id = Self.rowID(of: expense, by: grouping)
            var row = rows[id] ?? Self.emptyRow(id, for: expense, by: grouping)
            update(&row)
            rows[id] = row
        }
        for expense in first.expenses {
            add(expense) { $0.first += expense.amount; $0.firstCount += 1 }
        }
        for expense in second.expenses {
            add(expense) { $0.second += expense.amount; $0.secondCount += 1 }
        }
        return rows.values.sorted {
            if abs($0.difference) != abs($1.difference) { return abs($0.difference) > abs($1.difference) }
            if $0.first != $1.first { return $0.first > $1.first }
            return $0.name < $1.name
        }
    }

    /// The row's expenses in the first period, or in the second when the first has none.
    func filter(for row: CompareRow) -> ExpenseFilter {
        var filter = row.filter
        filter.restrict(to: row.firstCount > 0 ? first.range : second.range)
        return filter
    }

    private static func rowID(of expense: Expense, by grouping: CompareGrouping) -> CompareRow.ID {
        switch grouping {
        case .category:
            return .category(expense.category?.mainCategory.persistentModelID)
        case .subcategory:
            guard let category = expense.category else { return .category(nil) }
            if !category.isSubcategory, category.hasSubcategories { return .noSubcategory(category.persistentModelID) }
            return .category(category.persistentModelID)
        case .payment:
            return .payment(expense.paymentMethod)
        }
    }

    private static func emptyRow(_ id: CompareRow.ID, for expense: Expense, by grouping: CompareGrouping) -> CompareRow {
        let category = grouping == .category ? expense.category?.mainCategory : expense.category
        switch id {
        case .category:
            return CompareRow(
                id: id,
                name: category?.path ?? "Uncategorized",
                iconName: category?.iconName ?? "questionmark",
                color: category?.color ?? Theme.uncategorized,
                filter: .category(category)
            )
        case .noSubcategory(let mainID):
            var filter = ExpenseFilter.category(category)
            filter.subcategoryIDs[mainID] = [mainID]
            return CompareRow(id: id, name: "\(category?.name ?? "") › No subcategory", iconName: "tray",
                              color: Theme.uncategorized, filter: filter)
        case .payment(let method):
            var filter = ExpenseFilter()
            filter.paymentMethods = [method]
            return CompareRow(id: id, name: method.title, iconName: method.icon, color: .accentColor, filter: filter)
        }
    }
}

enum PeriodLabel {
    static func style(_ calendar: Calendar) -> Date.FormatStyle {
        var style = Date.FormatStyle()
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return style
    }

    /// The picker's name for a period: "Dec 2026", "Dec 14 – 20" or "2026".
    static func title(of interval: DateInterval, unit: PeriodUnit, now: Date, calendar: Calendar) -> String {
        switch unit {
        case .week: range(interval, now: now, calendar: calendar)
        case .month: interval.start.formatted(style(calendar).month(.abbreviated).year())
        case .year: interval.start.formatted(style(calendar).year())
        }
    }

    /// "Dec 1 – 20" in the locale's order, with the year when it is not the current one.
    static func range(_ interval: DateInterval, now: Date, calendar: Calendar) -> String {
        let lastDay = interval.end.addingTimeInterval(-1)
        let isCurrentYear = calendar.isDate(lastDay, equalTo: now, toGranularity: .year)

        if calendar.isDate(interval.start, inSameDayAs: lastDay) {
            let day = style(calendar).month(.abbreviated).day()
            return interval.start.formatted(isCurrentYear ? day : day.year())
        }
        var days = Date.IntervalFormatStyle(calendar: calendar, timeZone: calendar.timeZone).month(.abbreviated).day()
        if !isCurrentYear { days = days.year() }
        return (interval.start..<lastDay).formatted(days)
    }
}
