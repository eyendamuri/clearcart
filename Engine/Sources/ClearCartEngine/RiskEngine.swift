import Foundation

/// Ties the pieces together: parse a label → classify each ingredient with the
/// (on-device) model → keep the risky ones above a confidence threshold → build
/// the explanation. Produces only flagged ingredients and a paragraph, no score.
public struct RiskEngine {
    public let ruleBook: RuleBook
    public let classifier: IngredientClassifier
    public var threshold: Double

    public init(ruleBook: RuleBook, classifier: IngredientClassifier, threshold: Double = 0.6) {
        self.ruleBook = ruleBook
        self.classifier = classifier
        self.threshold = threshold
    }

    public func analyze(label rawLabel: String) -> Analysis {
        let ingredients = IngredientParser.parse(rawLabel)
        var flags: [Flag] = []
        var seen = Set<String>()

        for ingredient in ingredients {
            let result = classifier.classify(ingredient.raw)
            guard result.categoryID != RuleBook.safeCategoryID,
                  result.confidence >= threshold,
                  let category = ruleBook.category(id: result.categoryID)
            else { continue }

            let key = "\(ingredient.normalized)|\(category.id)"
            if seen.contains(key) { continue }
            seen.insert(key)
            flags.append(Flag(ingredient: ingredient.raw, category: category, confidence: result.confidence))
        }

        let paragraph = ParagraphBuilder.build(flags: flags, ruleBook: ruleBook,
                                               ingredientsScanned: ingredients.count)
        return Analysis(flags: flags, paragraph: paragraph,
                        disclaimer: ruleBook.disclaimer, ingredientsScanned: ingredients.count)
    }
}
