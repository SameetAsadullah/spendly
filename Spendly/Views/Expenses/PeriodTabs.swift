import SwiftUI

/// All time and one tab per month. A range from the filter sheet that is neither gets its own tab.
struct PeriodTabs: View {
    @Binding var filter: ExpenseFilter
    let months: [Date]

    private var selectedMonth: Date? { filter.selectedMonth() }

    private var otherRange: String? {
        guard filter.datePreset != .allTime else { return nil }
        if let selectedMonth, months.contains(selectedMonth) { return nil }
        return filter.dateLabel
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 20) {
            tab("All time", isSelected: filter.datePreset == .allTime) {
                filter.setPreset(.allTime)
            }
            if let otherRange {
                tab(otherRange, isSelected: true) {}
            }
            ViewThatFits(in: .horizontal) {
                monthTabs
                    .frame(maxWidth: .infinity, alignment: .leading)
                scrollingMonths
            }
        }
        .background(alignment: .bottom) {
            Rectangle().fill(Color(.separator)).frame(height: 0.5)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private var monthTabs: some View {
        HStack(alignment: .bottom, spacing: 20) {
            ForEach(months, id: \.self) { month in
                tab(Self.title(for: month), isSelected: otherRange == nil && month == selectedMonth) {
                    filter.select(month: month)
                }
                .accessibilityLabel(month.formatted(.dateTime.month(.wide).year()))
                .id(month)
            }
        }
    }

    private var scrollingMonths: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) { monthTabs }
                .defaultScrollAnchor(.trailing)
                .onAppear {
                    // The newest month shows already. Any other scroll here also moves the list under the title.
                    if let selectedMonth, selectedMonth != months.last {
                        proxy.scrollTo(selectedMonth, anchor: .center)
                    }
                }
        }
    }

    /// "Nov", or "Nov 2025" outside the current year.
    static func title(for month: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        calendar.isDate(month, equalTo: now, toGranularity: .year)
            ? month.formatted(.dateTime.month(.abbreviated))
            : month.formatted(.dateTime.month(.abbreviated).year())
    }

    private func tab(_ title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.snappy) { action() }
        } label: {
            VStack(spacing: 7) {
                Text(title)
                    .font(.callout.weight(isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                    .lineLimit(1)
                    .fixedSize()
                Capsule()
                    .fill(isSelected ? Color.accentColor : .clear)
                    .frame(height: 2.5)
            }
            .fixedSize(horizontal: true, vertical: false)
            .padding(.top, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The filter button, then one chip per main category. A tap shows only that category.
struct CategoryChipRow: View {
    @Binding var filter: ExpenseFilter
    let mainCategories: [ExpenseCategory]
    let showsUncategorized: Bool
    let onShowFilters: () -> Void

    private let chipBackground = Color(.secondarySystemGroupedBackground)

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button(action: onShowFilters) {
                    Image(systemName: "line.3.horizontal.decrease")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(filter.hasDetailFilters ? Color.white : Color.accentColor)
                        .frame(width: 34, height: 34)
                        .background(filter.hasDetailFilters ? Theme.brandFill : chipBackground, in: Circle())
                }
                .accessibilityLabel("Filter and Sort")
                .accessibilityValue(filter.hasDetailFilters ? "Active" : "")

                chip("All", isSelected: !filter.hasCategoryFilter) { filter.clearCategories() }
                ForEach(mainCategories) { category in
                    chip(category.name, icon: category.iconName, tint: category.color,
                         isSelected: filter.categoryIDs.contains(category.persistentModelID)) {
                        filter.toggleOnly(category)
                    }
                }
                if showsUncategorized {
                    chip("Uncategorized", icon: "questionmark", tint: Theme.uncategorized,
                         isSelected: filter.includeUncategorized) {
                        filter.toggleOnly(nil)
                    }
                }
            }
            .buttonStyle(.plain)
        }
        .scrollClipDisabled()
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private func chip(_ text: String, icon: String? = nil, tint: Color? = nil, isSelected: Bool,
                      action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.snappy) { action() }
        } label: {
            Chip(text: text, icon: icon, iconTint: tint, isSelected: isSelected, background: chipBackground)
        }
    }
}
