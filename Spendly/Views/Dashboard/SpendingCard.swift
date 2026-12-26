import SwiftUI

/// The shown month's spending as a running total, by day, or against the months before.
struct SpendingCard: View {
    enum Mode: String, CaseIterable, Identifiable {
        case pace = "Pace"
        case daily = "Daily"
        case sixMonths = "6 months"

        var id: String { rawValue }
    }

    @Environment(\.hidesAmounts) private var hidesAmounts
    @AppStorage(AppSettings.spendingModeKey) private var mode: Mode = .pace
    let expenses: [Expense]
    let summary: MonthSummary
    let month: Date
    let previousMonth: Date
    let currency: String

    /// The height of the pace chart with its legend, shared by the other charts so the page does not jump.
    private static let chartHeight: CGFloat = 206

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch mode {
            case .pace: pace
            case .daily: daily
            case .sixMonths: sixMonths
            }
        }
        .card()
    }

    private var picker: some View {
        Picker("Spending view", selection: $mode) {
            ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
    }

    @ViewBuilder
    private var pace: some View {
        let comparison = PeriodComparison(unit: .month, first: month, second: previousMonth,
                                          sameDaysOnly: true, expenses: expenses)
        CardHeader(title: "Spending", subtitle: comparison.paceSubtitle(currency: currency, hidden: hidesAmounts))
        picker
        RunningTotalChart(comparison: comparison, currency: currency)
            .frame(minHeight: Self.chartHeight, alignment: .top)
    }

    @ViewBuilder
    private var daily: some View {
        let lastDay = Calendar.current.date(byAdding: .day, value: summary.daysCounted - 1, to: summary.interval.start)
            ?? summary.interval.start
        let range = "\(summary.interval.start.formatted(.dateTime.month(.abbreviated).day())) – \(lastDay.formatted(.dateTime.day()))"
        let isCurrentMonth = Calendar.current.isDate(month, equalTo: .now, toGranularity: .month)

        CardHeader(title: "Spending", subtitle: isCurrentMonth ? "\(range) so far" : range)
        picker
        DailySpendingChart(
            daily: summary.daily,
            interval: summary.interval,
            average: summary.dailyAverage,
            currency: currency,
            height: Self.chartHeight
        )
    }

    @ViewBuilder
    private var sixMonths: some View {
        let totals = MonthlyTrend.totals(for: expenses, monthsEndingAt: month, count: 6)
        let average = MonthlyTrend.average(of: totals, history: expenses)
        let subtitle = average.map { "Average \($0.formattedCurrency(currency, fractionDigits: 0, hidden: hidesAmounts)) a month" }
            ?? "Not enough history for an average yet"

        CardHeader(title: "Spending", subtitle: subtitle) {
            NavigationLink {
                TrendsView(endMonth: month)
            } label: {
                Text("See all")
            }
        }
        picker
        MonthlyTrendChart(
            totals: totals,
            currency: currency,
            highlightedMonth: month,
            style: .compact,
            height: Self.chartHeight
        )
    }
}
