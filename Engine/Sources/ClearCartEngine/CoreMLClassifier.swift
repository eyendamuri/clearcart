import Foundation

#if canImport(CoreML)
import CoreML

/// The on-device classifier. Featurizes an ingredient name (see
/// `IngredientFeaturizer`) and runs the bundled Core ML model, returning the
/// predicted risk category and its probability.
///
/// The model is a Core ML classifier, so we read its predicted label and
/// probability dictionary generically via the model description, with no dependency
/// on Xcode-generated glue, which lets the same class run in the app and in the
/// Swift-package tests (which compile the `.mlpackage` at runtime).
public final class CoreMLClassifier: IngredientClassifier {
    private let model: MLModel
    private let inputName: String
    private let labelName: String
    private let probsName: String?

    public init(model: MLModel) {
        self.model = model
        let desc = model.modelDescription
        self.inputName = desc.inputDescriptionsByName.keys.first ?? "features"
        self.labelName = desc.predictedFeatureName ?? "classLabel"
        self.probsName = desc.predictedProbabilitiesName
    }

    /// Load an already-compiled `.mlmodelc` (what the app ships).
    public convenience init(compiledModelURL url: URL) throws {
        try self.init(model: MLModel(contentsOf: url))
    }

    /// Compile an `.mlpackage`/`.mlmodel` at runtime, then load it. Handy for
    /// tests and macOS tools that carry the uncompiled model.
    public convenience init(packageURL url: URL) throws {
        let compiled = try MLModel.compileModel(at: url)
        try self.init(model: MLModel(contentsOf: compiled))
    }

    public func classify(_ ingredient: String) -> Classification {
        let feats = IngredientFeaturizer.featurize(ingredient)
        guard let array = try? MLMultiArray(shape: [1, NSNumber(value: feats.count)], dataType: .float32) else {
            return Classification(categoryID: RuleBook.safeCategoryID, confidence: 0)
        }
        let ptr = array.dataPointer.bindMemory(to: Float32.self, capacity: feats.count)
        for i in 0..<feats.count { ptr[i] = feats[i] }

        guard
            let provider = try? MLDictionaryFeatureProvider(
                dictionary: [inputName: MLFeatureValue(multiArray: array)]),
            let out = try? model.prediction(from: provider)
        else {
            return Classification(categoryID: RuleBook.safeCategoryID, confidence: 0)
        }

        let label = out.featureValue(for: labelName)?.stringValue ?? RuleBook.safeCategoryID
        var confidence = 1.0
        if let probsName, let dict = out.featureValue(for: probsName)?.dictionaryValue,
           let p = dict[label as NSString] ?? dict[label as AnyHashable] {
            confidence = p.doubleValue
        }
        return Classification(categoryID: label, confidence: confidence)
    }
}
#endif
