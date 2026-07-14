"""Train the on-device ingredient-risk classifier and convert it to Core ML.

The model maps an ingredient name (as FNV-hashed char n-gram features) to one of
the risk categories in ``rules_source.json``, or to ``safe``. Learning (rather
than exact string matching) is what makes it robust to OCR noise and naming
variants: "high fructose corn syrup", "HFCS", and a misread "hlgh fructose
com syrup" should all land on ``added_sugar``.

Outputs:
  * IngredientRiskClassifier.mlpackage:  the Core ML model (single MultiArray in,
    class label + probabilities out)
  * labels.json:                         class index order
  * rules.json copied into the Engine and App resource folders
"""

from __future__ import annotations

import json
import os
import random
import shutil

import numpy as np
import torch
import torch.nn as nn

from featurizer import DIM, featurize_batch, normalize

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SAFE = "safe"

# Benign ingredients, including ones we deliberately DON'T flag (seed oils, MSG,
# natural flavor, citric acid) so the model learns they are safe.
BENIGN = [
    "water", "whole grain wheat", "whole wheat flour", "rolled oats", "oats", "brown rice",
    "rice", "corn", "cornstarch", "corn starch", "potato", "potatoes", "tomato", "tomatoes",
    "tomato paste", "onion", "onion powder", "garlic", "garlic powder", "carrot", "celery",
    "milk", "skim milk", "cream", "butter", "egg", "eggs", "yeast", "baking soda",
    "sodium bicarbonate", "baking powder", "citric acid", "ascorbic acid", "vitamin c",
    "soy lecithin", "lecithin", "sunflower oil", "olive oil", "extra virgin olive oil",
    "canola oil", "soybean oil", "vegetable oil", "natural flavor", "natural flavors",
    "spices", "black pepper", "paprika", "cinnamon", "vanilla", "vanilla extract", "cocoa",
    "cocoa butter", "unsweetened chocolate", "peanuts", "almonds", "cashews", "chicken",
    "beef", "pork", "turkey", "tuna", "salmon", "whey", "whey protein", "casein", "gelatin",
    "pectin", "xanthan gum", "guar gum", "carrageenan", "cellulose", "calcium carbonate",
    "reduced iron", "niacin", "folic acid", "riboflavin", "thiamine", "yogurt", "cheese",
    "mozzarella", "cheddar cheese", "mustard", "vinegar", "apple cider vinegar", "lemon juice",
    "lime juice", "malic acid", "monosodium glutamate", "msg", "modified corn starch",
    "sodium citrate", "calcium phosphate", "annatto", "beet juice", "turmeric",
]

CONTEXT_TEMPLATES = ["{}", "{}", "organic {}", "contains {}", "{} added", "{} (added)",
                     "modified {}", "{} concentrate", "less than 2% of {}"]
SAFE_TEMPLATES = ["{}", "{}", "organic {}", "dried {}", "{} powder", "enriched {}", "cultured {}"]

# visually/keyboard-plausible OCR confusions
_SUB = {"o": "0", "0": "o", "l": "1", "1": "l", "i": "l", "s": "5", "e": "c",
        "a": "@", "g": "9", "b": "6", "rn": "m", "m": "rn", "t": "f", "u": "v"}


def ocr_noise(s: str, rng: random.Random, p: float = 0.12) -> str:
    out = []
    i = 0
    while i < len(s):
        # occasional 2-char confusion (rn<->m)
        if s[i:i + 2] in _SUB and rng.random() < p:
            out.append(_SUB[s[i:i + 2]]); i += 2; continue
        ch = s[i]
        r = rng.random()
        if r < p * 0.4 and ch in _SUB:
            out.append(_SUB[ch])
        elif r < p * 0.6:
            pass  # deletion
        elif r < p * 0.8:
            out.append(ch); out.append(ch)  # duplication
        else:
            out.append(ch)
        i += 1
    return "".join(out)


def build_dataset(rules: dict, per_class: int = 320, seed: int = 0):
    rng = random.Random(seed)
    labels = [SAFE] + [c["id"] for c in rules["categories"]]
    kw_by_label = {c["id"]: c["keywords"] for c in rules["categories"]}
    kw_by_label[SAFE] = BENIGN

    texts, ys = [], []
    for li, label in enumerate(labels):
        base = kw_by_label[label]
        templates = SAFE_TEMPLATES if label == SAFE else CONTEXT_TEMPLATES
        made = 0
        # ensure every base keyword appears cleanly at least once
        for kw in base:
            texts.append(kw); ys.append(li); made += 1
        while made < per_class:
            kw = rng.choice(base)
            t = rng.choice(templates).format(kw)
            if rng.random() < 0.6:
                t = ocr_noise(t, rng)
            texts.append(t); ys.append(li); made += 1
    return texts, np.array(ys), labels


class MLP(nn.Module):
    def __init__(self, dim, n_classes, hidden=96):
        super().__init__()
        self.net = nn.Sequential(
            nn.Linear(dim, hidden), nn.ReLU(),
            nn.Dropout(0.1), nn.Linear(hidden, n_classes),
        )

    def forward(self, x):
        return self.net(x)


