import SwiftData
import SwiftUI

struct SelectTabAction {
    fileprivate var handler: (RootView.AppTab) -> Void = { _ in }

    func callAsFunction(_ tab: RootView.AppTab) { handler(tab) }
}

private struct SelectTabKey: EnvironmentKey {
    static let defaultValue = SelectTabAction()
}

extension EnvironmentValues {
    /// Switches the root tab bar. Does nothing outside RootView, such as in previews.
    var selectTab: SelectTabAction {
        get { self[SelectTabKey.self] }
        set { self[SelectTabKey.self] = newValue }
    }
}

struct RootView: View {
    enum AppTab: Hashable {
        case overview, expenses, loans, categories, settings
    }

    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isCoveredByLock) private var isCoveredByLock
    @State private var selection: AppTab = .overview
    @State private var showsNewExpense = false
    private let requests = ShortcutRequests.shared

    var body: some View {
        TabView(selection: $selection) {
            DashboardView()
                .tabItem { Label("Overview", systemImage: "chart.pie.fill") }
                .tag(AppTab.overview)

            ExpensesTab()
                .tabItem { Label("Expenses", systemImage: "list.bullet") }
                .tag(AppTab.expenses)

            LoansView()
                .tabItem { Label("Loans", systemImage: "arrow.left.arrow.right") }
                .tag(AppTab.loans)

            CategoryListView()
                .tabItem { Label("Categories", systemImage: "square.grid.2x2.fill") }
                .tag(AppTab.categories)

            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                .tag(AppTab.settings)
        }
        .environment(\.selectTab, SelectTabAction { selection = $0 })
        // The editor raises the keyboard, which would be above the lock, so it waits for the unlock.
        .onChange(of: requests.wantsNewExpense && !isCoveredByLock, initial: true) { _, isDue in
            if isDue { openNewExpense() }
        }
        .sheet(isPresented: $showsNewExpense) {
            ExpenseEditorView(route: .new)
        }
        .task {
            DefaultCategories.seedIfNeeded(in: context)
            addDueRepeats()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                addDueRepeats()
            }
        }
    }

    private func addDueRepeats() {
        if RecurringExpenseProcessor.process(in: context) > 0 {
            Task { await BudgetAlerts.check(in: context) }
        }
    }

    /// Leaves an open sheet as it is, so nothing typed is lost.
    private func openNewExpense() {
        requests.wantsNewExpense = false
        let isSheetOpen = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .filter { $0.windowLevel == .normal }
            .contains {
                let presented = $0.rootViewController?.presentedViewController
                return presented != nil && !(presented is UISearchController)
            }
        if !isSheetOpen {
            showsNewExpense = true
        }
    }
}

#if DEBUG
#Preview {
    RootView()
        .modelContainer(PreviewData.container)
}
#endif
