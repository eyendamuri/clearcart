import Foundation

/// The research-backed knowledge base: risk categories, their reasonings, and
/// citations. Loaded from `rules.json` (the same file the model was trained
/// against, so category ids always line up).
public struct RuleBook: Equatable {
    public let version: String
    public let disclaimer: String
    public let categories: [RiskCategory]
    private let byID: [String: RiskCategory]

    public static let safeCategoryID = "safe"

    public init(version: String, disclaimer: String, categories: [RiskCategory]) {
        self.version = version
        self.disclaimer = disclaimer
        self.categories = categories
        self.byID = Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })
    }

    public func category(id: String) -> RiskCategory? { byID[id] }

    private struct FileShape: Codable {
        let version: String
        let disclaimer: String
        let categories: [RiskCategory]
    }

    public static func load(from url: URL) throws -> RuleBook {
        let data = try Data(contentsOf: url)
        let shape = try JSONDecoder().decode(FileShape.self, from: data)
        return RuleBook(version: shape.version, disclaimer: shape.disclaimer,
                        categories: shape.categories)
    }

    /// Load the `rules.json` bundled with the engine package.
    public static func bundled() throws -> RuleBook {
        guard let url = Bundle.module.url(forResource: "rules", withExtension: "json") else {
            throw RuleBookError.missingResource
        }
        return try load(from: url)
    }
}

public enum RuleBookError: Error { case missingResource }
