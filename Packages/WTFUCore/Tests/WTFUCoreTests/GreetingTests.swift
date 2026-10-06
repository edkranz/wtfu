import Testing
@testable import WTFUCore

struct GreetingTests {
    @Test func greetingFollowsTimeOfDay() {
        func at(_ h: Int) -> Greeting { Greeting.at(Fixtures.date(2026, 10, 6, h, 15), calendar: Fixtures.calendar) }
        #expect(at(6) == .morning)
        #expect(at(11) == .morning)
        #expect(at(12) == .afternoon)
        #expect(at(17) == .evening)
        #expect(at(22) == .night)
        #expect(at(3) == .night)
        #expect(Greeting.morning.word == "morning.")
    }
}
