// Copyright (c) 2026 Brenno Giovanini de Moura
// SPDX-License-Identifier: MIT

import Foundation
import I18next

/// `{{value, number}}` and `{{value, currency}}`: `Intl.NumberFormat` options mapped onto `FormatStyle`.
enum NumberFormats {
    static func number(_ value: JSONValue, _ context: I18next.FormatContext) throws -> JSONValue {
        try format(value, context, forceCurrency: false)
    }

    static func currency(_ value: JSONValue, _ context: I18next.FormatContext) throws -> JSONValue {
        try format(value, context, forceCurrency: true)
    }

    private static func format(
        _ value: JSONValue,
        _ context: I18next.FormatContext,
        forceCurrency: Bool
    ) throws -> JSONValue {
        // `Intl.NumberFormat` turns anything that isn't a number into NaN and prints that.
        let number = value.asNumber ?? .nan
        let options = FormatOptions(values: context.options)
        let locale = FormatOptions.locale(for: context.language)

        let style =
            forceCurrency
            ? "currency" : try options.choice("style", ["decimal", "percent", "currency", "unit"]) ?? "decimal"

        let notation =
            try options.choice("notation", ["standard", "scientific", "engineering", "compact"]) ?? "standard"
        var code: String?
        if style == "currency" {
            guard let given = options.string("currency") else { throw FormatFailure("currency code is required") }
            guard given.utf8.count == 3, given.allSatisfy({ $0.isASCII && $0.isLetter }) else {
                throw FormatFailure("invalid currency code \(given)")
            }
            code = given.uppercased()
        }

        var digits = try digitOptions(options, style: style, currency: code, notation: notation)
        let sign = try options.choice("signDisplay", ["auto", "never", "always", "exceptZero", "negative"]) ?? "auto"
        let grouping = options.bool("useGrouping") ?? true

        // `Intl` caps decimals at 3, percents at 0 and currencies at their own; `FormatStyle` has other defaults.
        if digits.significant == nil, digits.fraction == nil, notation != "compact" {
            let limits = fractionLimits(style: style, currency: code, notation: notation)
            digits.fraction = limits.min...limits.max
        }

        switch style {
        case "unit":
            guard let unit = options.string("unit") else { throw FormatFailure("unit is required") }
            let display = try options.choice("unitDisplay", ["short", "narrow", "long"]) ?? "short"
            var format = FloatingPointFormatStyle<Double>(locale: locale)
            format = format.grouping(grouping ? .automatic : .never).sign(strategy: signStrategy(sign))
            format = apply(digits, to: format).rounded(rule: .toNearestOrAwayFromZero)
            return .string(try Units.format(number, unit: unit, display: display, locale: locale, number: format))
        case "percent":
            var format = FloatingPointFormatStyle<Double>.Percent(locale: locale)
            format = format.grouping(grouping ? .automatic : .never).sign(strategy: signStrategy(sign))
            if notation != "standard", number.isFinite {
                let body = body(
                    abs(number) * 100,
                    notation: notation,
                    digits: digits,
                    grouping: grouping,
                    locale: locale
                )
                let shell = format.precision(.fractionLength(0))
                var text = replacingNumber(in: number, body: body, locale: locale) { shell.format($0 / 100) }
                // Arabic's percent pattern ends in a direction mark, which `Intl` leaves off a compact number.
                if notation == "compact", text.unicodeScalars.last == "\u{61C}" { text.unicodeScalars.removeLast() }
                return .string(text)
            }
            format = apply(digits, to: format).rounded(rule: .toNearestOrAwayFromZero)
            return .string(format.format(number))
        case "currency":
            var format = FloatingPointFormatStyle<Double>.Currency(code: code ?? "", locale: locale)
            let display = try options.choice("currencyDisplay", ["symbol", "narrowSymbol", "code", "name"]) ?? "symbol"
            let presentation: CurrencyFormatStyleConfiguration.Presentation =
                switch display {
                case "code": .isoCode
                case "name": .fullName
                case "narrowSymbol": .narrow
                default: .standard
                }
            format = format.presentation(presentation).grouping(grouping ? .automatic : .never)
                .sign(strategy: currencySignStrategy(sign))
            if notation != "standard", number.isFinite {
                let body = body(abs(number), notation: notation, digits: digits, grouping: grouping, locale: locale)
                let shell = format.precision(.fractionLength(0))
                return .string(replacingNumber(in: number, body: body, locale: locale) { shell.format($0) })
            }
            format = apply(digits, to: format).rounded(rule: .toNearestOrAwayFromZero)
            return .string(format.format(number))
        default:
            var format = FloatingPointFormatStyle<Double>(locale: locale)
            format = format.grouping(grouping ? .automatic : .never).sign(strategy: signStrategy(sign))
            switch notation {
            case "compact": format = format.notation(.compactName)
            case "scientific": format = format.notation(.scientific)
            case "engineering" where number.isFinite:
                return .string(
                    exponential(number, step: 3, digits: digits, sign: signStrategy(sign), locale: locale)
                )
            default: break
            }
            format = apply(digits, to: format).rounded(rule: .toNearestOrAwayFromZero)
            return .string(format.format(number))
        }
    }

