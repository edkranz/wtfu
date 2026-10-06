import Foundation
import Testing
@testable import WTFUCore

struct WakeRulesTests {
    let nfc = CodeSpec(name: "Tag", kind: .nfcUID("AB"))
    let qr = CodeSpec(name: "QR", kind: .barcode(symbology: "VNBarcodeSymbologyQR", payload: "x"))

    @Test func scannerModeFollowsAcceptedCodesAndLastUse() {
        #expect(ScannerModePicker.pick(for: [nfc], lastUsed: nil, cameraAvailable: true, nfcAvailable: true) == ScannerModes(initial: .nfc, alternative: nil))
        #expect(ScannerModePicker.pick(for: [qr], lastUsed: .nfc, cameraAvailable: true, nfcAvailable: true) == ScannerModes(initial: .camera, alternative: nil))
        #expect(ScannerModePicker.pick(for: [nfc, qr], lastUsed: nil, cameraAvailable: true, nfcAvailable: true) == ScannerModes(initial: .camera, alternative: .nfc))
        #expect(ScannerModePicker.pick(for: [nfc, qr], lastUsed: .nfc, cameraAvailable: true, nfcAvailable: true) == ScannerModes(initial: .nfc, alternative: .camera))
        #expect(ScannerModePicker.pick(for: [nfc], lastUsed: nil, cameraAvailable: true, nfcAvailable: false) == nil)
    }

    @Test func escapePhraseTrimsButKeepsCase() {
        let phrase = EscapePhrase.standard
        #expect(EscapePhrase.matches(phrase + " \n", phrase: phrase))
        #expect(!EscapePhrase.matches(phrase.lowercased(), phrase: phrase))
        #expect(EscapePhrase.progress("I am a lazy", phrase: phrase) == 11)
        #expect(EscapePhrase.progress("I am b", phrase: phrase) == 5)
        #expect(!EscapePhrase.isAcceptable("too short"))
        #expect(EscapePhrase.isAcceptable(phrase))
    }

    @Test func locksOnlyWhileSomethingIsActive() {
        let ringing = Occurrence(alarmID: Fixtures.alarmID, start: Fixtures.date(2026, 10, 6, 6, 30))
        #expect(LockPolicy.allows(.editCodes, active: []))
        #expect(!LockPolicy.allows(.editCodes, active: [ringing]))
        #expect(!LockPolicy.allows(.editSettings, active: [ringing]))
        #expect(!LockPolicy.allows(.changeAwayMode, active: [ringing]))
        #expect(!LockPolicy.allows(.editAlarm(Fixtures.alarmID), active: [ringing]))
        #expect(LockPolicy.allows(.editAlarm(UUID()), active: [ringing]))
    }
}
