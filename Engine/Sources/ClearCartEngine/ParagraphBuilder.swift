import Foundation

/// Assembles the explanation paragraph from the flagged ingredients and the rule
/// book's reasonings. Every sentence is drawn from a curated, research-backed
/// reasoning (the text is *composed*, never invented), so the explanation can't
/// hallucinate a health claim. There is no score or grade anywhere.
public enum ParagraphBuilder {
    public static func build(flags: [Flag], ruleBook: RuleBook, ingredientsScanned: Int) -> String {
        guard !flags.isEmpty else {
            return "ClearCart didn't flag any ingredients against its research-backed list. "
                + "That doesn't guarantee a food is healthy: portion size, added sugar, salt, "
                + "and your overall diet still matter more than any single ingredient."
        }

        // group ingredients by category, most severe first
        var order: [String] = []
        var byCat: [String: (RiskCategory, [String])] = [:]
        for f in flags {
            if byCat[f.category.id] == nil { byCat[f.category.id] = (f.category, []); order.append(f.category.id) }
            if !byCat[f.category.id]!.1.contains(f.ingredient) { byCat[f.category.id]!.1.append(f.ingredient) }
        }
        let groups = order.compactMap { byCat[$0] }.sorted { $0.0.severity > $1.0.severity }

        let flaggedNames = groups.flatMap { $0.1 }
        let count = flaggedNames.count
        let noun = count == 1 ? "one ingredient" : "\(count) ingredients"

        var sentences: [String] = []
        sentences.append("ClearCart flagged \(noun) worth a closer look: \(joinList(flaggedNames)).")

        for (category, ingredients) in groups {
            let subject = joinList(ingredients.map { capitalizeFirst($0) })
            let verb = ingredients.count == 1 ? "is" : "are"
            sentences.append("\(subject) \(verb) flagged as \(category.display.lowercased()) "
                + "(\(category.severity.label)). \(category.reasoning)")
        }

        sentences.append("These notes reflect general nutrition guidance rather than a rating of "
            + "this specific product: amount, frequency, and your overall diet matter most.")
        return sentences.joined(separator: " ")
    }

    // MARK: - text helpers

    static func joinList(_ items: [String]) -> String {
        switch items.count {
        case 0: return ""
        case 1: return items[0]
        case 2: return "\(items[0]) and \(items[1])"
        default:
            return items.dropLast().joined(separator: ", ") + ", and " + items.last!
        }
    }

    static func capitalizeFirst(_ s: String) -> String {
        guard let first = s.first else { return s }
        return String(first).uppercased() + s.dropFirst()
    }
}
