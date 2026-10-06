import SwiftUI
import VisionKit

struct BarcodeScannerView: UIViewControllerRepresentable {
    /// Registration wants one code: ignore reads after the first. The camera keeps running until the view goes away —
    /// stopping a capture session blocks the main thread and stalled the keyboard (FigCaptureSource err -17281).
    var stopsOnFirstScan = false
    var onScan: (_ symbology: String, _ payload: String) -> Void

    static var isAvailable: Bool { DataScannerViewController.isSupported && DataScannerViewController.isAvailable }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode()], qualityLevel: .balanced, recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false, isPinchToZoomEnabled: true, isGuidanceEnabled: false, isHighlightingEnabled: false
        )
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        context.coordinator.onScan = onScan
        if !scanner.isScanning { try? scanner.startScanning() }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        if scanner.isScanning { scanner.stopScanning() }
    }

    func makeCoordinator() -> Coordinator { Coordinator(stopsOnFirstScan: stopsOnFirstScan, onScan: onScan) }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var onScan: (String, String) -> Void
        private let stopsOnFirstScan: Bool
        private var finished = false
        var isFinished: Bool { finished }
        private var last: (payload: String, at: Date)?

        init(stopsOnFirstScan: Bool, onScan: @escaping (String, String) -> Void) {
            self.stopsOnFirstScan = stopsOnFirstScan
            self.onScan = onScan
        }

        func dataScanner(_ scanner: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) {
            for item in items where !finished {
                guard case .barcode(let barcode) = item, let payload = barcode.payloadStringValue else { continue }
                if let last, last.payload == payload, Date.now.timeIntervalSince(last.at) < 2 { continue }
                last = (payload, .now)
                if stopsOnFirstScan { finished = true }
                onScan(barcode.observation.symbology.rawValue, payload)
            }
        }
    }
}
