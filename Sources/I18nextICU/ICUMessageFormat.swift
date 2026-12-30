// Copyright (c) 2026 Brenno Giovanini de Moura
// SPDX-License-Identifier: MIT

import I18next
import I18nextFormatters

/// ICU MessageFormat in place of i18next's interpolation, as the `i18next-icu` plugin does:
///
/// ```swift
/// var options = I18next.Options()
/// options.messageFormat = ICUMessageFormat()
/// options.resources = ["en": ["translation": ["files": "{count, plural, =0 {No files} one {# file} other {# files}}"]]]
/// ```
///
/// Arguments are `{name}`, `{name, number}`, `{name, date}`, `{name, time}`, `{name, plural, …}`,
/// `{name, selectordinal, …}` and `{name, select, …}`. They read the call's variables, `count` and `context`.
///
/// Values are inserted as they are: `interpolation.escapeValue` doesn't apply. See ``init(styles:escapeVariables:requiresOtherClause:errorHandler:)``.
public struct ICUMessageFormat: MessageFormat {
    /// Named styles for `{x, number, name}`, `{x, date, name}` and `{x, time, name}`, as `Intl` options. One named
    /// after a built-in style (`integer`, `percent`, `currency`, `short`, `medium`, `long`, `full`) adds to its
    /// options.
    public struct CustomStyles: Sendable {
        public var number: [String: [String: JSONValue]]
        public var date: [String: [String: JSONValue]]
        public var time: [String: [String: JSONValue]]

        public init(
            number: [String: [String: JSONValue]] = [:],
            date: [String: [String: JSONValue]] = [:],
            time: [String: [String: JSONValue]] = [:]
        ) {
            self.number = number
            self.date = date
            self.time = time
        }
    }

    /// The text to show for a message that could not be parsed or formatted.
    public typealias ErrorHandler = @Sendable (ICUMessageError, String, I18next.MessageContext) -> String

    private let styles: CustomStyles
    private let escapeVariables: Bool
    private let requiresOtherClause: Bool
    private let errorHandler: ErrorHandler?
    private let cache = Cache()

    /// - Parameters:
    ///   - styles: Named number, date and time styles.
    ///   - escapeVariables: HTML-escapes the string variables before formatting. Off, as in `i18next-icu`.
    ///   - requiresOtherClause: Whether `plural` and `select` must have an `other` case.
    ///   - errorHandler: What to show for a broken message or a missing variable. Without one, the message as written.
    public init(
        styles: CustomStyles = CustomStyles(),
        escapeVariables: Bool = false,
        requiresOtherClause: Bool = true,
        errorHandler: ErrorHandler? = nil
    ) {
        self.styles = styles
        self.escapeVariables = escapeVariables
        self.requiresOtherClause = requiresOtherClause
        self.errorHandler = errorHandler
    }

    public func format(_ message: String, _ context: I18next.MessageContext) -> String {
        do {
            let nodes = try cache.nodes(for: message, requiresOtherClause: requiresOtherClause).get()
            var values = context.values
            if escapeVariables {
                values = values.mapValues { value in
                    if case .string(let text) = value { return .string(Self.escaped(text)) }
                    return value
                }
            }
            var output = ""
            try render(nodes, values: values, language: context.language, pound: nil, into: &output)
            return output
        } catch {
            return errorHandler?(error, message, context) ?? message
        }
    }

    // MARK: formatting

    private func render(
        _ nodes: [MessageNode],
        values: [String: JSONValue],
        language: String?,
        pound: Double?,
        into output: inout String
    ) throws(ICUMessageError) {
        func value(_ name: String) throws(ICUMessageError) -> JSONValue {
            guard let value = values[name] else { throw ICUMessageError("no value for \(name)") }
            return value
        }

        for node in nodes {
            switch node {
            case .literal(let text):
                output += text
            case .argument(let name):
                switch try value(name) {
                case .null, .bool(false): break
                case let other: output += other.interpolationString
                }
            case .formatted(let name, let kind, let style):
                output += try formatted(value(name), kind: kind, style: style, language: language)
            case .pound:
                output += try formattedNumber(.number(pound ?? .nan), options: [:], language: language)
            case .select(let name, let cases):
                let selected = try value(name)
                let key = selected == .null ? "null" : selected.interpolationString
                guard let arm = cases[key] ?? cases["other"] else {
                    throw ICUMessageError("\(name): no case for \(key)")
                }
                try render(arm, values: values, language: language, pound: nil, into: &output)
            case .plural(let name, let ordinal, let offset, let cases):
                let given = try value(name)
                let number = Self.number(given) - offset
                var arm = cases["=" + given.interpolationString]
                if arm == nil {
                    // `Intl.PluralRules` looks at three decimals.
                    var category = PluralCategory.other
                    if number.isFinite {
                        category = PluralResolver().category(
                            for: (number * 1000).rounded() / 1000,
                            lng: language ?? "en",
                            ordinal: ordinal
                        )
                    }
                    arm = cases[category.rawValue] ?? cases["other"]
                }
                guard let arm else { throw ICUMessageError("\(name): no case for \(given.interpolationString)") }
                try render(arm, values: values, language: language, pound: number, into: &output)
            }
        }
    }

