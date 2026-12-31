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
        let compactDisplay = try options.choice("compactDisplay", ["short", "long"]) ?? "short"
        var code: String?
        if style == "currency" {
            guard let given = options.string("currency") else { throw FormatFailure("currency code is required") }
            guard given.utf8.count == 3, given.allSatisfy({ $0.isASCII && $0.isLetter }) else {
                throw FormatFailure("invalid currency code \(given)")
            }
            code = given.uppercased()
        }

        var digits = try digitOptions(options, style: style, currency: code, notation: notation)
        let rounding = try Rounding(options)
        let currencySign = try options.choice("currencySign", ["standard", "accounting"]) ?? "standard"
        var sign = try options.choice("signDisplay", ["auto", "never", "always", "exceptZero", "negative"]) ?? "auto"
        // `negative` is `exceptZero` without the plus: a number that rounds to zero shows no minus.
        if sign == "negative" { sign = number.sign == .minus ? "exceptZero" : "never" }
        let grouping = options.bool("useGrouping") ?? true

        // `Intl` caps decimals at 3, percents at 0 and currencies at their own; `FormatStyle` has other defaults.
        if digits.significant == nil, digits.fraction == nil, notation != "compact" {
            let limits = fractionLimits(style: style, currency: code, notation: notation)
            digits.fraction = limits.min...limits.max
        }

        let long =
            notation == "compact" && compactDisplay == "long"
            ? CompactNames(
                digits: digits,
                rounding: rounding,
                grouping: grouping,
                alwaysGroups: options.bool("useGrouping") == true,
                language: context.language,
                locale: locale
            ) : nil

        switch style {
        case "unit":
            guard let unit = options.string("unit") else { throw FormatFailure("unit is required") }
            let display = try options.choice("unitDisplay", ["short", "narrow", "long"]) ?? "short"
            var format = FloatingPointFormatStyle<Double>(locale: locale)
            format = format.grouping(grouping ? .automatic : .never).sign(strategy: signStrategy(sign))
            // `FormatStyle` has no engineering notation: the number is written as scientific, and then swapped.
            switch notation {
            case "compact": format = format.notation(.compactName)
            case "scientific", "engineering": format = format.notation(.scientific)
            default: break
            }
            format = apply(digits, to: format).rounded(rule: rounding.rule)
            let shown = rounding.adjusted(number)
            // The number that takes the place of the one `format` writes, without its sign.
            var replacement: String?
            if notation == "engineering", number.isFinite {
                replacement = body(
                    number,
                    notation: notation,
                    digits: digits,
                    rounding: rounding,
                    grouping: grouping,
                    locale: locale
                )
            } else if let long, number.isFinite {
                replacement = long.body(number)
            }

            if UnitNames.units.contains(unit) {
                var text = format.format(shown)
                if let replacement {
                    text = replacingFirst(format.sign(strategy: .never).format(shown), in: text, with: replacement)
                }
                return .string(
                    UnitNames.format(
                        text,
                        of: number,
                        unit: unit,
                        display: display,
                        notation: notation,
                        digits: digits,
                        rounding: rounding,
                        language: context.language
                    )
                )
            }
            var text = try Units.format(shown, unit: unit, display: display, locale: locale, number: format)
            if let replacement {
                text = replacingFirst(format.sign(strategy: .never).format(shown), in: text, with: replacement)
            }
            return .string(text)
        case "percent":
            var format = FloatingPointFormatStyle<Double>.Percent(locale: locale)
            format = format.grouping(grouping ? .automatic : .never).sign(strategy: signStrategy(sign))
            if notation != "standard", number.isFinite {
                let body =
                    long?.body(hundredfold(number))
                    ?? body(
                        hundredfold(number),
                        notation: notation,
                        digits: digits,
                        rounding: rounding,
                        grouping: grouping,
                        locale: locale
                    )
                let shell = format.precision(.fractionLength(0))
                var text = replacingNumber(in: number, body: body, locale: locale) { shell.format($0 / 100) }
                // Arabic's percent pattern ends in a direction mark, which `Intl` leaves off a compact number.
                if notation == "compact", text.unicodeScalars.last == "\u{61C}" { text.unicodeScalars.removeLast() }
                return .string(text)
            }
            format = apply(digits, to: format).rounded(rule: rounding.rule)
            return .string(format.format(rounding.adjusted(number)))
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
                .sign(strategy: currencySignStrategy(sign, accounting: currencySign == "accounting"))
            if notation != "standard", number.isFinite {
                // `compactDisplay` reaches an amount only when the currency is written out.
                let body =
                    (display == "name" ? long?.body(number) : nil)
                    ?? body(
                        number,
                        notation: notation,
                        digits: digits,
                        rounding: rounding,
                        grouping: grouping,
                        locale: locale
                    )
                var shell = format.precision(.fractionLength(0))
                // `Intl` writes no accounting parentheses around an abbreviated amount, only around a whole one.
                if notation == "compact", body.contains(where: \.isLetter) {
                    shell = shell.sign(strategy: currencySignStrategy(sign, accounting: false))
                }
                return .string(replacingNumber(in: number, body: body, locale: locale) { shell.format($0) })
            }
            format = apply(digits, to: format).rounded(rule: rounding.rule)
            return .string(format.format(rounding.adjusted(number)))
        default:
            var format = FloatingPointFormatStyle<Double>(locale: locale)
            format = format.grouping(grouping ? .automatic : .never).sign(strategy: signStrategy(sign))
            if let long, number.isFinite, let body = long.body(number) {
                let shell = format.precision(.fractionLength(0))
                return .string(replacingNumber(in: number, body: body, locale: locale) { shell.format($0) })
            }
            switch notation {
            case "compact": format = format.notation(.compactName)
            case "scientific": format = format.notation(.scientific)
            case "engineering" where number.isFinite:
                return .string(
                    exponential(
                        number,
                        step: 3,
                        digits: digits,
                        rounding: rounding,
                        sign: signStrategy(sign),
                        locale: locale
                    )
                )
            default: break
            }
            format = apply(digits, to: format).rounded(rule: rounding.rule)
            return .string(format.format(rounding.adjusted(number)))
        }
    }

    // MARK: notation

    /// The number of a percentage or an amount in scientific, engineering or compact notation, without its sign, which
    /// still decides where `ceil` and `floor` round to.
    private static func body(
        _ value: Double,
        notation: String,
        digits: Digits,
        rounding: Rounding,
        grouping: Bool,
        locale: Locale
    ) -> String {
        if notation == "compact" {
            var format = FloatingPointFormatStyle<Double>(locale: locale).sign(strategy: .never)
            format = format.grouping(grouping ? .automatic : .never).notation(.compactName)
            return apply(digits, to: format).rounded(rule: rounding.rule).format(rounding.adjusted(value))
        }
        let step = notation == "engineering" ? 3 : 1
        return exponential(
            value,
            step: step,
            digits: digits,
            rounding: rounding,
            sign: nil,
            locale: locale
        )
    }

    /// `value * 100`, exactly: a binary multiplication turns `0.07` into `7.000000000000001`, which `ceil` would round
    /// up.
    private static func hundredfold(_ value: Double) -> Double {
        shifted(value, by: 2)
    }

    /// `value * 10^places`, with the decimal point of its digits moved.
    static func shifted(_ value: Double, by places: Int) -> Double {
        let parts = "\(value)".split(separator: "e")
        let exponent = parts.count > 1 ? Int(parts[1]) ?? 0 : 0
        return Double("\(parts[0])e\(exponent + places)") ?? value * pow(10, Double(places))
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
    /// Without a `sign` strategy only the number is written.
    private static func exponential(
        _ value: Double,
        step: Int,
        digits: Digits,
        rounding: Rounding,
        sign: NumberFormatStyleConfiguration.SignDisplayStrategy?,
        locale: Locale
    ) -> String {
        let plain = FloatingPointFormatStyle<Double>(locale: locale)
        let shown = apply(digits, to: plain.sign(strategy: .never)).rounded(rule: rounding.rule)
        func written(_ mantissa: Double) -> String {
            shown.format(rounding.adjusted(value.sign == .minus ? -mantissa : mantissa))
        }

        var exponent = 0
        var mantissa = abs(value)
        if mantissa > 0 {
            exponent = Int(log10(mantissa).rounded(.down))
            exponent -= (exponent % step + step) % step
            mantissa = abs(value) / pow(10, Double(exponent))
            // Rounding can carry into the next power: 999999 to two digits is 1E6.
            if written(mantissa) == written(pow(10, Double(step))) {
                exponent += step
                mantissa = abs(value) / pow(10, Double(exponent))
            }
        }
        // The locale's own way of writing this power of ten, with the mantissa put in the place of its 1.
        let power = mantissa == 0 ? 0 : pow(10, Double(exponent))
        let template = plain.notation(.scientific).precision(.fractionLength(0)).sign(strategy: sign ?? .never)
            .format(value.sign == .minus ? -power : power)
        return replacingFirst(plain.format(mantissa == 0 ? 0 : 1), in: template, with: written(mantissa))
    }

    private static func replacingFirst(_ target: String, in text: String, with replacement: String) -> String {
        guard let range = text.range(of: target, options: .literal) else { return text }
        return text.replacingCharacters(in: range, with: replacement)
    }

    // MARK: rounding

    /// `Intl`'s `roundingMode`. `FormatStyle` sends an exact half away from zero or to even; for the other modes the
    /// number is first moved off the half by the smallest step there is.
    struct Rounding {
        var rule = FloatingPointRoundingRule.toNearestOrAwayFromZero
        /// Where an exact half goes, when `rule` can't say it.
        private var halves: FloatingPointRoundingRule?

        init(_ options: FormatOptions) throws {
            let mode = try options.choice(
                "roundingMode",
                ["ceil", "floor", "expand", "trunc", "halfCeil", "halfFloor", "halfExpand", "halfTrunc", "halfEven"]
            )
            switch mode {
            case "ceil": rule = .up
            case "floor": rule = .down
            case "expand": rule = .awayFromZero
            case "trunc": rule = .towardZero
            case "halfEven": rule = .toNearestOrEven
            case "halfCeil": halves = .up
            case "halfFloor": halves = .down
            case "halfTrunc": halves = .towardZero
            default: break
            }
        }

        func adjusted(_ value: Double) -> Double {
            // Only a number whose last digit is 5 can be exactly halfway: the others are left as they are.
            guard let halves, value.isFinite, value != 0,
                "\(value)".prefix(while: { $0 != "e" }).last(where: { $0 != "0" && $0 != "." }) == "5"
            else { return value }
            switch halves {
            case .up: return value.nextUp
            case .down: return value.nextDown
            default: return value > 0 ? value.nextDown : value.nextUp
            }
        }
    }

    // MARK: digits

    struct Digits {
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

    static func apply(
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

    private static func currencySignStrategy(
        _ display: String,
        accounting: Bool
    ) -> CurrencyFormatStyleConfiguration.SignDisplayStrategy {
        switch display {
        case "never": .never
        case "always": accounting ? .accountingAlways(showZero: true) : .always(showZero: true)
        case "exceptZero": accounting ? .accountingAlways(showZero: false) : .always(showZero: false)
        default: accounting ? .accounting : .automatic
        }
    }
}
