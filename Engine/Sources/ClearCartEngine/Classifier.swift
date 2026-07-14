import Foundation

public struct Classification: Equatable {
    public let categoryID: String
    public let confidence: Double
    public init(categoryID: String, confidence: Double) {
        self.categoryID = categoryID
        self.confidence = confidence
    }
}

/// Anything that can map one ingredient name to a risk category. The engine is
/// written against this protocol so the on-device Core ML model and the
/// deterministic keyword fallback are interchangeable (and tests need no model).
public protocol IngredientClassifier {
    func classify(_ ingredient: String) -> Classification
}

/// Deterministic fallback: substring-matches the rule book's keywords. Used when
/// the Core ML model isn't available and as the reference in unit tests. On a tie
/// it prefers the higher-severity category.
public struct KeywordClassifier: IngredientClassifier {
    private struct Entry { let categoryID: String; let keyword: String; let severity: Severity }
    private let entries: [Entry]

    public init(ruleBook: RuleBook) {
        self.entries = ruleBook.categories.flatMap { cat in
            cat.keywords.map { kw in
                let norm = String(decoding: IngredientFeaturizer.normalizedBytes(kw), as: UTF8.self)
                return Entry(categoryID: cat.id, keyword: norm, severity: cat.severity)
            }
        }
    }

    public func classify(_ ingredient: String) -> Classification {
        let norm = String(decoding: IngredientFeaturizer.normalizedBytes(ingredient), as: UTF8.self)
        guard !norm.isEmpty else { return Classification(categoryID: RuleBook.safeCategoryID, confidence: 1) }
        let padded = " \(norm) "

        var best: Entry?
        for e in entries where matches(padded: padded, norm: norm, keyword: e.keyword) {
            if best == nil || e.severity > best!.severity { best = e }
        }
        if let b = best {
            return Classification(categoryID: b.categoryID, confidence: 1)
        }
        return Classification(categoryID: RuleBook.safeCategoryID, confidence: 1)
    }

    private func matches(padded: String, norm: String, keyword kw: String) -> Bool {
        if norm == kw { return true }
        // short keywords (<=3 chars, e.g. "bha", "msg") require a whole-word match
        if kw.count <= 3 { return padded.contains(" \(kw) ") }
        return norm.contains(kw)
    }
}
