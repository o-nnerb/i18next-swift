// Copyright (c) 2026 Brenno Giovanini de Moura
// SPDX-License-Identifier: MIT

import Foundation
import I18next

/// `{{value, datetime}}` and `{{value, relativetime}}`: `Intl.DateTimeFormat` and `Intl.RelativeTimeFormat` options
/// mapped onto `DateFormatter` and `RelativeDateTimeFormatter`.
enum DateFormats {
    // MARK: datetime

    static func datetime(_ value: JSONValue, _ context: I18next.FormatContext) throws -> JSONValue {
        let formatter = try preparedFormatter(context)
        let date = try self.date(from: value, in: formatter.timeZone)
        return .string(formatter.string(from: date))
    }

    /// Setting one up costs some twenty times what formatting with it does, so they are kept. None is changed after
    /// that, and `DateFormatter` can then be used from any thread.
    private static let formatters = Protected<[FormatterRequest: DateFormatter]>([:])

    private static let options = [
        "timeZone", "dateStyle", "timeStyle", "weekday", "era", "year", "month", "day", "dayPeriod", "hour", "minute",
        "second", "fractionalSecondDigits", "timeZoneName", "hourCycle", "hour12",
    ]

    /// Everything a formatter is set up from.
    private struct FormatterRequest: Hashable {
        let language: String?
        /// Stand in where the call names none, and can change while the app runs.
        let deviceLocale: String
        let deviceZone: String
        let values: [JSONValue?]
    }

    private static func preparedFormatter(_ context: I18next.FormatContext) throws -> DateFormatter {
        let request = FormatterRequest(
            language: context.language,
            deviceLocale: context.language?.isEmpty == false ? "" : Locale.current.identifier,
            deviceZone: TimeZone.current.identifier,
            values: options.map { context.options[$0] }
        )
        if let ready = formatters.withLock({ $0[request] }) { return ready }
        let formatter = try makeFormatter(context)
        // Outside Apple platforms part of its state is made on first use, which must not happen on two threads at once.
        _ = formatter.string(from: Date(timeIntervalSince1970: 0))
        formatters.withLock { ready in
            if ready.count >= 100 { ready.removeAll() }
            ready[request] = formatter
        }
        return formatter
    }

    private static func makeFormatter(_ context: I18next.FormatContext) throws -> DateFormatter {
        let options = FormatOptions(values: context.options)

        let formatter = DateFormatter()
        formatter.locale = FormatOptions.locale(for: context.language)
        if let zone = options.string("timeZone") {
            // ECMA-402 treats UTC, GMT, Etc/UTC and Etc/GMT as one zone, "UTC"; Foundation's "UTC" and "GMT" are the
            // Greenwich zone instead, which names itself "GMT" and "Greenwich Mean Time".
            let canonical = ["utc", "gmt", "etc/utc", "etc/gmt"].contains(zone.lowercased()) ? "Etc/UTC" : zone
            let offset = offsetZone(zone)
            guard let timeZone = offset ?? TimeZone(identifier: canonical) ?? TimeZone(abbreviation: zone) else {
                throw FormatFailure("invalid time zone \(zone)")
            }
            formatter.timeZone = timeZone
        }

        let styles = ["full", "long", "medium", "short"]
        let dateStyle = try options.choice("dateStyle", styles)
        let timeStyle = try options.choice("timeStyle", styles)
        let hourCycle = try options.choice("hourCycle", ["h11", "h12", "h23", "h24"])
        // `hour12` wins over `hourCycle`, which then says nothing.
        let hour12 = options.bool("hour12")
        let cycle = hour12 == nil ? hourCycle.flatMap { Self.hourSymbols[$0] } : nil
        let template = try componentTemplate(options, hour12: hour12, cycle: cycle, locale: formatter.locale)

        if dateStyle != nil || timeStyle != nil {
            guard template.isEmpty else {
                throw FormatFailure("dateStyle and timeStyle can't be mixed with components")
            }
            formatter.dateStyle = dateStyle.map(style) ?? .none
            formatter.timeStyle = timeStyle.map(style) ?? .none
            if timeStyle != nil, hour12 != nil || cycle != nil {
                applyHourCycle(to: formatter, hour12: hour12 ?? (cycle == "h" || cycle == "K"), cycle: cycle)
            }
        } else {
            // `Intl` shows the date when no date or time field is asked for, a zone name being no field.
            let fields = [
                "weekday", "year", "month", "day", "dayPeriod", "hour", "minute", "second", "fractionalSecondDigits",
            ]
            let needsDate = !fields.contains { options.string($0) != nil }
            formatter.setLocalizedDateFormatFromTemplate(needsDate ? "yMd" + template : template)
            if options.string("hour") == "2-digit" { formatter.dateFormat = paddingHour(formatter.dateFormat) }
            if let cycle { formatter.dateFormat = replacingHour(in: formatter.dateFormat, with: cycle) }
        }
        return formatter
    }

