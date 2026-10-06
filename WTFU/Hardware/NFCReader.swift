import CoreNFC
import CryptoKit
import Foundation
import WTFUCore

enum NFCReaderError: Error { case unsupportedTag }

@MainActor
final class NFCReader: NSObject, NFCTagReaderSessionDelegate {
    #if DEBUG
    static var isAvailable: Bool { NFCTagReaderSession.readingAvailable || ScreenshotMode.fakesNFC }
    #else
    static var isAvailable: Bool { NFCTagReaderSession.readingAvailable }
    #endif

    private var session: NFCTagReaderSession?
    private var continuation: CheckedContinuation<NFCRead, Error>?
    private var writeID: UUID?
    private var idOnlyWhenPermanent = false
    private var started = ContinuousClock.now

    /// `idOnlyWhenPermanent`: stop after the tag's ID when it can't change — skips the NDEF status
    /// and NDEF read round trips, which are the slow part and unnecessary for UID matching.
    func read(prompt: String, idOnlyWhenPermanent: Bool = false) async throws -> NFCRead {
        try await begin(prompt: prompt, write: nil, idOnlyWhenPermanent: idOnlyWhenPermanent)
    }

    /// Writes a WTFU record, only ever to a blank writable tag.
    func write(_ id: UUID, prompt: String) async throws -> NFCRead {
        try await begin(prompt: prompt, write: id, idOnlyWhenPermanent: false)
    }

    private func begin(prompt: String, write: UUID?, idOnlyWhenPermanent: Bool) async throws -> NFCRead {
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            writeID = write
            self.idOnlyWhenPermanent = idOnlyWhenPermanent
            started = .now
            let session = NFCTagReaderSession(pollingOption: [.iso14443, .iso15693], delegate: self, queue: .main)
            session?.alertMessage = prompt
            self.session = session
            session?.begin()
        }
    }

    nonisolated func tagReaderSessionDidBecomeActive(_ session: NFCTagReaderSession) {}

    nonisolated func tagReaderSession(_ session: NFCTagReaderSession, didInvalidateWithError error: Error) {
        MainActor.assumeIsolated { finish(.failure(error)) }
    }

    nonisolated func tagReaderSession(_ session: NFCTagReaderSession, didDetect tags: [NFCTag]) {
        MainActor.assumeIsolated {
            guard let tag = tags.first else { return }
            Task { await handle(session, tag) }
        }
    }

    private func handle(_ session: NFCTagReaderSession, _ tag: NFCTag) async {
        started = .now  // time from tag detection, not from when the sheet opened
        do {
            try await session.connect(to: tag)
            let identifier: Data
            let ndefTag: NFCNDEFTag
            switch tag {
            case .miFare(let t): identifier = t.identifier; ndefTag = t
            case .iso15693(let t): identifier = t.identifier; ndefTag = t
            case .feliCa(let t): identifier = t.currentIDm; ndefTag = t
            case .iso7816: throw NFCReaderError.unsupportedTag
            @unknown default: throw NFCReaderError.unsupportedTag
            }
            var read = NFCRead(identifier: NFCRead.hex(identifier))
            let permanent = writeID == nil && NFCRegistration.decide(first: read) != nil
            let (status, _) = idOnlyWhenPermanent && permanent ? (NFCNDEFStatus.notSupported, 0) : try await ndefTag.queryNDEFStatus()
            if status != .notSupported {
                let message = try? await ndefTag.readNDEF()
                if let message, !message.records.isEmpty {
                    read.ndefHash = Self.hash(message)
                    read.wtfuID = Self.wtfuID(message)
                } else if status == .readWrite {
                    read.isBlankWritable = true
                    if let id = writeID {
                        try await ndefTag.writeNDEF(Self.message(for: id))
                        read.wtfuID = id
                        read.isBlankWritable = false
                    }
                }
            }
            session.invalidate()
            Diagnostics.log("nfc read took \((ContinuousClock.now - started).formatted(.units(allowed: [.milliseconds]))) ndef=\(status != .notSupported)")
            finish(.success(read))
        } catch {
            session.invalidate(errorMessage: "Try again")
            finish(.failure(error))
        }
    }

    private func finish(_ result: Result<NFCRead, Error>) {
        continuation?.resume(with: result)
        continuation = nil
        session = nil
        writeID = nil
    }

    private static func hash(_ message: NFCNDEFMessage) -> String {
        var data = Data()
        for record in message.records {
            data.append(UInt8(record.typeNameFormat.rawValue))
            data.append(record.type)
            data.append(record.identifier)
            data.append(record.payload)
        }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func wtfuID(_ message: NFCNDEFMessage) -> UUID? {
        message.records.lazy.compactMap { $0.wellKnownTypeURIPayload() }.compactMap(WTFUTagURL.id(from:)).first
    }

    private static func message(for id: UUID) -> NFCNDEFMessage {
        NFCNDEFMessage(records: [NFCNDEFPayload.wellKnownTypeURIPayload(string: WTFUTagURL.string(for: id))!])
    }
}
