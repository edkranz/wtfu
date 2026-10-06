import CoreNFC
import CryptoKit
import Foundation
import WTFUCore

enum TagReaderError: Error {
    case unsupportedTag
    case unavailable
}

/// One NFC read (or blank-tag write) at a time. Starting a new read ends the previous one; cancelling the calling
/// task ends the session. Callbacks from a session that's no longer current are ignored.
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
    private var accept: ((NFCRead) -> Bool)?

    var isReading: Bool { continuation != nil }

    /// - `idOnlyWhenPermanent`: stop after the tag's ID when it can't change (skips the slow NDEF round trips).
    /// - `accept`: when it returns false the sheet says "Wrong tag" and keeps listening, instead of closing with a
    ///   success tick and making the user start again.
    func read(prompt: String, idOnlyWhenPermanent: Bool = false, accept: ((NFCRead) -> Bool)? = nil) async throws -> NFCRead {
        try await begin(prompt: prompt, write: nil, idOnlyWhenPermanent: idOnlyWhenPermanent, accept: accept)
    }

    /// Writes a WTFU record, only ever to a tag that is genuinely blank.
    func write(_ id: UUID, prompt: String) async throws -> NFCRead {
        try await begin(prompt: prompt, write: id, idOnlyWhenPermanent: false, accept: nil)
    }

    func cancel() {
        let current = session
        current?.invalidate()
        finish(.failure(CancellationError()), from: current)
    }

    private func begin(prompt: String, write: UUID?, idOnlyWhenPermanent: Bool, accept: ((NFCRead) -> Bool)?) async throws -> NFCRead {
        if isReading { cancel() }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                guard let session = NFCTagReaderSession(pollingOption: [.iso14443, .iso15693], delegate: self, queue: .main) else {
                    continuation.resume(throwing: TagReaderError.unavailable)
                    return
                }
                self.continuation = continuation
                self.writeID = write
                self.idOnlyWhenPermanent = idOnlyWhenPermanent
                self.accept = accept
                self.session = session
                session.alertMessage = prompt
                session.begin()
            }
        } onCancel: {
            Task { @MainActor in self.cancel() }
        }
    }

    nonisolated func tagReaderSessionDidBecomeActive(_ session: NFCTagReaderSession) {}

    nonisolated func tagReaderSession(_ session: NFCTagReaderSession, didInvalidateWithError error: Error) {
        MainActor.assumeIsolated { finish(.failure(error), from: session) }
    }

    nonisolated func tagReaderSession(_ session: NFCTagReaderSession, didDetect tags: [NFCTag]) {
        MainActor.assumeIsolated {
            guard session === self.session, let tag = tags.first else { return }
            Task { await handle(session, tag) }
        }
    }

    private func handle(_ session: NFCTagReaderSession, _ tag: NFCTag) async {
        let started = ContinuousClock.now
        do {
            try await session.connect(to: tag)
            let identifier: Data
            let ndefTag: NFCNDEFTag
            switch tag {
            case .miFare(let t): identifier = t.identifier; ndefTag = t
            case .iso15693(let t): identifier = t.identifier; ndefTag = t
            case .feliCa(let t): identifier = t.currentIDm; ndefTag = t
            case .iso7816: throw TagReaderError.unsupportedTag
            @unknown default: throw TagReaderError.unsupportedTag
            }
            var read = NFCRead(identifier: NFCRead.hex(identifier))
            let permanent = writeID == nil && NFCRegistration.decide(first: read) != nil
            var usedNDEF = false
            if !(idOnlyWhenPermanent && permanent) {
                // NDEF problems never throw away the ID already read.
                if let (status, _) = try? await ndefTag.queryNDEFStatus(), status != .notSupported {
                    usedNDEF = true
                    do {
                        let message = try await ndefTag.readNDEF()
                        if !message.records.isEmpty {
                            read.ndefHash = Self.hash(message)
                            read.wtfuID = Self.wtfuID(message)
                        } else if status == .readWrite {
                            read.isBlankWritable = true
                        }
                    } catch let error as CoreNFC.NFCReaderError where error.code == .ndefReaderSessionErrorZeroLengthMessage {
                        read.isBlankWritable = status == .readWrite  // genuinely empty
                    } catch {
                        // Unreadable data: never treat as blank (it might hold something we'd overwrite).
                    }
                    if let id = writeID, read.isBlankWritable {
                        try await ndefTag.writeNDEF(Self.message(for: id))
                        read.wtfuID = id
                        read.isBlankWritable = false
                    }
                }
            }
            if let accept, !accept(read) {
                Diagnostics.log("nfc read: not an accepted tag, listening again")
                session.alertMessage = "Wrong tag"
                session.restartPolling()
                return
            }
            session.invalidate()
            Diagnostics.log("nfc read took \((ContinuousClock.now - started).formatted(.units(allowed: [.milliseconds]))) ndef=\(usedNDEF)")
            finish(.success(read), from: session)
        } catch {
            session.invalidate(errorMessage: "Try again")
            finish(.failure(error), from: session)
        }
    }

    private func finish(_ result: Result<NFCRead, Error>, from source: NFCTagReaderSession?) {
        guard let source, source === session else { return }  // stale session
        continuation?.resume(with: result)
        continuation = nil
        session = nil
        writeID = nil
        accept = nil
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
