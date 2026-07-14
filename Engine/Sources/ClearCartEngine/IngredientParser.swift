import Foundation

/// Splits a raw ingredient-label string (often straight from OCR) into
/// individual ingredients. Handles the usual label conventions: a leading
/// "Ingredients:" header, sub-ingredients in parentheses, percentages, and
/// "less than 2% of…" phrasing.
public enum IngredientParser {
    public static func parse(_ label: String) -> [ParsedIngredient] {
        var text = stripHeader(label)
        // flatten bracketed sub-ingredients up to the top level
        for open in ["(", ")", "[", "]", "{", "}"] {
            text = text.replacingOccurrences(of: open, with: ",")
        }

        let separators = CharacterSet(charactersIn: ",;:\n\r•·|*")
        let tokens = text.components(separatedBy: separators)

        var result: [ParsedIngredient] = []
        var seen = Set<String>()
        for token in tokens {
            let raw = clean(token)
            if raw.isEmpty { continue }
            let normBytes = IngredientFeaturizer.normalizedBytes(raw)
            let norm = String(decoding: normBytes, as: UTF8.self)
            if norm.isEmpty || isNoise(norm) { continue }
            if seen.contains(norm) { continue }
            seen.insert(norm)
            result.append(ParsedIngredient(raw: raw, normalized: norm))
        }
        return result
    }

    private static func stripHeader(_ label: String) -> String {
        // remove a leading "ingredients:" (case-insensitive) header if present
        if let range = label.range(of: "ingredients", options: .caseInsensitive) {
            let after = label[range.upperBound...]
            if let colon = after.firstIndex(of: ":") {
                return String(after[after.index(after: colon)...])
            }
        }
        return label
    }

    private static func clean(_ token: String) -> String {
        var t = token
        // drop percentages like "2%", "0.5 %", and "less than 2% of" phrasing
        t = regexReplace(t, pattern: #"\d+(\.\d+)?\s*%"#, with: " ")
        t = regexReplace(t, pattern: #"(?i)\b(less than|not more than|contains|made with|and/or|of the following|each of the following|other|natural and artificial)\b"#, with: " ")
        // strip surrounding punctuation / quotes / periods / dashes
        t = t.trimmingCharacters(in: CharacterSet(charactersIn: " \t\"'.:-–—"))
        // collapse internal whitespace
        t = regexReplace(t, pattern: #"\s+"#, with: " ")
        return t.trimmingCharacters(in: .whitespaces)
    }

    /// A token is noise if, after normalization, it has no letters (pure numbers)
    /// or is a stray connector word.
    private static func isNoise(_ norm: String) -> Bool {
        if norm.rangeOfCharacter(from: .letters) == nil { return true }
        return ["and", "or", "of", "the", "with", "to"].contains(norm)
    }

    private static func regexReplace(_ s: String, pattern: String, with repl: String) -> String {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return s }
        let range = NSRange(s.startIndex..., in: s)
        return re.stringByReplacingMatches(in: s, range: range, withTemplate: repl)
    }
}
