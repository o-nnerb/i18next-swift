// Copyright (c) 2026 Brenno Giovanini de Moura
// SPDX-License-Identifier: MIT

import Foundation
import I18next

extension NumberFormats {
    /// The units Foundation has no `Unit` for, or no translated name, written with CLDR's patterns (`CLDRUnitData`) on every platform.
    enum UnitNames {
        static let units: Set<String> = [
            "day", "week", "month", "year", "percent", "mile-scandinavian", "millisecond", "microsecond", "nanosecond",
        ]

        /// `number`, already written, in the pattern that the plural category of `value` calls for.
        static func format(
            _ number: String,
            of value: Double,
            unit: String,
            display: String,
            notation: String,
            digits: Digits,
            rounding: Rounding,
            language: String?
        ) -> String {
            let table = FormatOptions.lookup(CLDRUnitData.tables, for: language) ?? CLDRUnitData.tables["en"] ?? ""
            let category = category(value, notation: notation, digits: digits, rounding: rounding, language: language)
            var pattern: Substring?
            let prefix = "\(unit)|\(display)|"
            for line in table.split(separator: "\n") where line.hasPrefix(prefix) {
                let fields = line.split(separator: "|", maxSplits: 3, omittingEmptySubsequences: false)
                guard fields.count == 4 else { continue }
                if fields[2] == category.rawValue {
                    pattern = fields[3]
                    break
                }
                if fields[2] == "other" { pattern = fields[3] }
            }
            var text = pattern.map { $0.replacingOccurrences(of: "{0}", with: number) } ?? number
            // Arabic's percent pattern ends in a direction mark, which `Intl` leaves off a compact number.
            if notation == "compact", text.unicodeScalars.last == "\u{61C}" { text.unicodeScalars.removeLast() }
            return text
        }

        /// The category of the number as it is rounded: a compact or scientific one counts in full (`1 thousand days`,
        /// and 1234.5 written as `1.235E3` is 1235).
        private static func category(
            _ value: Double,
            notation: String,
            digits: Digits,
            rounding: Rounding,
            language: String?
        ) -> PluralCategory {
            guard value.isFinite else { return .other }
            var style = FloatingPointFormatStyle<Double>(locale: Locale(identifier: "en_US_POSIX"))
            style = style.grouping(.never).sign(strategy: .never)
            var value = value
            var exponent = 0
            if notation == "scientific" || notation == "engineering", value != 0 {
                let step = notation == "engineering" ? 3 : 1
                exponent = Int(log10(abs(value)).rounded(.down))
                exponent -= (exponent % step + step) % step
                value = NumberFormats.shifted(value, by: -exponent)
            }
            if notation == "compact", digits.fraction == nil, digits.significant == nil {
                style =
                    abs(value) < 10 ? style.precision(.significantDigits(1...2)) : style.precision(.fractionLength(0))
            } else {
                style = NumberFormats.apply(digits, to: style)
            }
            var written = style.rounded(rule: rounding.rule).format(rounding.adjusted(value))
            if exponent != 0, let mantissa = Double(written) {
                let full = NumberFormats.shifted(mantissa, by: exponent)
                let whole = FloatingPointFormatStyle<Double>(locale: Locale(identifier: "en_US_POSIX"))
                written = whole.grouping(.never).precision(.fractionLength(0...20)).format(full)
            }
            return PluralResolver().category(forDecimal: written, lng: language ?? "en")
        }
    }
}