    /// JavaScript reads a number (or numeric text, or a boolean) as milliseconds since the epoch. Beyond what `Intl`
    /// accepts, text is also read as an ISO 8601 date, since JSON has no date type.
    /// Text that names no zone, a date on its own included, is a time of `zone`: the one it is going to be shown in.
    private static func date(from value: JSONValue, in zone: TimeZone) throws -> Date {
        switch value {
        case .number(let milliseconds): return try date(milliseconds: milliseconds)
        case .bool(let flag): return try date(milliseconds: flag ? 1 : 0)
        case .string(let text):
            if text.allSatisfy(\.isWhitespace) { return try date(milliseconds: 0) }
            if let milliseconds = Double(text) { return try date(milliseconds: milliseconds) }
            let local = Date.ISO8601FormatStyle(timeZone: zone).year().month().day()
            let formats: [Date.ISO8601FormatStyle] = [
                .iso8601, Date.ISO8601FormatStyle(includingFractionalSeconds: true),
                local.time(includingFractionalSeconds: true), local.time(includingFractionalSeconds: false), local,
            ]
            for style in formats { if let date = try? style.parse(text) { return date } }
            throw FormatFailure("not a date: \(text)")
        default: throw FormatFailure("not a date")
        }
    }

    /// `Intl` refuses what a JavaScript `Date` can't hold: a hundred million days to either side of 1970.
    private static func date(milliseconds: Double) throws -> Date {
        guard milliseconds.isFinite, abs(milliseconds) <= 8.64e15 else { throw FormatFailure("date out of range") }
        return Date(timeIntervalSince1970: milliseconds / 1000)
    }

    /// `+03`, `-0330` or `+05:30`, the offsets `Intl` takes as a `timeZone`.
    private static func offsetZone(_ text: String) -> TimeZone? {
        let characters = Array(text.utf8)
        guard let sign = characters.first, sign == UInt8(ascii: "+") || sign == UInt8(ascii: "-") else { return nil }
        var digits = Array(characters.dropFirst())
        if digits.count == 5, digits[2] == UInt8(ascii: ":") { digits.remove(at: 2) }
        guard digits.count == 2 || digits.count == 4, digits.allSatisfy({ (0x30...0x39).contains($0) }) else {
            return nil
        }
        let numbers = digits.map { Int($0 - 0x30) }
        let hours = numbers[0] * 10 + numbers[1]
        let minutes = numbers.count == 4 ? numbers[2] * 10 + numbers[3] : 0
        guard hours < 24, minutes < 60 else { return nil }
        let seconds = hours * 3600 + minutes * 60
        return TimeZone(secondsFromGMT: sign == UInt8(ascii: "-") ? -seconds : seconds)
    }

    private static let hourSymbols: [String: Character] = ["h11": "K", "h12": "h", "h23": "H", "h24": "k"]

    /// Rewrites the hour of a `timeStyle` pattern as `Intl` does. Going between 12 and 24 hours takes the locale's
    /// pattern for the same fields, put where the old one was, so the words around it stay.
    private static func applyHourCycle(to formatter: DateFormatter, hour12: Bool, cycle: Character?) {
        let pattern: String = formatter.dateFormat
        let timeOnly = DateFormatter()
        timeOnly.locale = formatter.locale
        timeOnly.dateStyle = .none
        timeOnly.timeStyle = formatter.timeStyle
        let time: String = timeOnly.dateFormat

        var result = pattern
        let fields = patternFields(time)
        if fields.contains(where: { $0 == "h" || $0 == "K" }) != hour12 {
            let template = String(
                fields.compactMap { field -> Character? in
                    switch field {
                    case "h", "H", "k", "K": hour12 ? "h" : "H"
                    case "a", "b", "B": nil
                    default: field
                    }
                }
            )
            var replacement = DateFormatter.dateFormat(fromTemplate: template, options: 0, locale: formatter.locale)
            // Foundation gives the hour the locale's width, where `Intl` keeps the one the pattern had.
            if fields.filter({ "hHkK".contains($0) }).count == 2 { replacement = replacement.map(paddingHour) }
            if let replacement, let range = pattern.range(of: time, options: .literal) {
                result = pattern.replacingCharacters(in: range, with: replacement)
            }
        }
        if let cycle { result = replacingHour(in: result, with: cycle) }
        formatter.dateFormat = result
    }