    // MARK: notation

    /// The number of a percentage or an amount in scientific, engineering or compact notation, without its sign.
    private static func body(
        _ magnitude: Double,
        notation: String,
        digits: Digits,
        grouping: Bool,
        locale: Locale
    ) -> String {
        if notation == "compact" {
            var format = FloatingPointFormatStyle<Double>(locale: locale)
            format = format.grouping(grouping ? .automatic : .never).notation(.compactName)
            return apply(digits, to: format).rounded(rule: .toNearestOrAwayFromZero).format(magnitude)
        }
        let step = notation == "engineering" ? 3 : 1
        return exponential(magnitude, step: step, digits: digits, sign: .automatic, locale: locale)
    }

    /// `FormatStyle` has no scientific or compact percentage or amount (amounts got them in macOS 15), so the number
    /// of an ordinary one is swapped for `body`. 2 stands for any number, 1 for one, as currency names need.
    private static func replacingNumber(
        in value: Double,
        body: String,
        locale: Locale,
        shell: (Double) -> String
    ) -> String {
        let plain = FloatingPointFormatStyle<Double>(locale: locale)
        let placeholder: Double = value == 0 ? 0 : body == plain.format(1) ? 1 : 2
        let text = shell(value.sign == .minus ? -placeholder : placeholder)
        return replacingFirst(plain.format(placeholder), in: text, with: body)
    }

    /// Scientific notation with the exponent a multiple of `step` (3 for engineering, which `FormatStyle` lacks).
    private static func exponential(
        _ value: Double,
        step: Int,
        digits: Digits,
        sign: NumberFormatStyleConfiguration.SignDisplayStrategy,
        locale: Locale
    ) -> String {
        var exponent = 0
        var mantissa = abs(value)
        if mantissa > 0 {
            exponent = Int(log10(mantissa).rounded(.down))
            exponent -= (exponent % step + step) % step
            mantissa = abs(value) / pow(10, Double(exponent))
            // Rounding can carry into the next power: 999999 to two digits is 1E6.
            if rounded(mantissa, digits) >= pow(10, Double(step)) {
                exponent += step
                mantissa = abs(value) / pow(10, Double(exponent))
            }
        }
        // The locale's own way of writing this power of ten, with the mantissa put in the place of its 1.
        let power = mantissa == 0 ? 0 : pow(10, Double(exponent))
        let template = FloatingPointFormatStyle<Double>(locale: locale).notation(.scientific)
            .precision(.fractionLength(0)).sign(strategy: sign)
            .format(value.sign == .minus ? -power : power)
        let plain = FloatingPointFormatStyle<Double>(locale: locale)
        let text = apply(digits, to: plain).rounded(rule: .toNearestOrAwayFromZero).format(mantissa)
        return replacingFirst(plain.format(mantissa == 0 ? 0 : 1), in: template, with: text)
    }

    private static func rounded(_ mantissa: Double, _ digits: Digits) -> Double {
        let places =
            if let significant = digits.significant {
                significant.upperBound - 1 - Int(log10(mantissa).rounded(.down))
            } else {
                digits.fraction?.upperBound ?? 3
            }
        let factor = pow(10, Double(places))
        return (mantissa * factor).rounded(.toNearestOrAwayFromZero) / factor
    }

    private static func replacingFirst(_ target: String, in text: String, with replacement: String) -> String {
        guard let range = text.range(of: target, options: .literal) else { return text }
        return text.replacingCharacters(in: range, with: replacement)
    }

    // MARK: digits

    private struct Digits {
        var integerMinimum: Int?
        var fraction: ClosedRange<Int>?
        var significant: ClosedRange<Int>?
    }

