import Testing
@testable import WTFUCore

/// Device log 2026-10-06 21:39: the app was open when the alarm fired, the scanner appeared on its own, and grace
/// silenced the ringing alarm 0.7 s later — then kept extending in the background. Grace needs the user to act.
struct EngagementTests {
    @Test func alarmFiringWhileAppIsOpenDoesNotSilenceIt() {
        var e = WakeEngagement()
        e.record(.presented)
        e.record(.sceneActive(fromBackground: false))  // alert appeared over the open app
        #expect(!e.allowsGrace(sceneActive: true))
    }

    @Test func deliberateActionsEnableGrace() {
        for event: WakeEngagement.Event in [.scanButton, .openedLink, .sceneActive(fromBackground: true), .touchedScanner] {
            var e = WakeEngagement()
            e.record(.presented)
            e.record(event)
            #expect(e.allowsGrace(sceneActive: true), "\(event)")
        }
    }

    @Test func graceNeverRunsWhileTheAppIsNotOnScreen() {
        var e = WakeEngagement()
        e.record(.scanButton)
        #expect(!e.allowsGrace(sceneActive: false))
    }

    @Test func aNewOccurrenceStartsUnengaged() {
        var e = WakeEngagement()
        e.record(.touchedScanner)
        e.record(.presented)
        #expect(!e.allowsGrace(sceneActive: true))
    }
}
