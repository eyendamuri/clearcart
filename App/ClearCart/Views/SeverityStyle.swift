import SwiftUI
import ClearCartEngine

/// UI styling for a risk severity: colour + label. Purely presentational; the
/// engine assigns severities, the app just paints them.
extension Severity {
    var color: Color {
        switch self {
        case .high: return Color(red: 0.83, green: 0.18, blue: 0.18)
        case .moderate: return Color(red: 0.90, green: 0.49, blue: 0.13)
        case .low: return Color(red: 0.72, green: 0.60, blue: 0.10)
        }
    }

    var systemImage: String {
        switch self {
        case .high: return "exclamationmark.triangle.fill"
        case .moderate: return "exclamationmark.circle.fill"
        case .low: return "info.circle.fill"
        }
    }
}
