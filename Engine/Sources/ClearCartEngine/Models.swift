import Foundation

/// How much concern an ingredient's category carries. This is a per-ingredient
/// label, *not* an overall product rating; ClearCart never computes a health
/// score for a food, only marks which ingredients are risky and why.
public enum Severity: String, Codable, Comparable, CaseIterable {
    case low
    case moderate
    case high

    private var rank: Int {
        switch self {
        case .low: return 0
        case .moderate: return 1
        case .high: return 2
        }
    }

    public var label: String {
        switch self {
        case .low: return "worth noting"
        case .moderate: return "moderate concern"
        case .high: return "high concern"
        }
    }

    public static func < (lhs: Severity, rhs: Severity) -> Bool {
        lhs.rank < rhs.rank
    }
}

/// One research-backed risk category from the rule book.
public struct RiskCategory: Codable, Identifiable, Equatable {
    public let id: String
    public let display: String
    public let severity: Severity
    public let concern: String
    public let keywords: [String]
    public let reasoning: String
    public let sources: [String]
}

/// One parsed ingredient from a label.
public struct ParsedIngredient: Equatable {
    public let raw: String        // as written on the label (for display)
    public let normalized: String // cleaned form fed to the classifier
}

/// A single risky ingredient the engine flagged.
public struct Flag: Identifiable, Equatable {
    public var id: String { "\(ingredient)|\(category.id)" }
    public let ingredient: String   // the ingredient text as written
    public let category: RiskCategory
    public let confidence: Double   // model probability, 0...1

    public var severity: Severity { category.severity }
}

/// The full result of analysing a label: only flagged ingredients + an
/// explanation. Deliberately contains no overall score or grade.
public struct Analysis: Equatable {
    public let flags: [Flag]
    public let paragraph: String
    public let disclaimer: String
    public let ingredientsScanned: Int

    public var hasRisks: Bool { !flags.isEmpty }

    /// Flags grouped by category, most severe first, for display.
    public var groupedByCategory: [(category: RiskCategory, ingredients: [String])] {
        var order: [String] = []
        var map: [String: (RiskCategory, [String])] = [:]
        for f in flags {
            if map[f.category.id] == nil {
                map[f.category.id] = (f.category, [])
                order.append(f.category.id)
            }
            if !map[f.category.id]!.1.contains(f.ingredient) {
                map[f.category.id]!.1.append(f.ingredient)
            }
        }
        return order
            .compactMap { map[$0] }
            .sorted { $0.0.severity > $1.0.severity }
            .map { (category: $0.0, ingredients: $0.1) }
    }
}
