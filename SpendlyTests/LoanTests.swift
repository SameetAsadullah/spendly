import Foundation
import SwiftData
import Testing
@testable import Spendly

@MainActor
struct LoanTests {
    let container: ModelContainer
    let context: ModelContext

    init() throws {
        container = try ModelContainer.spendly(inMemory: true)
        context = container.mainContext
    }

    @Test func paymentsReduceWhatIsLeft() throws {
        let loan = Loan(person: "A", amount: 300)
        context.insert(loan)
        loan.record(LoanPayment(amount: 50), in: context)
        loan.record(LoanPayment(amount: 100), in: context)

        #expect(loan.paid == 150)
        #expect(loan.remaining == 150)
        #expect(loan.progress == 0.5)
        #expect(!loan.isSettled)
    }

    @Test func fullPaymentSettlesTheLoan() throws {
        let loan = Loan(person: "A", amount: Decimal(string: "60.25")!)
        context.insert(loan)
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        loan.record(LoanPayment(amount: Decimal(string: "60.25")!, date: day), in: context)

        #expect(loan.remaining == 0)
        #expect(loan.settledAt == day)
    }

    @Test func removingAPaymentReopensTheLoan() throws {
        let loan = Loan(person: "A", amount: 40)
        context.insert(loan)
        let payment = LoanPayment(amount: 40)
        loan.record(payment, in: context)
        #expect(loan.isSettled)

        loan.remove(payment, in: context)
        #expect(loan.remaining == 40)
        #expect(!loan.isSettled)
    }

    @Test func dueDaysCountWholeDays() {
        let calendar = Calendar(identifier: .gregorian)
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 22))!
        let loan = Loan(person: "A", amount: 1, dueDate: calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 8)))

        #expect(loan.daysUntilDue(now: now, calendar: calendar) == -2)
        #expect(loan.isOverdue(now: now))
        loan.settledAt = now
        #expect(!loan.isOverdue(now: now))
    }

    @Test func raisingTheAmountReopensASettledLoan() throws {
        let loan = Loan(person: "A", amount: 40)
        context.insert(loan)
        loan.record(LoanPayment(amount: 40), in: context)

        loan.changeAmount(to: 55)
        #expect(loan.remaining == 15)
        #expect(!loan.isSettled)

        loan.changeAmount(to: 40)
        #expect(loan.isSettled)
    }

    @Test func aLoanMarkedSettledStaysSettledWhenTheAmountDoesNotGoUp() {
        let loan = Loan(person: "A", amount: 90)
        context.insert(loan)
        loan.settledAt = Date(timeIntervalSince1970: 1_800_000_000)

        loan.changeAmount(to: 90)
        loan.changeAmount(to: 70)

        #expect(loan.settledAt == Date(timeIntervalSince1970: 1_800_000_000))
    }
}
