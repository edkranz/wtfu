import Foundation
import Testing
@testable import WTFUCore

struct GraceLedgerTests {
    let occ = Occurrence(alarmID: Fixtures.alarmID, start: Fixtures.date(2026, 10, 6, 6, 30))
    let t0 = Fixtures.date(2026, 10, 6, 6, 40)

    @Test func extendsInStepsAndSpendsOnlyTheTopUp() {
        var ledger = GraceLedger()
        #expect(ledger.extend(occ, now: t0, budget: 120) == t0.addingTimeInterval(30))
        #expect(ledger.extend(occ, now: t0.addingTimeInterval(10), budget: 120) == t0.addingTimeInterval(40))
        #expect(ledger.consumed[occ] == 40)
    }

    @Test func stopsAtBudget() {
        var ledger = GraceLedger()
        var now = t0
        for _ in 0..<20 {
            ledger.extend(occ, now: now, budget: 120)
            now = now.addingTimeInterval(10)
        }
        #expect(ledger.consumed[occ] == 120)
        #expect(ledger.extend(occ, now: t0.addingTimeInterval(500), budget: 120) == nil)
    }

    @Test func zeroBudgetNeverPauses() {
        var ledger = GraceLedger()
        #expect(ledger.extend(occ, now: t0, budget: 0) == nil)
        #expect(ledger.pausedUntil.isEmpty)
    }

    @Test func pruneDropsOldOccurrences() {
        var ledger = GraceLedger()
        ledger.extend(occ, now: t0, budget: 120)
        ledger.prune(before: Fixtures.date(2026, 10, 7))
        #expect(ledger.pausedUntil.isEmpty && ledger.consumed.isEmpty)
    }
}
