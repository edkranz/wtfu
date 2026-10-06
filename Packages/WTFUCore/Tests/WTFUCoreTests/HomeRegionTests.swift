import Testing
@testable import WTFUCore

struct HomeRegionTests {
    // CLMonitor throws "Monitor name is not valid" for any non-alphanumeric character (device crash 2026-10-06).
    @Test func monitorNameIsAlphanumeric() {
        #expect(!HomeRegion.monitorName.isEmpty)
        #expect(HomeRegion.monitorName.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) })
        #expect(HomeRegion.conditionID.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) })
    }
}
