import Foundation
import ClearCartEngine

/// App-level state. Builds the engine once, preferring the on-device Core ML
/// classifier and falling back to the keyword classifier if the model can't load,
/// and runs analyses on the main actor.
@MainActor
final class Analyzer: ObservableObject {
    @Published var inputText: String = ""
    @Published var analysis: Analysis?
    @Published var isBusy = false
    @Published var usingCoreML = false
    @Published var initError: String?

    private var engine: RiskEngine?

    static let sampleLabel =
        "INGREDIENTS: Water, Enriched Wheat Flour, Sugar, Palm Oil, "
        + "Partially Hydrogenated Soybean Oil, High Fructose Corn Syrup, Sodium Nitrite, "
        + "Salt, Red 40, Soy Lecithin, Natural Flavor, Aspartame, Citric Acid."

    init() {
        do {
            let ruleBook = try RuleBook.bundled()
            let classifier = Self.makeClassifier(ruleBook: ruleBook)
            self.usingCoreML = classifier is CoreMLClassifier
            self.engine = RiskEngine(ruleBook: ruleBook, classifier: classifier)
        } catch {
            self.initError = "Couldn't load the rule book: \(error.localizedDescription)"
        }
    }

    private static func makeClassifier(ruleBook: RuleBook) -> IngredientClassifier {
        // Xcode compiles the bundled .mlpackage into "IngredientRiskClassifier.mlmodelc".
        if let url = Bundle.main.url(forResource: "IngredientRiskClassifier", withExtension: "mlmodelc"),
           let model = try? CoreMLClassifier(compiledModelURL: url) {
            return model
        }
        return KeywordClassifier(ruleBook: ruleBook)
    }

    func analyze(_ text: String) {
        inputText = text
        guard let engine else { return }
        isBusy = true
        analysis = engine.analyze(label: text)
        isBusy = false
    }

    func analyzeCurrent() { analyze(inputText) }

    func loadSample() {
        inputText = Self.sampleLabel
        analyze(Self.sampleLabel)
    }

    func clear() {
        inputText = ""
        analysis = nil
    }
}