    /// The letters of a date pattern that are fields, quoted text left out.
    private static func patternFields(_ pattern: String) -> [Character] {
        var quoted = false
        return pattern.filter { character in
            if character == "'" { quoted.toggle() }
            return !quoted && character.isASCII && character.isLetter
        }.map { $0 }
    }

    private static func replacingHour(in pattern: String, with symbol: Character) -> String {
        var quoted = false
        return String(
            pattern.map { character in
                if character == "'" { quoted.toggle() }
                return !quoted && "hHkK".contains(character) ? symbol : character
            }
        )
    }

    /// Foundation turns `hh` in a template into the locale's own hour width; `Intl` keeps the two digits.
    private static func paddingHour(_ pattern: String) -> String {
        var result = ""
        var quoted = false
        var previous: Character?
        var padded = false
        for (index, character) in zip(pattern.indices, pattern) {
            if character == "'" { quoted.toggle() }
            result.append(character)
            if !quoted, !padded, "hHkK".contains(character) {
                let next = pattern.index(after: index)
                if previous != character, next == pattern.endIndex || pattern[next] != character {
                    result.append(character)
                }
                padded = true
            }
            previous = character
        }
        return result
    }

    private static func style(_ name: String) -> DateFormatter.Style {
        switch name {
        case "full": .full
        case "long": .long
        case "medium": .medium
        default: .short
        }
    }

