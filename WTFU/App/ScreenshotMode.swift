#if DEBUG
import Foundation
import SwiftData
import UIKit
import WTFUCore

/// Debug builds only: `-screenshot <scene>` wipes and seeds demo data, then opens one screen for App Store screenshots
/// (see scripts/capture-screenshots.sh). Scenes: alarms, editor, codes, settings, scan, escape, morning, ring.
@MainActor
enum ScreenshotMode {
    static let scene: String? = {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-screenshot"), i + 1 < args.count else { return nil }
        return args[i + 1]
    }()

    static var initialTab: RootView.Tab {
        switch scene {
        case "codes": .codes
        case "settings": .settings
        default: .alarms
        }
    }

    static var wakeStage: WakeFlowView.Stage? {
        switch scene {
        case "escape": .escape
        case "morning": .done(today(6, 42))
        default: nil
        }
    }

    /// The simulator has no NFC or camera; pretend it has NFC so the scanner shows its tag screen.
    static var fakesNFC: Bool { scene == "scan" }

    private static let weekdays: Set<Weekday> = [.monday, .tuesday, .wednesday, .thursday, .friday]

    static func prepare(_ services: AppServices) {
        guard let scene else { return }
        let context = services.container.mainContext
        try? context.delete(model: AlarmRecord.self)
        try? context.delete(model: CodeRecord.self)
        try? context.delete(model: WakeEventRecord.self)
        context.insert(CodeRecord(spec: CodeSpec(name: "Bathroom", kind: .nfcUID("04A29C115B7F"))))
        context.insert(CodeRecord(spec: CodeSpec(name: "Toothpaste", kind: .barcode(symbology: "VNBarcodeSymbologyEAN13", payload: "9300633612345"))))
        context.insert(CodeRecord(spec: CodeSpec(name: "Coffee jar", kind: .barcode(symbology: "VNBarcodeSymbologyQR", payload: "COFFEE"))))

        let main = AlarmSpec(hour: 6, minute: 30, weekdays: weekdays)
        var gym = AlarmSpec(hour: 5, minute: 45, weekdays: [.tuesday, .thursday])
        gym.label = "Gym"
        var weekend = AlarmSpec(hour: 8, minute: 0, weekdays: [.saturday, .sunday])
        weekend.isEnabled = false
        for spec in [main, gym, weekend] { context.insert(AlarmRecord(spec: spec)) }

        if scene == "scan" {
            // Rang a minute ago, so the planner reports it active and the real wake flow opens with a live countdown.
            let rang = Date.now.addingTimeInterval(-60)
            let parts = Calendar.current.dateComponents([.hour, .minute], from: rang)
            context.insert(AlarmRecord(spec: AlarmSpec(hour: parts.hour!, minute: parts.minute!, weekdays: Set(Weekday.allCases))))
        }
        if scene == "ring" {
            // Rings at the start of the next minute: lock the simulator and wait for the system alarm.
            let next = Calendar.current.dateComponents([.hour, .minute], from: Date.now.addingTimeInterval(60))
            context.insert(AlarmRecord(spec: AlarmSpec(hour: next.hour!, minute: next.minute!, weekdays: Set(Weekday.allCases))))
        }
        try? context.save()

        services.local.update {
            $0 = LocalState()
            $0.onboarded = true
            $0.home = HomeLocation(latitude: -33.8688, longitude: 151.2093)
            $0.monitoredAway = false
        }

        if wakeStage != nil {
            // Escape and good-morning screens: show the wake flow for this morning's 6:30 directly.
            Task {
                try? await Task.sleep(for: .seconds(1))
                services.router.present([Occurrence(alarmID: main.id, start: today(6, 30))])
            }
        }
    }

    static func editorRecord(_ services: AppServices) -> AlarmRecord? {
        guard scene == "editor" else { return nil }
        return try? services.container.mainContext.fetch(FetchDescriptor<AlarmRecord>()).first { $0.hour == 6 && $0.minute == 30 }
    }

    private static func today(_ hour: Int, _ minute: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: .now) ?? .now
    }
}
#endif
