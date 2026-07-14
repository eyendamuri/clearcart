import Foundation

/// Turns an ingredient name into the fixed-length feature vector the Core ML
/// model expects.
///
/// This is a hand-port of `model_training/featurizer.py` and MUST match it
/// byte-for-byte, or the model will see different features than it was trained
/// on. Both sides: normalize to ASCII [a-z0-9]+single-spaces, pad with spaces,
/// take char n-grams (3,4,5), hash with 32-bit FNV-1a into `dim` buckets, count,
/// then L2-normalize. Because the normalized text is pure ASCII, hashing its
/// UTF-8 bytes gives identical results in Swift and Python.
public enum IngredientFeaturizer {
    public static let dim = 1024
    static let ngrams = [3, 4, 5]

    private static let fnvOffset: UInt32 = 0x811C_9DC5
    private static let fnvPrime: UInt32 = 0x0100_0193

    /// Lowercase; every character outside [a-z0-9] becomes a space; collapse
    /// runs of spaces; trim. Returns ASCII bytes.
    static func normalizedBytes(_ text: String) -> [UInt8] {
        var out: [UInt8] = []
        var prevSpace = true // trim leading spaces by treating start as space
        for scalar in text.lowercased().unicodeScalars {
            let v = scalar.value
            let isLower = v >= 97 && v <= 122      // a-z
            let isDigit = v >= 48 && v <= 57       // 0-9
            if isLower || isDigit {
                out.append(UInt8(v))
                prevSpace = false
            } else if !prevSpace {
                out.append(0x20) // space
                prevSpace = true
            }
        }
        while out.last == 0x20 { out.removeLast() } // trim trailing
        return out
    }

    static func fnv1a(_ bytes: ArraySlice<UInt8>) -> UInt32 {
        var h = fnvOffset
        for b in bytes {
            h ^= UInt32(b)
            h = h &* fnvPrime
        }
        return h
    }

    public static func featurize(_ text: String) -> [Float] {
        var vec = [Float](repeating: 0, count: dim)
        // pad with one leading + trailing space, matching Python's " " + norm + " "
        var padded: [UInt8] = [0x20]
        padded.append(contentsOf: normalizedBytes(text))
        padded.append(0x20)

        for n in ngrams where padded.count >= n {
            for i in 0...(padded.count - n) {
                let gram = padded[i..<(i + n)]
                let bucket = Int(fnv1a(gram) % UInt32(dim))
                vec[bucket] += 1
            }
        }
        var norm: Float = 0
        for v in vec { norm += v * v }
        norm = norm.squareRoot()
        if norm > 0 {
            for i in 0..<dim { vec[i] /= norm }
        }
        return vec
    }
}