    /// The ICU skeleton for `weekday`, `year`, `month`, `hour`, … , or "" when none is given.
    private static func componentTemplate(
        _ options: FormatOptions,
        hour12: Bool?,
        cycle: Character?,
        locale: Locale
    ) throws -> String {
        var template = ""

        if let weekday = try options.choice("weekday", ["long", "short", "narrow"]) {
            template += ["long": "EEEE", "short": "EEE", "narrow": "EEEEE"][weekday] ?? ""
        }
        if let era = try options.choice("era", ["long", "short", "narrow"]) {
            template += ["long": "GGGG", "short": "G", "narrow": "GGGGG"][era] ?? ""
        }
        if let year = try options.choice("year", ["numeric", "2-digit"]) {
            template += year == "2-digit" ? "yy" : "y"
        }
        if let month = try options.choice("month", ["numeric", "2-digit", "long", "short", "narrow"]) {
            template +=
                ["numeric": "M", "2-digit": "MM", "long": "MMMM", "short": "MMM", "narrow": "MMMMM"][month] ?? ""
        }
        if let day = try options.choice("day", ["numeric", "2-digit"]) {
            template += day == "2-digit" ? "dd" : "d"
        }

        if let period = try options.choice("dayPeriod", ["narrow", "short", "long"]) {
            template += ["narrow": "BBBBB", "short": "B", "long": "BBBB"][period] ?? ""
        }
        if let hour = try options.choice("hour", ["numeric", "2-digit"]) {
            var symbol = "j"
            if let hour12 {
                symbol = hour12 ? "h" : "H"
            } else if let cycle {
                // The pattern for 12 or 24 hours; the letter itself is put in afterwards.
                symbol = cycle == "h" || cycle == "K" ? "h" : "H"
            } else if options.string("dayPeriod") != nil {
                // `j` would bring AM and PM; only a 12-hour pattern has room for "in the morning".
                let usual = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: locale) ?? ""
                if patternFields(usual).contains(where: { $0 == "h" || $0 == "K" }) { symbol = "h" }
            }
            template += hour == "2-digit" ? symbol + symbol : symbol
        }
        if let minute = try options.choice("minute", ["numeric", "2-digit"]) {
            template += minute == "2-digit" ? "mm" : "m"
        }
        if let second = try options.choice("second", ["numeric", "2-digit"]) {
            template += second == "2-digit" ? "ss" : "s"
        }
        if let fraction = try options.int("fractionalSecondDigits") {
            guard (1...3).contains(fraction) else { throw FormatFailure("fractionalSecondDigits must be 1...3") }
            template += String(repeating: "S", count: fraction)
        }
        if let zone = try options.choice(
            "timeZoneName",
            ["short", "long", "shortOffset", "longOffset", "shortGeneric", "longGeneric"]
        ) {
            template +=
                [
                    "short": "z", "long": "zzzz", "shortOffset": "O", "longOffset": "OOOO", "shortGeneric": "v",
                    "longGeneric": "vvvv",
                ][zone] ?? ""
        }
        return template
    }

    // MARK: relativetime

    private static let relativeUnits = ["second", "minute", "hour", "day", "week", "month", "quarter", "year"]

    /// Phrases come from `CLDRRelativeTimeData` for the locales it covers, which is what `Intl` prints, fractions and
    /// quarters included, and on every platform. For other locales Apple's `RelativeDateTimeFormatter` is used, which
    /// takes whole numbers only and has no quarter; elsewhere the value is left as it is.
    static func relativetime(_ value: JSONValue, _ context: I18next.FormatContext) throws -> JSONValue {
        guard let amount = value.asNumber, amount.isFinite else { throw FormatFailure("not a number") }
        let options = FormatOptions(values: context.options)

        var unitName = options.string("range") ?? "day"
        if unitName.hasSuffix("s") { unitName.removeLast() }
        guard relativeUnits.contains(unitName) else { throw FormatFailure("invalid unit \(unitName)") }

        let numeric = try options.choice("numeric", ["always", "auto"]) ?? "always"
        let width = try options.choice("style", ["long", "short", "narrow"]) ?? "long"

        if let table = FormatOptions.lookup(CLDRRelativeTimeData.tables, for: context.language) {
            return .string(phrase(amount, unit: unitName, numeric: numeric, width: width, table: table, context))
        }
        return try systemRelativeTime(amount, unit: unitName, numeric: numeric, width: width, context)
    }

    private static func phrase(
        _ amount: Double,
        unit: String,
        numeric: String,
        width: String,
        table: String,
        _ context: I18next.FormatContext
    ) -> String {
        let prefix = "\(width)|\(unit)|"
        var phrases: [Substring: Substring] = [:]
        for line in table.split(separator: "\n") where line.hasPrefix(prefix) {
            let fields = line.dropFirst(prefix.count).split(
                separator: "|",
                maxSplits: 1,
                omittingEmptySubsequences: false
            )
            if fields.count == 2 { phrases[fields[0]] = fields[1] }
        }

        if numeric == "auto", amount == amount.rounded(), abs(amount) <= 2, let named = phrases["n:\(Int(amount))"] {
            return String(named)
        }
        let direction = amount < 0 || (amount == 0 && amount.sign == .minus) ? "p" : "f"
        let magnitude = abs(amount)
        let category = PluralResolver().category(for: magnitude, lng: context.language ?? "en").rawValue
        let pattern = phrases["\(direction):\(category)"] ?? phrases["\(direction):other"] ?? ""

        // Numbers are shown to three decimals at most, like `Intl.NumberFormat`.
        let locale = FormatOptions.locale(for: context.language)
        let number = FloatingPointFormatStyle<Double>(locale: locale).precision(.fractionLength(0...3))
            .rounded(rule: .toNearestOrAwayFromZero).format(magnitude)
        return pattern.replacingOccurrences(of: "{0}", with: number)
    }

    #if canImport(Darwin)

    private static let units: [String: Calendar.Component] = [
        "second": .second, "minute": .minute, "hour": .hour, "day": .day, "week": .weekOfMonth, "month": .month,
        "quarter": .quarter, "year": .year,
    ]

    private static func systemRelativeTime(
        _ amount: Double,
        unit unitName: String,
        numeric: String,
        width: String,
        _ context: I18next.FormatContext
    ) throws -> JSONValue {
        guard let unit = units[unitName] else { throw FormatFailure("invalid unit \(unitName)") }

        let formatter = RelativeDateTimeFormatter()
        formatter.locale = FormatOptions.locale(for: context.language)
        formatter.dateTimeStyle = numeric == "auto" ? .named : .numeric
        formatter.unitsStyle =
            switch width {
            case "short": .short
            case "narrow": .abbreviated
            default: .full
            }

        // `RelativeDateTimeFormatter` takes whole numbers, where `Intl` prints "in 2.5 days".
        guard amount == amount.rounded() else { throw FormatFailure("relative times must be whole numbers") }

        // Far past any date, and still safe for `Calendar` to add up.
        guard abs(amount) <= 1e15, let whole = Int(exactly: amount) else {
            throw FormatFailure("relative time out of range")
        }
        var components = DateComponents()
        components.setValue(whole, for: unit)
        let text = formatter.localizedString(from: components)
        guard !text.isEmpty else { throw FormatFailure("\(unitName) is not supported") }  // quarters
        return .string(text)
    }
    #else
    /// swift-corelibs-foundation has no `RelativeDateTimeFormatter`, so for a locale without data the value is left as
    /// it is.
    private static func systemRelativeTime(
        _ amount: Double,
        unit unitName: String,
        numeric: String,
        width: String,
        _ context: I18next.FormatContext
    ) throws -> JSONValue {
        throw FormatFailure("relative times of \(context.language ?? "this locale") need Apple's Foundation")
    }
    #endif
}
