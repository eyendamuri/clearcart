import SwiftUI
import VisionKit

/// Live camera text scanning (device only). Tap a run of text on the label to
/// capture it; each tap appends to the ingredient text. Falls back gracefully;
/// callers check `DataScannerViewController.isSupported` / `.isAvailable`.
@available(iOS 16.0, *)
struct LiveTextScanner: UIViewControllerRepresentable {
    var onCapture: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.text()],
            qualityLevel: .accurate,
            recognizesMultipleItems: true,
            isHighFrameRateTrackingEnabled: false,
            isPinchToZoomEnabled: true,
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        try? scanner.startScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onCapture: onCapture) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onCapture: (String) -> Void
        init(onCapture: @escaping (String) -> Void) { self.onCapture = onCapture }

        func dataScanner(_ dataScanner: DataScannerViewController, didTapOn item: RecognizedItem) {
            if case let .text(text) = item {
                onCapture(text.transcript)
            }
        }
    }
}
