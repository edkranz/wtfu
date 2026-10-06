import Foundation

public enum ScannerMode: String, Codable, Sendable {
    case camera
    case nfc
}

public struct ScannerModes: Equatable, Sendable {
    public var initial: ScannerMode
    public var alternative: ScannerMode?

    public init(initial: ScannerMode, alternative: ScannerMode?) {
        self.initial = initial
        self.alternative = alternative
    }
}

public enum ScannerModePicker {
    /// nil means no usable scanner: send the user to the escape phrase.
    public static func pick(for codes: [CodeSpec], lastUsed: ScannerMode?, cameraAvailable: Bool, nfcAvailable: Bool) -> ScannerModes? {
        let camera = cameraAvailable && codes.contains { !$0.kind.isNFC }
        let nfc = nfcAvailable && codes.contains { $0.kind.isNFC }
        switch (camera, nfc) {
        case (true, true):
            let initial = lastUsed ?? .camera
            return ScannerModes(initial: initial, alternative: initial == .camera ? .nfc : .camera)
        case (true, false): return ScannerModes(initial: .camera, alternative: nil)
        case (false, true): return ScannerModes(initial: .nfc, alternative: nil)
        case (false, false): return nil
        }
    }
}

public enum EscapePhrase {
    public static let standard = "I am a lazy sack and I accept the consequences"
    public static let minimumLength = 20

    public static func matches(_ typed: String, phrase: String) -> Bool {
        typed.trimmingCharacters(in: .whitespacesAndNewlines) == phrase.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// How many leading characters of `phrase` the user has typed correctly.
    public static func progress(_ typed: String, phrase: String) -> Int {
        zip(typed, phrase).prefix { $0 == $1 }.count
    }

    public static func isAcceptable(_ phrase: String) -> Bool {
        phrase.trimmingCharacters(in: .whitespacesAndNewlines).count >= minimumLength
    }
}

public enum GuardedAction: Equatable, Sendable {
    case editAlarm(UUID)
    case editCodes
    case editSettings
    case changeAwayMode
}

public enum LockPolicy {
    public static func allows(_ action: GuardedAction, active: [Occurrence]) -> Bool {
        guard !active.isEmpty else { return true }
        if case .editAlarm(let id) = action { return !active.contains { $0.alarmID == id } }
        return false
    }
}

public enum WakeTarget {
    /// Keep the wake flow on its occurrence while it rings; move to another ringing one if it stopped.
    public static func next(current: Occurrence?, active: [Occurrence]) -> Occurrence? {
        if let current, active.contains(current) { return current }
        return active.first ?? current
    }
}

/// "Good morning." only when it is; the wake-up screen greets by time of day.
public enum Greeting: String, Sendable {
    case morning, afternoon, evening, night

    public static func at(_ date: Date, calendar: Calendar = .current) -> Greeting {
        switch calendar.component(.hour, from: date) {
        case 4..<12: .morning
        case 12..<17: .afternoon
        case 17..<22: .evening
        default: .night
        }
    }

    public var word: String { rawValue + "." }
}

/// Whether the user has deliberately started dealing with the ringing alarm. Only then may the scanner hold the chain
/// back ("grace"); an alarm firing while the app happens to be open must keep ringing.
public struct WakeEngagement: Sendable {
    public enum Event: Sendable, CustomStringConvertible {
        /// The wake flow was shown for a (new) occurrence: starts unengaged.
        case presented
        /// The alarm's Scan button.
        case scanButton
        /// Tapping the alarm or its Live Activity (deep link).
        case openedLink
        /// The app became active; `fromBackground` means the user opened it, not an alert passing over it.
        case sceneActive(fromBackground: Bool)
        /// Any touch on the scanner screen.
        case touchedScanner

        public var description: String {
            switch self {
            case .presented: "presented"
            case .scanButton: "scanButton"
            case .openedLink: "openedLink"
            case .sceneActive(let fromBackground): "sceneActive(fromBackground: \(fromBackground))"
            case .touchedScanner: "touchedScanner"
            }
        }
    }

    public private(set) var engaged = false

    public init() {}

    public mutating func record(_ event: Event) {
        switch event {
        case .presented: engaged = false
        case .scanButton, .openedLink, .touchedScanner: engaged = true
        case .sceneActive(let fromBackground): if fromBackground { engaged = true }
        }
    }

    public func allowsGrace(sceneActive: Bool) -> Bool { engaged && sceneActive }
}
