import SwiftData
import SwiftUI

extension ModelContext {
    /// A failed save leaves no half-made change behind to be saved later.
    func saveOrRollBack() throws {
        do {
            try save()
        } catch {
            rollback()
            throw error
        }
    }
}

extension View {
    func saveErrorAlert(_ error: Binding<Error?>) -> some View {
        alert("Could not save", isPresented: Binding(
            get: { error.wrappedValue != nil },
            set: { if !$0 { error.wrappedValue = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(error.wrappedValue?.localizedDescription ?? "")
        }
    }
}
