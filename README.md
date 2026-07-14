# ClearCart

Scan a food's ingredient list; ClearCart flags the ingredients that mainstream
nutrition science associates with health risks and writes a short, research-backed
explanation of **why**, running an on-device Core ML model, with **no health
score or grade**, only the risky ingredients.

```
INGREDIENTS: Water, Enriched Wheat Flour, Sugar, Palm Oil, Partially Hydrogenated
Soybean Oil, High Fructose Corn Syrup, Sodium Nitrite, Salt, Red 40, Aspartame…

  [HIGH]     Sugar, High Fructose Corn Syrup   → Added sugars
  [HIGH]     Partially Hydrogenated Soybean Oil → Artificial trans fat
  [HIGH]     Sodium Nitrite                     → Nitrites / nitrates
  [MODERATE] Palm Oil                           → Palm oil (high saturated fat)
  [MODERATE] Red 40                             → Synthetic color additives
  [MODERATE] Salt                               → Salt / sodium
  [MODERATE] Aspartame                          → Non-sugar sweeteners
  [NOTE]     Enriched Wheat Flour               → Refined grains
  (Water, Soy Lecithin, Natural Flavor, Citric Acid: not flagged)
```

## How it works

```
  photo ──► Vision OCR ──► parse ingredients ──► on-device Core ML classifier
                                                        │  (per ingredient)
                                                        ▼
                                        risk category or "safe"
                                                        │
                                    look up research-backed reasoning in rules.json
                                                        │
                                                        ▼
                             flagged ingredients  +  explanation paragraph
```

1. **OCR**: Apple's Vision framework reads the label from a photo or the live
   camera (`TextRecognizer`, `LiveTextScanner`), fully on-device.
2. **Parse**: `IngredientParser` splits the label into ingredients, flattening
   sub-ingredients in parentheses and stripping "less than 2%…", percentages, etc.
3. **Classify**: each ingredient is featurized into FNV-hashed character n-grams
   and run through the **on-device Core ML model** (`CoreMLClassifier`), which
   maps it to a risk category or `safe`. Because it *learns* from names rather
   than exact-matching, it is robust to OCR noise and variants: "high fructose
   corn syrup", "HFCS", and a misread "hlgh fructcse com syrup" all land on
   `added_sugar`.
4. **Explain**: `ParagraphBuilder` composes a paragraph from the matched
   categories' curated, cited reasonings (`rules.json`). The text is *assembled*,
   never invented, so it cannot hallucinate a health claim.

There is deliberately **no product score**, only the risky ingredients and why.

## Grounded in research, not fads

The rule book (`model_training/rules_source.json`) covers ten categories with
sources: added sugars (WHO), artificial trans fat (WHO/FDA), nitrites/nitrates
(IARC Group 1 processed meat), potassium bromate (IARC 2B; banned in the EU),
synthetic dyes (Southampton study; EU warning; TiO₂ EU ban), non-sugar sweeteners
(WHO 2023; aspartame IARC 2B), BHA/BHT/TBHQ (NTP), palm/saturated fat (AHA),
sodium (WHO), and refined grains.

It **deliberately does not flag** ingredients that lack scientific consensus of
harm: MSG, most seed/vegetable oils, "natural flavors", carrageenan, citric acid.
Flagging those would be fad-driven, not evidence-based. (Verified in tests:
`soybean oil` and `monosodium glutamate` classify as `safe`.)

## Layout

```
ClearCart/
  Engine/                     Swift package: the platform-agnostic engine (tested on macOS)
    Sources/ClearCartEngine/  Models, RuleBook, IngredientFeaturizer, IngredientParser,
                              Classifier (+ KeywordClassifier), CoreMLClassifier,
                              ParagraphBuilder, RiskEngine, Resources/rules.json
    Sources/clearcart-demo/   CLI harness that runs the engine + Core ML model
    Tests/                    9 unit tests incl. cross-language featurizer parity
  App/                        SwiftUI iOS app (Xcode project via xcodegen)
    ClearCart/                ClearCartApp, ContentView, AnalysisView, LiveTextScanner,
                              TextRecognizer, Analyzer, Resources/…​.mlpackage
    project.yml               xcodegen spec
  model_training/             Python: rules_source.json, featurizer.py, train_convert.py
```

The engine is shared: the iOS app links it as a Swift package, so the app and the
tests run the exact same logic.

## Build & run

### Train the model / (re)generate Core ML

```bash
cd model_training
python train_convert.py     # trains the classifier, writes IngredientRiskClassifier.mlpackage,
                            # copies rules.json into the Engine and App resources
```

Requires `torch`, `coremltools`, `numpy`, `scikit-learn`.

### Engine tests + CLI (macOS, no simulator needed)

```bash
cd Engine
swift test
swift run clearcart-demo ../App/ClearCart/Resources/IngredientRiskClassifier.mlpackage
```

### iOS app

```bash
cd App
xcodegen generate                    # writes ClearCart.xcodeproj
open ClearCart.xcodeproj             # then run on a simulator or device
# or headless:
xcodebuild -project ClearCart.xcodeproj -scheme ClearCart \
  -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' build
```

The live camera scanner needs a real device (VisionKit `DataScannerViewController`
isn't available on the simulator); on the simulator use **Photo** or **Sample**.

## The featurizer parity contract

`featurizer.py` (training) and `IngredientFeaturizer.swift` (inference) must
produce identical vectors, or the model sees the wrong features. Both implement
the same recipe (normalize to ASCII, char n-grams (3,4,5), 32-bit FNV-1a into
1024 buckets, L2-normalize) and the Swift tests assert exact parity against
reference values computed in Python (FNV hashes, a normalized string, and the
full `"sugar"` vector).

## Disclaimer

ClearCart is informational, not medical advice, and does not rate the overall
healthiness of a product. Amount, frequency, and overall diet matter more than
any single ingredient.
