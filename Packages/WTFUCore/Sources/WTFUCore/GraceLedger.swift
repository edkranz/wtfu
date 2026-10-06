import Foundation

/// Scan grace: while the scanner is open the chain is held back in `step`-sized top-ups, capped per occurrence.
public struct GraceLedger: Codable, Hashable, Sendable {
    public static let step: TimeInterval = 30

    public private(set) var consumed: [Occurrence: TimeInterval] = [:]
    public private(set) var pausedUntil: [Occurrence: Date] = [:]

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        consumed = (try? c.decodeIfPresent([Occurrence: TimeInterval].self, forKey: .consumed)) ?? [:]
        pausedUntil = (try? c.decodeIfPresent([Occurrence: Date].self, forKey: .pausedUntil)) ?? [:]
    }

    /// Would `extend` change anything right now? (False once the budget is spent and the pause has ended.)
    public func didChange(_ occurrence: Occurrence, at now: Date, budget: TimeInterval) -> Bool {
        var copy = self
        let before = (copy.pausedUntil[occurrence], copy.consumed[occurrence])
        copy.extend(occurrence, now: now, budget: budget)
        return before.0 != copy.pausedUntil[occurrence] || before.1 != copy.consumed[occurrence]
    }

    /// Holds the chain until `now + step` if budget remains. Returns the active pause end, or nil when there is none.
    @discardableResult
    public mutating func extend(_ occurrence: Occurrence, now: Date, budget: TimeInterval) -> Date? {
        let currentEnd = max(pausedUntil[occurrence] ?? now, now)
        let wanted = now.addingTimeInterval(Self.step).timeIntervalSince(currentEnd)
        let remaining = budget - (consumed[occurrence] ?? 0)
        let granted = min(max(wanted, 0), max(remaining, 0))
        guard granted > 0 else {
            guard let end = pausedUntil[occurrence], end > now else { return nil }
            return end
        }
        consumed[occurrence, default: 0] += granted
        let end = currentEnd.addingTimeInterval(granted)
        pausedUntil[occurrence] = end
        return end
    }

    public mutating func prune(before date: Date) {
        pausedUntil = pausedUntil.filter { $0.key.start >= date }
        consumed = consumed.filter { $0.key.start >= date }
    }
}
