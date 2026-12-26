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
        let comparison = mode == .pace
            ? PeriodComparison(unit: .month, first: month, second: previousMonth, sameDaysOnly: true, expenses: expenses)
            : nil
        let totals = mode == .sixMonths ? MonthlyTrend.totals(for: expenses, monthsEndingAt: month, count: 6) : []

        // One header and one picker for all modes, so the picker's selection can slide.
        VStack(alignment: .leading, spacing: 14) {
            CardHeader(title: "Spending", subtitle: comparison?.paceSubtitle(currency: currency, hidden: hidesAmounts)
                       ?? (mode == .daily ? dailySubtitle : averageSubtitle(of: totals))) {
                if mode == .sixMonths {
                    NavigationLink {
                        TrendsView(endMonth: month)
                    } label: {
                        Text("See all")
                    }
                }
            }
            Picker("Spending view", selection: $mode) {
                ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            if let comparison {
                RunningTotalChart(comparison: comparison, currency: currency)
                    .frame(minHeight: Self.chartHeight, alignment: .top)
            } else if mode == .daily {
                DailySpendingChart(
                    daily: summary.daily,
                    interval: summary.interval,
                    average: summary.dailyAverage,
                    currency: currency,
                    height: Self.chartHeight
                )
            } else {
                MonthlyTrendChart(
                    totals: totals,
                    currency: currency,
                    highlightedMonth: month,
                    style: .compact,
                    height: Self.chartHeight
                )
            }
        }
        .card()
    }

    /// "Dec 1–26 so far", or "Nov 1–30" for a finished month.
    private var dailySubtitle: String {
        let label = summary.comparison.label(for: month)
        return summary.comparison.dayCount == nil ? "\(label) 1–\(summary.daysCounted)" : "\(label) so far"
    }

    private func averageSubtitle(of totals: [MonthTotal]) -> String {
        MonthlyTrend.average(of: totals, history: expenses)
            .map { "Average \($0.formattedCurrency(currency, fractionDigits: 0, hidden: hidesAmounts)) a month" }
            ?? "Not enough history for an average yet"
    }
}
