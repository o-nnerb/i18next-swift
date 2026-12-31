// Copyright (c) 2026 Brenno Giovanini de Moura
// SPDX-License-Identifier: MIT

import I18next

/// The `Intl` options behind `{x, number, …}`, `{x, date, …}` and `{x, time, …}`.
enum Styles {
    typealias Options = [String: JSONValue]

    static let number: [String: Options] = [
        "integer": ["maximumFractionDigits": 0],
        "currency": ["style": "currency"],
        "percent": ["style": "percent"],
    ]

    static let date: [String: Options] = [
        "short": ["month": "numeric", "day": "numeric", "year": "2-digit"],
        "medium": ["month": "short", "day": "numeric", "year": "numeric"],
        "long": ["month": "long", "day": "numeric", "year": "numeric"],
        "full": ["weekday": "long", "month": "long", "day": "numeric", "year": "numeric"],
    ]

    static let time: [String: Options] = [
        "short": ["hour": "numeric", "minute": "numeric"],
        "medium": ["hour": "numeric", "minute": "numeric", "second": "numeric"],
        "long": ["hour": "numeric", "minute": "numeric", "second": "numeric", "timeZoneName": "short"],
        "full": ["hour": "numeric", "minute": "numeric", "second": "numeric", "timeZoneName": "short"],
    ]

