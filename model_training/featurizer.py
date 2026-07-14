"""Text featurizer for ingredient names.

This must stay byte-for-byte identical to the Swift implementation in
`IngredientFeaturizer.swift`, or the on-device CoreML model will see different
features than it was trained on. The recipe is intentionally simple so parity is
easy to guarantee:

  1. normalize: lowercase; every character outside [a-z0-9] becomes a space;
     collapse runs of spaces; strip ends.
  2. pad with a single leading/trailing space and take character n-grams
     (n = 3, 4, 5), so word boundaries become features.
  3. hash each n-gram with 32-bit FNV-1a into D buckets and count.
  4. L2-normalize the count vector.

FNV-1a operates on the UTF-8 bytes of the n-gram; since the normalized string is
pure ASCII, UTF-8 == ASCII and Python/Swift agree.
"""

from __future__ import annotations

import numpy as np

DIM = 1024
NGRAMS = (3, 4, 5)
_ALLOWED = set("abcdefghijklmnopqrstuvwxyz0123456789")

_FNV_OFFSET = 0x811C9DC5
_FNV_PRIME = 0x01000193
_MASK = 0xFFFFFFFF


def normalize(text: str) -> str:
    out = []
    prev_space = False
    for ch in text.lower():
        if ch in _ALLOWED:
            out.append(ch)
            prev_space = False
        else:
            if not prev_space:
                out.append(" ")
                prev_space = True
    return "".join(out).strip()


def fnv1a(s: str) -> int:
    h = _FNV_OFFSET
    for b in s.encode("utf-8"):
        h ^= b
        h = (h * _FNV_PRIME) & _MASK
    return h


def featurize(text: str, dim: int = DIM) -> np.ndarray:
    vec = np.zeros(dim, dtype=np.float32)
    norm = " " + normalize(text) + " "
    for n in NGRAMS:
        if len(norm) < n:
            continue
        for i in range(len(norm) - n + 1):
            gram = norm[i : i + n]
            vec[fnv1a(gram) % dim] += 1.0
    nrm = float(np.linalg.norm(vec))
    if nrm > 0:
        vec /= nrm
    return vec


def featurize_batch(texts, dim: int = DIM) -> np.ndarray:
    return np.stack([featurize(t, dim) for t in texts])
