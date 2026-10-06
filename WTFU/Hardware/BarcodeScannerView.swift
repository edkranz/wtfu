import SwiftUI
import VisionKit

/// One barcode read: what it says, where it was on screen, and (for registration) the frame it was read from.
struct BarcodeHit {
    var symbology: String
    var payload: String
    /// Corners in the scanner view's coordinate space: top-left, top-right, bottom-right, bottom-left.
    var corners: [CGPoint]
    var frozenFrame: UIImage?
}

struct BarcodeScannerView: UIViewControllerRepresentable {
    /// Registration wants one code: capture the frame it was read from and ignore later reads. The camera keeps
    /// running until the view goes away — stopping a capture session blocks the main thread and stalled the keyboard
    /// (FigCaptureSource err -17281).
    var stopsOnFirstScan = false
    /// The camera can't be used (permission denied, in use, restricted).
    var onUnavailable: (() -> Void)?
    var onScan: (BarcodeHit) -> Void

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
        // Only (re)start while still looking — after a read the camera is stopped on purpose and SwiftUI
        // updates (e.g. the frozen frame appearing) must not start it again.
        context.coordinator.onUnavailable = onUnavailable
        if !scanner.isScanning, !context.coordinator.isFinished {
            do { try scanner.startScanning() } catch { DispatchQueue.main.async { onUnavailable?() } }
        }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        coordinator.captureTask?.cancel()  // a late frame from this scanner must not land on its replacement
        if scanner.isScanning { scanner.stopScanning() }
    }

    func makeCoordinator() -> Coordinator { Coordinator(stopsOnFirstScan: stopsOnFirstScan, onScan: onScan) }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var onScan: (BarcodeHit) -> Void
        var onUnavailable: (() -> Void)?
        var captureTask: Task<Void, Never>?
        private let stopsOnFirstScan: Bool
        private var finished = false
        var isFinished: Bool { finished }
        private var last: (payload: String, at: Date)?

        init(stopsOnFirstScan: Bool, onScan: @escaping (BarcodeHit) -> Void) {
            self.stopsOnFirstScan = stopsOnFirstScan
            self.onScan = onScan
        }

        func dataScanner(_ dataScanner: DataScannerViewController, becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable) {
            Diagnostics.log("barcode scanner unavailable: \(error)")
            onUnavailable?()
        }

        private static func thumbnailSize(for image: UIImage?) -> CGSize {
            guard let image, image.size.width > 0 else { return CGSize(width: 1200, height: 1600) }
            let scale = 1200 / max(image.size.width, image.size.height)
            return CGSize(width: image.size.width * min(scale, 1), height: image.size.height * min(scale, 1))
        }

        func dataScanner(_ scanner: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) {
            for item in items where !finished {
                guard case .barcode(let barcode) = item, let payload = barcode.payloadStringValue else { continue }
                if let last, last.payload == payload, Date.now.timeIntervalSince(last.at) < 2 { continue }
                last = (payload, .now)
                let b = barcode.bounds
                var hit = BarcodeHit(symbology: barcode.observation.symbology.rawValue, payload: payload,
                                     corners: [b.topLeft, b.topRight, b.bottomRight, b.bottomLeft])
                guard stopsOnFirstScan else {
                    onScan(hit)
                    continue
                }
                finished = true
                onScan(hit)  // outline and name field straight away; the captured frame follows (it took up to 1.7 s)
                captureTask = Task { @MainActor in
                    let started = ContinuousClock.now
                    let photo = try? await scanner.capturePhoto()
                    // Full-resolution (~12 MP) photos were decoded on the main thread; shrink off it first.
                    hit.frozenFrame = await photo?.byPreparingThumbnail(ofSize: Self.thumbnailSize(for: photo))
                    guard !Task.isCancelled else { return }
                    // Stop the camera once, now, before the keyboard comes up: a running camera plus live
                    // recognition starved typing, and stopping it twice (here and on dismantle) hit Fig err -17281.
                    if scanner.isScanning { scanner.stopScanning() }
                    Diagnostics.log("barcode freeze took \((ContinuousClock.now - started).formatted(.units(allowed: [.milliseconds])))")
                    self.onScan(hit)
                }
            }
        }
    }
}

/// Fine-line corner brackets marking where to aim.
struct ViewfinderOverlay: View {
    var width: CGFloat = 240
    var height: CGFloat = 160

    var body: some View {
        Color.clear
            .frame(width: width, height: height)
            .overlay(alignment: .topLeading) { corner(0) }
            .overlay(alignment: .topTrailing) { corner(90) }
            .overlay(alignment: .bottomTrailing) { corner(180) }
            .overlay(alignment: .bottomLeading) { corner(270) }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func corner(_ degrees: Double) -> some View {
        ViewfinderCorner().stroke(.white, lineWidth: 1.5).frame(width: 28, height: 28).rotationEffect(.degrees(degrees))
    }
}

private struct ViewfinderCorner: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return p
    }
}

/// Outline around a read barcode.
struct BarcodeOutline: Shape {
    let corners: [CGPoint]

    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard let first = corners.first else { return p }
        p.move(to: first)
        corners.dropFirst().forEach { p.addLine(to: $0) }
        p.closeSubpath()
        return p
    }
}
