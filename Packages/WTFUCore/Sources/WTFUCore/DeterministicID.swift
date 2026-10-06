import CryptoKit
import Foundation

/// Stable AlarmKit IDs so planning the same state twice yields the same alarms (sync is idempotent).
public enum DeterministicID {
    public static func make(_ occurrence: Occurrence, fireDate: Date, role: AlarmRole, tone: String? = nil) -> UUID {
        let key = "\(occurrence.alarmID.uuidString)|\(Int(occurrence.start.timeIntervalSince1970))|\(Int(fireDate.timeIntervalSince1970))|\(role.rawValue)|\(tone ?? "")"
        var b = Array(SHA256.hash(data: Data(key.utf8)).prefix(16))
        b[6] = (b[6] & 0x0F) | 0x50
        b[8] = (b[8] & 0x3F) | 0x80
        return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
    }
}
