import SwiftData
import SwiftUI

extension ModelContainer {
    /// The one store of the process, shared by the app and its shortcuts.
    static let app: ModelContainer = {
        do {
            return try .spendly()
        } catch {
            fatalError("Could not open the expense store: \(error)")
        }
    }()
}

@main
struct SpendlyApp: App {
    @AppStorage(AppSettings.appearanceKey) private var appearance: Appearance = .system

    var body: some Scene {
        WindowGroup {
            RootView()
                .appLock()
                .preferredColorScheme(appearance.colorScheme)
        }
        .modelContainer(.app)
    }
}