class Probs(nn.Module):
    """Wrap the trained net so the exported model outputs probabilities."""
    def __init__(self, net):
        super().__init__()
        self.net = net

    def forward(self, x):
        return torch.softmax(self.net(x), dim=-1)


def main():
    with open(os.path.join(HERE, "rules_source.json")) as f:
        rules = json.load(f)

    texts, y, labels = build_dataset(rules)
    print(f"dataset: {len(texts)} samples, {len(labels)} classes")
    X = featurize_batch([normalize(t) for t in texts])

    # split
    rng = np.random.default_rng(0)
    idx = rng.permutation(len(y))
    n_test = int(0.15 * len(y))
    te, tr = idx[:n_test], idx[n_test:]
    Xtr, ytr = torch.tensor(X[tr]), torch.tensor(y[tr])
    Xte, yte = torch.tensor(X[te]), torch.tensor(y[te])

    torch.manual_seed(0)
    net = MLP(DIM, len(labels))
    opt = torch.optim.Adam(net.parameters(), lr=2e-3, weight_decay=1e-4)
    lossf = nn.CrossEntropyLoss()
    for ep in range(220):
        net.train()
        perm = torch.randperm(len(Xtr))
        for i in range(0, len(Xtr), 128):
            b = perm[i:i + 128]
            opt.zero_grad()
            loss = lossf(net(Xtr[b]), ytr[b])
            loss.backward(); opt.step()
    net.eval()
    with torch.no_grad():
        acc = (net(Xte).argmax(1) == yte).float().mean().item()
    print(f"held-out accuracy (incl. OCR noise): {acc:.3f}")

    # sanity predictions
    _report(net, labels, ["high fructose corn syrup", "hlgh fructcse com syrup", "Red 40",
                          "partially hydrogenated soybean oil", "sodium nitrite", "water",
                          "soybean oil", "monosodium glutamate", "aspartame", "sea salt"])

    # ---- convert to Core ML -------------------------------------------------
    import coremltools as ct

    export = Probs(net).eval()
    example = torch.rand(1, DIM)
    traced = torch.jit.trace(export, example)
    mlmodel = ct.convert(
        traced,
        inputs=[ct.TensorType(name="features", shape=(1, DIM))],
        classifier_config=ct.ClassifierConfig(class_labels=labels),
        minimum_deployment_target=ct.target.iOS15,
        convert_to="mlprogram",
    )
    mlmodel.short_description = "ClearCart ingredient-risk classifier (char n-gram FNV features)"
    mlmodel.input_description["features"] = f"L2-normalized {DIM}-dim FNV char-ngram vector"

    out_dir = os.path.join(ROOT, "App", "ClearCart", "Resources")
    os.makedirs(out_dir, exist_ok=True)
    pkg = os.path.join(out_dir, "IngredientRiskClassifier.mlpackage")
    if os.path.exists(pkg):
        shutil.rmtree(pkg)
    mlmodel.save(pkg)
    print(f"saved Core ML model -> {pkg}")

    # ---- verify Core ML parity vs torch ------------------------------------
    _verify_parity(mlmodel, net, labels)

    # ---- distribute resources ----------------------------------------------
    with open(os.path.join(out_dir, "labels.json"), "w") as f:
        json.dump(labels, f, indent=2)
    for dest in [
        os.path.join(ROOT, "Engine", "Sources", "ClearCartEngine", "Resources", "rules.json"),
        os.path.join(out_dir, "rules.json"),
    ]:
        shutil.copy(os.path.join(HERE, "rules_source.json"), dest)
    # engine test bundle also needs labels + a compiled model? tests use keyword fallback.
    print("copied rules.json to Engine + App resources")


def _report(net, labels, samples):
    from featurizer import featurize_batch
    X = torch.tensor(featurize_batch(samples))
    with torch.no_grad():
        p = torch.softmax(net(X), dim=1)
    print("\nsample predictions:")
    for s, row in zip(samples, p):
        k = int(row.argmax())
        print(f"  {s:<34} -> {labels[k]:<18} ({row[k]:.2f})")
    print()


def _verify_parity(mlmodel, net, labels):
    from featurizer import featurize
    tests = ["high fructose corn syrup", "sodium nitrite", "water", "red 40",
             "partially hydrogenated oil", "aspartame", "potassium bromate"]
    mism = 0
    for s in tests:
        f = featurize(s).reshape(1, -1).astype(np.float32)
        torch_label = labels[int(net(torch.tensor(f)).argmax(1))]
        try:
            out = mlmodel.predict({"features": f})
            ml_label = out.get("classLabel") or out.get("target")
        except Exception as e:
            print(f"  (Core ML predict unavailable on this host: {e})")
            return
        if ml_label != torch_label:
            mism += 1
            print(f"  MISMATCH {s!r}: torch={torch_label} coreml={ml_label}")
    print(f"parity check: {len(tests) - mism}/{len(tests)} Core ML predictions match torch")


if __name__ == "__main__":
    main()