    /// A number skeleton (`::currency/EUR .00`) as options of the built-in `number` formatter. A token it has no
    /// equivalent for is an error, and one that `intl-messageformat` doesn't know is ignored, as it does.
    static func numberSkeleton(_ skeleton: String) throws(ICUMessageError) -> (options: Options, scale: Double) {
        var options: Options = [:]
        var scale = 1.0
        for token in skeleton.split(whereSeparator: \.isWhitespace) {
            let parts = token.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false)
            let stem = parts[0]
            let argument = parts.count > 1 ? parts[1] : nil
            func unsupported() -> ICUMessageError { ICUMessageError("unsupported number skeleton token \(token)") }

            switch stem {
            case "currency":
                guard let argument, !argument.isEmpty else { throw unsupported() }
                options["style"] = "currency"
                options["currency"] = .string(String(argument))
            case "scale":
                if let factor = argument.flatMap({ Double($0) }) { scale = factor }
            case "integer-width":
                guard let argument, argument.first == "*" || argument.first == "+",
                    argument.dropFirst().allSatisfy({ $0 == "0" }), argument.count > 1
                else { throw unsupported() }
                options["minimumIntegerDigits"] = .number(Double(argument.count - 1))
            case "percent", "%": options["style"] = "percent"
            case "group-off", ",_": options["useGrouping"] = false
            case "compact-short", "K": options["notation"] = "compact"
            case "scientific", "engineering":
                options["notation"] = .string(String(stem))
                if let added = argument.flatMap({ sign($0) }) { options.merge(added) { _, new in new } }
            case "notation-simple": options["notation"] = "standard"
            case "%x100":
                options["style"] = "percent"
                scale = 100
            case "measure-unit", "unit":
                guard let argument, let dash = argument.firstIndex(of: "-") else { throw unsupported() }
                options["style"] = "unit"
                // `length-meter` is `meter` to `Intl`.
                options["unit"] = .string(String(argument[argument.index(after: dash)...]))
            // As `intl-messageformat` reads them: `short` shows the code of a currency, and `iso-code` its symbol.
            case "unit-width-narrow":
                options["currencyDisplay"] = "narrowSymbol"
                options["unitDisplay"] = "narrow"
            case "unit-width-short":
                options["currencyDisplay"] = "code"
                options["unitDisplay"] = "short"
            case "unit-width-full-name":
                options["currencyDisplay"] = "name"
                options["unitDisplay"] = "long"
            case "unit-width-iso-code": options["currencyDisplay"] = "symbol"
            case "rounding-mode-floor": options["roundingMode"] = "floor"
            case "rounding-mode-ceiling": options["roundingMode"] = "ceil"
            case "rounding-mode-down": options["roundingMode"] = "trunc"
            case "rounding-mode-up": options["roundingMode"] = "expand"
            case "rounding-mode-half-even": options["roundingMode"] = "halfEven"
            case "rounding-mode-half-down": options["roundingMode"] = "halfTrunc"
            case "rounding-mode-half-up": options["roundingMode"] = "halfExpand"
            case "sign-auto", "sign-never", "+_", "sign-always", "+!", "sign-except-zero", "+?", "sign-accounting",
                "()",
                "sign-accounting-always", "()!", "sign-accounting-except-zero", "()?":
                options.merge(sign(stem) ?? [:]) { _, new in new }
            case "precision-integer": options["maximumFractionDigits"] = 0
            case "compact-long", "KK":
                options["notation"] = "compact"
                options["compactDisplay"] = "long"
            default:
                if let concise = concise(stem) {
                    guard let concise else { throw unsupported() }
                    options.merge(concise) { _, new in new }
                } else if stem.hasPrefix("."), stem.count > 1 {
                    // `.00##`: at least two decimals, at most four. `.00*`: at least two.
                    var digits = stem.dropFirst()
                    let open = digits.last == "*"
                    if open { digits = digits.dropLast() }
                    let zeros = digits.prefix { $0 == "0" }.count
                    guard digits.dropFirst(zeros).allSatisfy({ $0 == "#" }), !open || zeros == digits.count else {
                        continue
                    }
                    guard argument == nil else { throw unsupported() }
                    options["minimumFractionDigits"] = .number(Double(zeros))
                    if !open { options["maximumFractionDigits"] = .number(Double(digits.count)) }
                } else if stem.hasPrefix("@") {
                    // `@@#`: two or three significant digits. `@@+`: at least two.
                    let minimum = stem.prefix { $0 == "@" }.count
                    let rest = stem.dropFirst(minimum)
                    guard rest == "+" || rest.allSatisfy({ $0 == "#" }) else { continue }
                    guard argument == nil else { throw unsupported() }
                    options["minimumSignificantDigits"] = .number(Double(minimum))
                    if rest != "+" { options["maximumSignificantDigits"] = .number(Double(minimum + rest.count)) }
                } else if stem.allSatisfy({ $0 == "0" }) {
                    options["minimumIntegerDigits"] = .number(Double(stem.count))
                }
            }
        }
        return (options, scale)
    }

    private static func sign(_ stem: Substring) -> Options? {
        switch stem {
        case "sign-auto": ["signDisplay": "auto"]
        case "sign-always", "+!": ["signDisplay": "always"]
        case "sign-never", "+_": ["signDisplay": "never"]
        case "sign-except-zero", "+?": ["signDisplay": "exceptZero"]
        case "sign-accounting", "()": ["currencySign": "accounting"]
        case "sign-accounting-always", "()!": ["signDisplay": "always", "currencySign": "accounting"]
        case "sign-accounting-except-zero", "()?": ["signDisplay": "exceptZero", "currencySign": "accounting"]
        default: nil
        }
    }

    /// `E0`, `EE+!00`: scientific or engineering notation written short. `nil` for another kind of token, and
    /// `.some(nil)` for one that starts like it and is malformed.
    private static func concise(_ stem: Substring) -> Options?? {
        guard stem.first == "E" else { return nil }
        var rest = stem.dropFirst()
        var options: Options = ["notation": "scientific"]
        if rest.first == "E" {
            options["notation"] = "engineering"
            rest = rest.dropFirst()
        }
        for (mark, display) in [("+!", "always"), ("+?", "exceptZero")] where rest.hasPrefix(mark) {
            options["signDisplay"] = .string(display)
            rest = rest.dropFirst(2)
        }
        guard !rest.isEmpty, rest.allSatisfy({ $0 == "0" }) else { return .some(nil) }
        options["minimumIntegerDigits"] = .number(Double(rest.count))
        return options
    }

    /// A date skeleton (`yMMMd`, `Hm`) as `Intl.DateTimeFormat` options.
    static func dateSkeleton(_ skeleton: String) throws(ICUMessageError) -> Options {
        var options: Options = [:]
        var index = skeleton.startIndex
        while index < skeleton.endIndex {
            let symbol = skeleton[index]
            var length = 0
            while index < skeleton.endIndex, skeleton[index] == symbol {
                length += 1
                index = skeleton.index(after: index)
            }
            let numeric: JSONValue = length == 2 ? "2-digit" : "numeric"
            let name: JSONValue = length == 4 ? "long" : length == 5 ? "narrow" : "short"

            switch symbol {
            case "G": options["era"] = name
            case "y": options["year"] = numeric
            case "M", "L": options["month"] = length < 3 ? numeric : name
            case "E": options["weekday"] = name
            case "d": options["day"] = numeric
            case "h", "H", "K", "k":
                options["hourCycle"] = ["h": "h12", "H": "h23", "K": "h11", "k": "h24"][symbol]
                options["hour"] = numeric
            case "j": options["hour"] = numeric
            case "m": options["minute"] = numeric
            case "s": options["second"] = numeric
            case "z": options["timeZoneName"] = length < 4 ? "short" : "long"
            case "a": break
            default: throw ICUMessageError("unsupported date skeleton field \(symbol)")
            }
        }
        return options
    }
}
