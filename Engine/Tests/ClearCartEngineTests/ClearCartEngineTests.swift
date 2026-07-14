import XCTest
@testable import ClearCartEngine

final class ClearCartEngineTests: XCTestCase {

    // MARK: rule book

    func testRuleBookLoads() throws {
        let rb = try RuleBook.bundled()
        XCTAssertFalse(rb.categories.isEmpty)
        XCTAssertNotNil(rb.category(id: "added_sugar"))
        XCTAssertNil(rb.category(id: "safe"))         // "safe" is not a risk category
        XCTAssertFalse(rb.disclaimer.isEmpty)
        // scientifically-honest scope: seed oils / MSG are NOT categories
        XCTAssertNil(rb.category(id: "seed_oil"))
        XCTAssertNil(rb.category(id: "msg"))
    }

    // MARK: featurizer parity with the Python trainer (reference values)

    private func hash(_ s: String) -> UInt32 {
        IngredientFeaturizer.fnv1a(Array(s.utf8)[...])
    }

    func testFNVParity() {
        XCTAssertEqual(hash("sug"), 3_612_225_846)
        XCTAssertEqual(hash(" wa"), 3_714_126_587)
        XCTAssertEqual(hash("water"), 1_237_752_336)
    }

    func testNormalizeParity() {
        let n = String(decoding: IngredientFeaturizer.normalizedBytes("High-Fructose Corn Syrup!! (2%)"),
                       as: UTF8.self)
        XCTAssertEqual(n, "high fructose corn syrup 2")
        XCTAssertEqual(String(decoding: IngredientFeaturizer.normalizedBytes("  RED  40  "), as: UTF8.self),
                       "red 40")
    }

    func testFeaturizeSugarMatchesPython() {
        let v = IngredientFeaturizer.featurize("sugar")
        XCTAssertEqual(v.filter { $0 > 0 }.count, 12)
        var argmax = 0
        for i in 1..<v.count where v[i] > v[argmax] { argmax = i }
        XCTAssertEqual(argmax, 245)
        XCTAssertEqual(v[argmax], 0.288675, accuracy: 1e-5)
        let norm = (v.reduce(0) { $0 + $1 * $1 }).squareRoot()
        XCTAssertEqual(norm, 1.0, accuracy: 1e-5)
    }

    // MARK: parser

    func testParserFlattensSubIngredientsAndCleans() {
        let label = "Ingredients: Enriched Flour, Chocolate (Sugar, Cocoa), Salt, "
            + "Less Than 2% Of: Red 40, Soy Lecithin."
        let items = IngredientParser.parse(label).map { $0.normalized }
        XCTAssertTrue(items.contains("sugar"))
        XCTAssertTrue(items.contains("cocoa"))
        XCTAssertTrue(items.contains("red 40"))
        XCTAssertTrue(items.contains("soy lecithin"))
        XCTAssertFalse(items.contains(""))
        // header + "less than 2% of" phrasing removed
        XCTAssertFalse(items.contains { $0.contains("ingredients") })
        XCTAssertFalse(items.contains { $0.contains("less than") })
    }

    // MARK: keyword classifier (reference behaviour)

    func testKeywordClassifier() throws {
        let rb = try RuleBook.bundled()
        let c = KeywordClassifier(ruleBook: rb)
        XCTAssertEqual(c.classify("High Fructose Corn Syrup").categoryID, "added_sugar")
        XCTAssertEqual(c.classify("sodium nitrite").categoryID, "nitrite_nitrate")
        XCTAssertEqual(c.classify("Red 40").categoryID, "artificial_dye")
        // scientifically honest: these are NOT flagged
        XCTAssertEqual(c.classify("soybean oil").categoryID, "safe")
        XCTAssertEqual(c.classify("monosodium glutamate").categoryID, "safe")
        XCTAssertEqual(c.classify("water").categoryID, "safe")
    }

    // MARK: full engine

    func testEngineFlagsRiskyIngredientsAndExplains() throws {
        let rb = try RuleBook.bundled()
        let engine = RiskEngine(ruleBook: rb, classifier: KeywordClassifier(ruleBook: rb))
        let label = "Ingredients: Water, Sugar, Soybean Oil, Sodium Nitrite, Red 40, Salt."
        let analysis = engine.analyze(label: label)

        let flaggedCats = Set(analysis.flags.map { $0.category.id })
        XCTAssertTrue(flaggedCats.contains("added_sugar"))
        XCTAssertTrue(flaggedCats.contains("nitrite_nitrate"))
        XCTAssertTrue(flaggedCats.contains("artificial_dye"))
        // water and soybean oil must NOT be flagged
        XCTAssertFalse(analysis.flags.contains { $0.ingredient.lowercased().contains("water") })
        XCTAssertFalse(analysis.flags.contains { $0.ingredient.lowercased().contains("soybean") })

        // paragraph is grounded in the rule book's reasoning (not invented)
        XCTAssertTrue(analysis.paragraph.contains("World Health Organization")
            || analysis.paragraph.contains("added sugars"))
        XCTAssertTrue(analysis.paragraph.contains("colorectal") || analysis.paragraph.contains("processed meat"))
        XCTAssertFalse(analysis.paragraph.isEmpty)

        // grouping is severity-ordered, high concern first
        let severities = analysis.groupedByCategory.map { $0.category.severity }
        XCTAssertEqual(severities, severities.sorted(by: >))
    }

    func testNoFlagsGivesHonestMessage() throws {
        let rb = try RuleBook.bundled()
        let engine = RiskEngine(ruleBook: rb, classifier: KeywordClassifier(ruleBook: rb))
        let analysis = engine.analyze(label: "Ingredients: Water, Oats, Almonds, Sea… actually just Water, Oats, Almonds.")
        XCTAssertFalse(analysis.hasRisks)
        XCTAssertTrue(analysis.paragraph.contains("didn't flag"))
    }

    func testSeverityOrdering() {
        XCTAssertTrue(Severity.high > Severity.moderate)
        XCTAssertTrue(Severity.moderate > Severity.low)
    }
}