    private func formatted(
        _ value: JSONValue,
        kind: ArgumentKind,
        style: ArgumentStyle?,
        language: String?
    ) throws(ICUMessageError) -> String {
        switch kind {
        case .number:
            var options: Styles.Options = [:]
            var scale = 1.0
            switch style {
            case .named(let name): options = Self.style(name, custom: styles.number, builtIn: Styles.number)
            case .skeleton(let skeleton): (options, scale) = try Styles.numberSkeleton(skeleton)
            case nil: break
            }
            let number: JSONValue = scale == 1 ? value : .number(Self.number(value) * scale)
            return try formattedNumber(number, options: options, language: language)
        case .date, .time:
            let custom = kind == .date ? styles.date : styles.time
            let builtIn = kind == .date ? Styles.date : Styles.time
            var options: Styles.Options = [:]
            switch style {
            case .named(let name): options = Self.style(name, custom: custom, builtIn: builtIn)
            case .skeleton(let skeleton): options = try Styles.dateSkeleton(skeleton)
            case nil where kind == .time: options = Self.style("medium", custom: custom, builtIn: builtIn)
            case nil: break
            }
            return try call("datetime", value == .null ? 0 : value, options: options, language: language)
        }
    }

    /// A custom style with the name of a built-in one adds to its options, as in `intl-messageformat`.
    private static func style(
        _ name: String,
        custom: [String: Styles.Options],
        builtIn: [String: Styles.Options]
    ) -> Styles.Options {
        (builtIn[name] ?? [:]).merging(custom[name] ?? [:]) { _, new in new }
    }

    private func formattedNumber(
        _ value: JSONValue,
        options: Styles.Options,
        language: String?
    ) throws(ICUMessageError) -> String {
        // `Intl.NumberFormat` reads `null` as zero.
        try call("number", value == .null ? 0 : value, options: options, language: language)
    }

    private func call(
        _ name: String,
        _ value: JSONValue,
        options: Styles.Options,
        language: String?
    ) throws(ICUMessageError) -> String {
        do {
            let format = BuiltInFormats.all[name]!
            return try format(value, I18next.FormatContext(language: language, options: options)).interpolationString
        } catch {
            throw ICUMessageError("\(name): \(error)")
        }
    }

    /// JavaScript's `Number(value)`.
    private static func number(_ value: JSONValue) -> Double {
        switch value {
        case .null: return 0
        case .bool(let flag): return flag ? 1 : 0
        case .number(let number): return number
        case .string(let text):
            let trimmed = String(text.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
            return trimmed.isEmpty ? 0 : Double(trimmed) ?? .nan
        default: return .nan
        }
    }

    private static func escaped(_ text: String) -> String {
        var escaped = ""
        for character in text {
            switch character {
            case "&": escaped += "&amp;"
            case "<": escaped += "&lt;"
            case ">": escaped += "&gt;"
            case "\"": escaped += "&quot;"
            case "'": escaped += "&#39;"
            default: escaped.append(character)
            }
        }
        return escaped
    }

    // MARK: parsed messages

    /// A message is parsed once. Cleared when it grows past the limit, so that generated texts can't pile up.
    private final class Cache: Sendable {
        private let parsed = Protected<[String: Result<[MessageNode], ICUMessageError>]>([:])

        func nodes(for message: String, requiresOtherClause: Bool) -> Result<[MessageNode], ICUMessageError> {
            if let known = parsed.withLock({ $0[message] }) { return known }
            let result = Result { () throws(ICUMessageError) in
                try MessageParser.parse(message, requiresOtherClause: requiresOtherClause)
            }
            parsed.withLock {
                if $0.count >= 1000 { $0.removeAll() }
                $0[message] = result
            }
            return result
        }
    }
}
