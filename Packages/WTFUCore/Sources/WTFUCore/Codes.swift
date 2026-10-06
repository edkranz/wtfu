import Foundation

public enum CodeKind: Codable, Hashable, Sendable {
    case nfcUID(String)
    case nfcNDEF(String)
    case nfcWTFU(UUID)
    case barcode(symbology: String, payload: String)

    public var isNFC: Bool {
        if case .barcode = self { return false }
        return true
    }
}

public struct CodeSpec: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var kind: CodeKind
    public var createdAt: Date

    public init(id: UUID = UUID(), name: String, kind: CodeKind, createdAt: Date = .now) {
        self.id = id
        self.name = name
        self.kind = kind
        self.createdAt = createdAt
    }
}

/// Everything one NFC tap told us.
public struct NFCRead: Hashable, Sendable {
    /// Uppercase hex, no separators.
    public var identifier: String?
    /// SHA-256 hex of a non-empty NDEF message.
    public var ndefHash: String?
    /// From a `wtfu://tag/<uuid>` URI record written by WTFU.
    public var wtfuID: UUID?
    public var isBlankWritable: Bool

    public init(identifier: String? = nil, ndefHash: String? = nil, wtfuID: UUID? = nil, isBlankWritable: Bool = false) {
        self.identifier = identifier
        self.ndefHash = ndefHash
        self.wtfuID = wtfuID
        self.isBlankWritable = isBlankWritable
    }

    public static func hex(_ data: Data) -> String {
        data.map { String(format: "%02X", $0) }.joined()
    }
}

public enum ScanResult: Hashable, Sendable {
    case nfc(NFCRead)
    case barcode(symbology: String, payload: String)
}

public enum CodeMatcher {
    public static func match(_ result: ScanResult, in codes: [CodeSpec]) -> CodeSpec? {
        codes.first { code in
            switch (code.kind, result) {
            case let (.nfcUID(id), .nfc(read)): read.identifier == id
            case let (.nfcNDEF(hash), .nfc(read)): read.ndefHash == hash
            case let (.nfcWTFU(id), .nfc(read)): read.wtfuID == id
            case let (.barcode(symbology, payload), .barcode(scannedSymbology, scannedPayload)):
                symbology == scannedSymbology && payload == scannedPayload
            default: false
            }
        }
    }
}

extension AcceptedCodes {
    /// The codes that stop this alarm. A subset whose codes were all deleted falls back to every code.
    public func resolve(in codes: [CodeSpec]) -> [CodeSpec] {
        guard case .only(let ids) = self else { return codes }
        let chosen = codes.filter { ids.contains($0.id) }
        return chosen.isEmpty ? codes : chosen
    }
}

public enum NFCRegistrationOutcome: Equatable, Sendable {
    case register(CodeKind)
    case offerWrite
    case unusable
}

public enum NFCRegistration {
    /// One tap is enough when the tag's ID can't change: anything except a missing ID or an
    /// ISO 14443 random ID (4 bytes starting 0x08). nil means a second tap is needed to decide.
    public static func decide(first: NFCRead) -> NFCRegistrationOutcome? {
        if let id = first.wtfuID { return .register(.nfcWTFU(id)) }
        guard let uid = first.identifier, !uid.isEmpty else { return nil }
        let isRandom = uid.count == 8 && uid.hasPrefix("08")
        return isRandom ? nil : .register(.nfcUID(uid))
    }

    /// Two taps of the same tag decide how WTFU will recognise it.
    public static func decide(first: NFCRead, second: NFCRead) -> NFCRegistrationOutcome {
        if let id = first.identifier, id == second.identifier { return .register(.nfcUID(id)) }
        if let id = second.wtfuID { return .register(.nfcWTFU(id)) }
        if let hash = second.ndefHash, hash == first.ndefHash { return .register(.nfcNDEF(hash)) }
        if second.isBlankWritable { return .offerWrite }
        return .unusable
    }
}

public enum WTFUTagURL {
    public static func string(for id: UUID) -> String { "wtfu://tag/\(id.uuidString)" }

    public static func id(from url: URL) -> UUID? {
        guard url.scheme == "wtfu", url.host() == "tag" else { return nil }
        return UUID(uuidString: url.lastPathComponent)
    }
}
