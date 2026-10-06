import Foundation
import Testing
@testable import WTFUCore

struct CodesTests {
    let tag = CodeSpec(name: "Bathroom", kind: .nfcUID("04A29C115B7F"))
    let paste = CodeSpec(name: "Toothpaste", kind: .barcode(symbology: "VNBarcodeSymbologyEAN13", payload: "9300633612345"))
    let written = CodeSpec(name: "Kettle", kind: .nfcWTFU(UUID(uuidString: "11111111-2222-3333-4444-555555555555")!))

    @Test func matchesEachKindExactly() {
        let codes = [tag, paste, written]
        #expect(CodeMatcher.match(.nfc(NFCRead(identifier: "04A29C115B7F")), in: codes) == tag)
        #expect(CodeMatcher.match(.barcode(symbology: "VNBarcodeSymbologyEAN13", payload: "9300633612345"), in: codes) == paste)
        #expect(CodeMatcher.match(.barcode(symbology: "VNBarcodeSymbologyQR", payload: "9300633612345"), in: codes) == nil)
        #expect(CodeMatcher.match(.nfc(NFCRead(identifier: "FFFF", wtfuID: written.kindWTFUID)), in: codes) == written)
        #expect(CodeMatcher.match(.nfc(NFCRead(identifier: "FFFF")), in: codes) == nil)
    }

    @Test func acceptedCodesResolveWithFallbackToAny() {
        let all = [tag, paste]
        #expect(AcceptedCodes.any.resolve(in: all) == all)
        #expect(AcceptedCodes.only([paste.id]).resolve(in: all) == [paste])
        #expect(AcceptedCodes.only([UUID()]).resolve(in: all) == all)
    }

    @Test func registrationPrefersStableUID() {
        #expect(NFCRegistration.decide(first: NFCRead(identifier: "AB"), second: NFCRead(identifier: "AB")) == .register(.nfcUID("AB")))
    }

    @Test func registrationFallsBackForRandomisedIDs() {
        let id = UUID()
        #expect(NFCRegistration.decide(first: NFCRead(identifier: "01"), second: NFCRead(identifier: "02", wtfuID: id)) == .register(.nfcWTFU(id)))
        #expect(NFCRegistration.decide(first: NFCRead(identifier: "01", ndefHash: "h"), second: NFCRead(identifier: "02", ndefHash: "h")) == .register(.nfcNDEF("h")))
        #expect(NFCRegistration.decide(first: NFCRead(identifier: "01", isBlankWritable: true), second: NFCRead(identifier: "02", isBlankWritable: true)) == .offerWrite)
        #expect(NFCRegistration.decide(first: NFCRead(identifier: "01"), second: NFCRead(identifier: "02")) == .unusable)
    }

    @Test func tagURLRoundTrips() {
        let id = UUID()
        #expect(WTFUTagURL.id(from: URL(string: WTFUTagURL.string(for: id))!) == id)
        #expect(WTFUTagURL.id(from: URL(string: "https://example.com/tag/\(id)")!) == nil)
    }

    @Test func hexIsUppercaseWithoutSeparators() {
        #expect(NFCRead.hex(Data([0x04, 0xA2, 0x0F])) == "04A20F")
    }
}

extension CodeSpec {
    var kindWTFUID: UUID? { if case .nfcWTFU(let id) = kind { id } else { nil } }
}

struct SingleTapRegistrationTests {
    // Ed's sticker tag (NXP NTAG, 7-byte UID) registered from one tap on 2026-10-06.
    @Test func permanentUIDsRegisterOnFirstTap() {
        #expect(NFCRegistration.decide(first: NFCRead(identifier: "044A732A543F80")) == .register(.nfcUID("044A732A543F80")))
        #expect(NFCRegistration.decide(first: NFCRead(identifier: "E004015012345678")) == .register(.nfcUID("E004015012345678")))  // ISO 15693, 8 bytes
        #expect(NFCRegistration.decide(first: NFCRead(identifier: "8A1B2C3D")) == .register(.nfcUID("8A1B2C3D")))  // 4-byte fixed (non-0x08)
    }

    @Test func randomOrMissingUIDsNeedASecondTap() {
        #expect(NFCRegistration.decide(first: NFCRead(identifier: "08A1B2C3")) == nil)  // ISO 14443 random ID (RID)
        #expect(NFCRegistration.decide(first: NFCRead(identifier: nil)) == nil)
    }

    @Test func existingWTFURecordRegistersOnFirstTap() {
        let id = UUID()
        #expect(NFCRegistration.decide(first: NFCRead(identifier: "08A1B2C3", wtfuID: id)) == .register(.nfcWTFU(id)))
    }
}