    /// `minimumFractionDigits` and friends, with `Intl`'s defaults and its rule that an unset bound follows the
    /// other (`min` 4 raises the default `max`; `max` 1 lowers the default `min`).
    private static func digitOptions(
        _ options: FormatOptions,
        style: String,
        currency: String?,
        notation: String
    ) throws -> Digits {
        var digits = Digits()
        digits.integerMinimum = try options.int("minimumIntegerDigits")
        if let integer = digits.integerMinimum, !(1...21 ~= integer) {
            throw FormatFailure("invalid integer digits")
        }

        let minimumSignificant = try options.int("minimumSignificantDigits")
        let maximumSignificant = try options.int("maximumSignificantDigits")
        if minimumSignificant != nil || maximumSignificant != nil {
            let low = minimumSignificant ?? 1
            let high = maximumSignificant ?? 21
            guard 1...21 ~= low, low <= high, high <= 21 else { throw FormatFailure("invalid significant digits") }
            digits.significant = low...high
            return digits
        }

        let minimum = try options.int("minimumFractionDigits")
        let maximum = try options.int("maximumFractionDigits")
        guard minimum != nil || maximum != nil else { return digits }

        let defaults = fractionLimits(style: style, currency: currency, notation: notation)
        let low = minimum ?? min(defaults.min, maximum ?? defaults.min)
        let high = maximum ?? max(defaults.max, low)
        guard (0...100) ~= low, (0...100) ~= high, low <= high else { throw FormatFailure("invalid fraction digits") }
        digits.fraction = low...high
        return digits
    }

    /// The decimals `Intl` shows when none are asked for.
    private static func fractionLimits(style: String, currency: String?, notation: String) -> (min: Int, max: Int) {
        switch style {
        case "percent": return (0, 0)
        case "currency" where notation == "standard":
            return (currencyDigits(currency), currencyDigits(currency))
        default: return (0, 3)
        }
    }

    /// ISO 4217's decimals, as `Intl` has them. Foundation's default is what cash is rounded to, which for the forint
    /// or the Colombian peso is none.
    private static func currencyDigits(_ code: String?) -> Int {
        guard let code else { return 2 }
        let none: Set<String> = [
            "BIF", "BYR", "CLP", "DJF", "GNF", "ISK", "JPY", "KMF", "KRW", "PYG", "RWF", "UGX", "UYI", "VND", "VUV",
            "XAF", "XOF", "XPF",
        ]
        let three: Set<String> = ["BHD", "IQD", "JOD", "KWD", "LYD", "OMR", "TND"]
        if none.contains(code) { return 0 }
        if code == "CLF" { return 4 }
        return three.contains(code) ? 3 : 2
    }

    private static func apply(
        _ digits: Digits,
        to format: FloatingPointFormatStyle<Double>
    ) -> FloatingPointFormatStyle<Double> {
        if let significant = digits.significant { return format.precision(.significantDigits(significant)) }
        if let integer = digits.integerMinimum, let fraction = digits.fraction {
            return format.precision(
                .integerAndFractionLength(integerLimits: integer...Int.max, fractionLimits: fraction)
            )
        }
        if let integer = digits.integerMinimum { return format.precision(.integerLength(integer...)) }
        if let fraction = digits.fraction { return format.precision(.fractionLength(fraction)) }
        return format
    }

    private static func apply(
        _ digits: Digits,
        to format: FloatingPointFormatStyle<Double>.Percent
    ) -> FloatingPointFormatStyle<Double>.Percent {
        if let significant = digits.significant { return format.precision(.significantDigits(significant)) }
        if let integer = digits.integerMinimum, let fraction = digits.fraction {
            return format.precision(
                .integerAndFractionLength(integerLimits: integer...Int.max, fractionLimits: fraction)
            )
        }
        if let integer = digits.integerMinimum { return format.precision(.integerLength(integer...)) }
        if let fraction = digits.fraction { return format.precision(.fractionLength(fraction)) }
        return format
    }

    private static func apply(
        _ digits: Digits,
        to format: FloatingPointFormatStyle<Double>.Currency
    ) -> FloatingPointFormatStyle<Double>.Currency {
        if let significant = digits.significant { return format.precision(.significantDigits(significant)) }
        if let integer = digits.integerMinimum, let fraction = digits.fraction {
            return format.precision(
                .integerAndFractionLength(integerLimits: integer...Int.max, fractionLimits: fraction)
            )
        }
        if let integer = digits.integerMinimum { return format.precision(.integerLength(integer...)) }
        if let fraction = digits.fraction { return format.precision(.fractionLength(fraction)) }
        return format
    }

    // MARK: sign

    private static func signStrategy(_ display: String) -> NumberFormatStyleConfiguration.SignDisplayStrategy {
        switch display {
        case "never": .never
        case "always": .always(includingZero: true)
        case "exceptZero": .always(includingZero: false)
        default: .automatic
        }
    }

    private static func currencySignStrategy(_ display: String) -> CurrencyFormatStyleConfiguration.SignDisplayStrategy
    {
        switch display {
        case "never": .never
        case "always": .always(showZero: true)
        case "exceptZero": .always(showZero: false)
        default: .automatic
        }
    }
}
