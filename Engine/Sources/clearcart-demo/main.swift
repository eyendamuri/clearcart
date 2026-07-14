import Foundation
import ClearCartEngine

// A tiny command-line harness that runs the same engine the iOS app uses, so the
// on-device Core ML pipeline can be exercised outside a simulator.
//
//   swift run clearcart-demo <path-to-model.mlpackage> "Ingredients: ..."
//
// If no model path is given it falls back to the keyword classifier. If no label
// is given it uses a built-in example.

let defaultLabel = "Ingredients: Water, Sugar, Enriched Wheat Flour, Palm Oil, "
    + "Partially Hydrogenated Soybean Oil, Sodium Nitrite, High Fructose Corn Syrup, "
    + "Red 40, Soy Lecithin, Salt, Aspartame."

var modelURL: URL?
var labelParts: [String] = []
for arg in CommandLine.arguments.dropFirst() {
    if arg.hasSuffix(".mlpackage") || arg.hasSuffix(".mlmodelc") || arg.hasSuffix(".mlmodel") {
        modelURL = URL(fileURLWithPath: arg)
    } else {
        labelParts.append(arg)
    }
}
let label = labelParts.isEmpty ? defaultLabel : labelParts.joined(separator: " ")

do {
    let ruleBook = try RuleBook.bundled()

    let classifier: IngredientClassifier
    if let modelURL {
        classifier = try CoreMLClassifier(packageURL: modelURL)
        print("• classifier: Core ML on-device model (\(modelURL.lastPathComponent))\n")
    } else {
        classifier = KeywordClassifier(ruleBook: ruleBook)
        print("• classifier: keyword fallback (pass a .mlpackage path to use Core ML)\n")
    }

    let engine = RiskEngine(ruleBook: ruleBook, classifier: classifier)
    let analysis = engine.analyze(label: label)

    print("LABEL:\n\(label)\n")
    print("SCANNED \(analysis.ingredientsScanned) ingredients, flagged \(analysis.flags.count):\n")
    for group in analysis.groupedByCategory {
        let names = group.ingredients.joined(separator: ", ")
        print("  [\(group.category.severity.label.uppercased())] \(names) → \(group.category.display)")
    }
    print("\nEXPLANATION:\n\(analysis.paragraph)\n")
} catch {
    FileHandle.standardError.write(Data("error: \(error)\n".utf8))
    exit(1)
}
