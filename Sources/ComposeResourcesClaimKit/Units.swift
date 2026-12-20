import Foundation

/// Reads resource values the way Compose 2.32.4 did: memory as a number with an optional binary suffix, CPUs as a
/// plain decimal number.
enum Units {
    /// The suffixes Compose took, each a power of 1024. `mi`, `gi` (Kubernetes) are not among them; `mib`, `gib` are.
    static let suffixes: [String: Double] = {
        var table: [String: Double] = ["": 1, "b": 1]
        for (index, letter) in ["k", "m", "g", "t", "p"].enumerated() {
            let factor = pow(1024, Double(index + 1))
            for suffix in [letter, letter + "b", letter + "ib"] { table[suffix] = factor }
        }
        return table
    }()

    /// Bytes for a memory value (`512m`, `'512 MB'`, `0.5g`, `536870912`), or `nil` when Compose refuses it.
    static func bytes(_ raw: String) -> Int? {
        let text = unquoted(raw).lowercased()
        let number = text.prefix { $0.isNumber || $0 == "." }
        var suffix = text.dropFirst(number.count)
        if suffix.hasPrefix(" ") { suffix = suffix.dropFirst() }
        guard let value = Double(number), let factor = suffixes[String(suffix)] else { return nil }
        return Int(value * factor)
    }

    /// The CPU count for a `cpus` value (`0.5`, `'1.5'`), or `nil` for a percentage, millicores or anything else.
    static func cpus(_ raw: String) -> Double? {
        Double(unquoted(raw))
    }

    static func unquoted(_ raw: String) -> String {
        let text = raw.trimmed
        guard text.count >= 2, let first = text.first, first == text.last, first == "'" || first == "\"" else {
            return text
        }
        return String(text.dropFirst().dropLast())
    }

    /// A YAML scalar written without quotes and made only of digits: a number, not a string.
    static func isBareNumber(_ raw: String) -> Bool {
        let text = raw.trimmed
        return !text.isEmpty && text.allSatisfy(\.isNumber)
    }
}
