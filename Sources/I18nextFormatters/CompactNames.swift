// Copyright (c) 2026 Brenno Giovanini de Moura
// SPDX-License-Identifier: MIT

import Foundation
import I18next

extension NumberFormats {
    /// `notation: compact` with `compactDisplay: long` (`1.2 million`). `FormatStyle` only writes the short names, so
    /// these come from CLDR's patterns (`CLDRCompactData`).
    struct CompactNames {
        let digits: Digits
        let rounding: Rounding
        let grouping: Bool
        /// `useGrouping: true` was asked for: a compact number otherwise has no separator below ten thousand.
        let alwaysGroups: Bool
        let language: String?
        let locale: Locale

        /// The number and its name, without the sign. `nil` below a thousand, where long reads as short does.
        func body(_ value: Double) -> String? {
            let magnitude = Self.magnitude(of: abs(value))
            // 999.6 rounds into the thousands.
            guard magnitude >= 2 else { return nil }
            let table =
                FormatOptions.lookup(CLDRCompactData.tables, for: language) ?? CLDRCompactData.tables["en"] ?? ""

            var power = min(magnitude, Self.largestPower)
            var entry = Self.entry(power, in: table)
            var written = rounded(value, divisor: entry.divisor)
            // Rounding can carry into the next name: 999 999 is a million, not a thousand thousands.
            let reached = min(Self.magnitude(of: abs(Double(written) ?? 0)) + entry.divisor, Self.largestPower)
            if reached > power {
                power = reached
                entry = Self.entry(power, in: table)
                written = rounded(value, divisor: entry.divisor)
            }
            guard power >= 3 else { return nil }

            let shown = abs(Double(written) ?? 0)
            var style = FloatingPointFormatStyle<Double>(locale: locale)
            style = style.grouping(grouping && (alwaysGroups || shown >= 10_000) ? .automatic : .never)
            style = style.precision(.fractionLength(Self.decimals(of: written)))
            let number = style.format(shown)
            guard !entry.patterns.isEmpty else { return number }

            let pattern: Substring?
            if value > 0, shown == 1, let one = entry.patterns["=1"] {
                pattern = one
            } else {
                let category = PluralResolver().category(forDecimal: written, lng: language ?? "en")
                pattern = entry.patterns[Substring(category.rawValue)] ?? entry.patterns["other"]
            }
            return pattern.map { $0.replacingOccurrences(of: "{0}", with: number) } ?? number
        }

        /// The digits of `value / 10^divisor`, rounded, as `1234.5`: without sign or separators.
        private func rounded(_ value: Double, divisor: Int) -> String {
            let mantissa = NumberFormats.shifted(value, by: -divisor)
            var style = FloatingPointFormatStyle<Double>(locale: Locale(identifier: "en_US_POSIX"))
            style = style.grouping(.never).sign(strategy: .never)
            if digits.fraction == nil, digits.significant == nil, digits.integerMinimum == nil {
                // `Intl` rounds a compact number to an integer, keeping at least two significant digits.
                style =
                    abs(mantissa) < 10
                    ? style.precision(.significantDigits(1...2)) : style.precision(.fractionLength(0))
            } else {
                style = NumberFormats.apply(digits, to: style)
            }
            return style.rounded(rule: rounding.rule).format(rounding.adjusted(mantissa))
        }

        private static func decimals(of written: String) -> Int {
            written.firstIndex(of: ".").map { written.distance(from: $0, to: written.endIndex) - 1 } ?? 0
        }

        /// The power of ten of the first digit of `value`, which is not negative (0 for zero).
        private static func magnitude(of value: Double) -> Int {
            value > 0 && value.isFinite ? Int(log10(value).rounded(.down)) : 0
        }

        private static let largestPower = 20

        /// The patterns for `10^power`, and the power of ten the number is divided by (0 when it has no name). Above
        /// `10^14` only the languages with one more name have rows of their own: the others go on using `10^14`'s.
        private static func entry(_ power: Int, in table: String) -> (divisor: Int, patterns: [Substring: Substring]) {
            var power = power
            while power > 14, !table.contains("\n\(power)|") { power -= 1 }
            var divisor = 0
            var patterns: [Substring: Substring] = [:]
            let prefix = "\(power)|"
            for line in table.split(separator: "\n") where line.hasPrefix(prefix) {
                let fields = line.split(separator: "|", maxSplits: 3, omittingEmptySubsequences: false)
                guard fields.count == 4, let value = Int(fields[1]) else { continue }
                divisor = value
                patterns[fields[2]] = fields[3]
            }
            return (divisor, patterns)
        }
    }
}
