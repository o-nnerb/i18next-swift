// Copyright (c) 2026 Brenno Giovanini de Moura
// SPDX-License-Identifier: MIT

import Foundation
import I18nextICU
import Testing

@testable import I18next

// The expected values are what i18next with i18next-icu answers with Apple's ICU (through JavaScriptCore). Other
// platforms ship another ICU, so this suite only runs on Apple platforms.
#if canImport(Darwin)

/// A scenario from `ICUFixtures`: a call to `t`, and what i18next with the i18next-icu plugin answers.
struct ICUCase: Sendable, CustomTestStringConvertible {
    let id: String
    let language: String
    let resources: [String: JSONValue]
    let defaultVariables: [String: JSONValue]
    let plugin: [String: JSONValue]
    let key: String
    let call: [String: JSONValue]
    let expected: JSONValue

    var message: String {
        guard case .object(let namespaces)? = resources[language],
            case .object(let texts)? = namespaces["translation"], case .string(let text)? = texts[key]
        else { return key }
        return text
    }

    var testDescription: String {
        "\(id) \(message.debugDescription) \(JSONValue.object(call).interpolationStringForReport)"
    }

    static let all: [ICUCase] = {
        guard let records = try? JSONValue(json: ICUFixtures.json), case .array(let items) = records else { return [] }
        return items.compactMap { record in
            guard case .object(let fields) = record, case .string(let id)? = fields["id"],
                case .string(let key)? = fields["key"], case .object(let initial)? = fields["init"],
                case .string(let language)? = initial["lng"], case .object(let resources)? = initial["resources"],
                case .object(let plugin)? = fields["plugin"], case .object(let call)? = fields["options"],
                let expected = fields["expected"]
            else { return nil }
            var defaultVariables: [String: JSONValue] = [:]
            if case .object(let interpolation)? = initial["interpolation"],
                case .object(let variables)? = interpolation["defaultVariables"]
            {
                defaultVariables = variables
            }
            return ICUCase(
                id: id,
                language: language,
                resources: resources,
                defaultVariables: defaultVariables,
                plugin: plugin,
                key: key,
                call: call,
                expected: expected
            )
        }
    }()

    private var messageFormat: ICUMessageFormat {
        var styles = ICUMessageFormat.CustomStyles()
        if case .object(let formats)? = plugin["formats"] {
            func group(_ name: String) -> [String: [String: JSONValue]] {
                guard case .object(let styles)? = formats[name] else { return [:] }
                return styles.compactMapValues { if case .object(let options) = $0 { options } else { nil } }
            }
            styles = .init(number: group("number"), date: group("date"), time: group("time"))
        }
        var handler: ICUMessageFormat.ErrorHandler?
        if plugin["parseErrorHandler"] == .string("describe") {
            handler = { _, message, context in "error:\(context.key):\(message)" }
        }
        return ICUMessageFormat(
            styles: styles,
            escapeVariables: plugin["escapeVariables"] == .bool(true),
            requiresOtherClause: plugin["requiresOtherClause"] != .bool(false),
            errorHandler: handler
        )
    }

    func run() -> JSONValue {
        let i18n = I18next { options in
            options.lng = language
            options.resources = resources.compactMapValues { if case .object(let all) = $0 { all } else { nil } }
            options.messageFormat = messageFormat
            options.interpolation.defaultVariables = defaultVariables
        }
        var options = TranslationOptions()
        var call = inRecordedTimeZone(call)
        if case .object(let replacements)? = call.removeValue(forKey: "replace") {
            call.merge(replacements) { _, new in new }
        }
        options.apply(call)
        return i18n.object(key, options)
    }

    /// The fixtures were recorded in UTC. A style that names no time zone, which a skeleton can't, shows the
    /// machine's local time, so the instant is moved until the local clock reads what the UTC one did.
    private func inRecordedTimeZone(_ call: [String: JSONValue]) -> [String: JSONValue] {
        guard id.hasPrefix("date") || id.hasPrefix("time"), !namesTimeZone, case .number(let milliseconds)? = call["d"]
        else { return call }
        let offset = TimeZone.current.secondsFromGMT(for: Date(timeIntervalSince1970: milliseconds / 1000))
        var moved = call
        moved["d"] = .number(milliseconds - Double(offset) * 1000)
        return moved
    }

    /// Whether the style of a `{d, date, style}` or `{d, time, style}` message has a `timeZone`.
    private var namesTimeZone: Bool {
        let parts = message.dropFirst().dropLast().split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count >= 2, case .object(let formats)? = plugin["formats"],
            case .object(let styles)? = formats[parts[1]],
            case .object(let options)? = styles[parts.count > 2 ? parts[2] : parts[1] == "time" ? "medium" : ""]
        else { return false }
        return options["timeZone"] != nil
    }

    /// Newer ICU releases put a narrow no-break space before `PM`, older ones a plain space. A lone argument that is
    /// a boolean comes out of the plugin as a boolean, which `t` prints the same.
    static func normalized(_ value: JSONValue) -> JSONValue {
        switch value {
        case .string, .bool:
            let text = value.interpolationString
            return .string(String(text.map { $0 == "\u{202F}" || $0 == "\u{00A0}" ? " " : $0 }))
        default:
            return value
        }
    }

    var matches: Bool { Self.normalized(run()) == Self.normalized(expected) }
}

extension JSONValue {
    fileprivate var interpolationStringForReport: String {
        guard case .object(let fields) = self else { return interpolationString }
        return fields.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value.interpolationString.debugDescription)" }
            .joined(separator: " ")
    }
}

/// Where the port answers differently on purpose, or can't do what `Intl` does. A case that is listed and starts
/// matching fails the run, so the rules can't go stale.
private func knownDifference(for scenario: ICUCase) -> String? {
    if case .array = scenario.expected, scenario.key == "k" {
        return "with a boolean argument the plugin hands back a list of pieces; the port prints the text"
    }
    if scenario.message.contains(", date"), scenario.call["d"] == .string("2023-11-14") {
        return "the built-in date formatter also reads ISO 8601 text"
    }
    if scenario.message.contains("::compact-long") {
        return "FloatingPointFormatStyle only has the short compact names"
    }
    if scenario.message.contains("::engineering") {
        return "FloatingPointFormatStyle has no engineering notation"
    }
    return nil
}

@Suite("ICU MessageFormat vs i18next-icu")
struct ICUConformanceTests {
    /// `CONFORMANCE_REPORT=1 swift test --filter ICUConformanceTests/report` prints every divergence.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CONFORMANCE_REPORT"] != nil))
    func report() {
        let different = ICUCase.all.filter { knownDifference(for: $0) == nil && !$0.matches }
        let lines = different.map {
            "DIFF  \($0.testDescription)\n      i18next: \($0.expected.interpolationString.debugDescription)\n"
                + "      port:    \($0.run().interpolationString.debugDescription)"
        }
        print("ICU: \(different.count) of \(ICUCase.all.count)\n" + lines.joined(separator: "\n"))
    }

    /// A listed difference that starts matching must come off the list, or the list rots.
    @Test func knownDifferencesStillDiffer() {
        let stale = ICUCase.all.filter { knownDifference(for: $0) != nil && $0.matches }
        #expect(stale.isEmpty, "no longer different: \(stale.prefix(5).map(\.testDescription))")
    }

    @Test func fixturesAreLoaded() {
        #expect(ICUFixtures.i18nextVersion == "27.2.2")
        #expect(ICUCase.all.count > 1000)
    }

    @Test(arguments: ICUCase.all)
    func matchesI18nextICU(_ scenario: ICUCase) {
        if let reason = knownDifference(for: scenario) {
            withKnownIssue(Comment(rawValue: reason), isIntermittent: true) { #expect(scenario.matches) }
        } else {
            #expect(
                ICUCase.normalized(scenario.run()) == ICUCase.normalized(scenario.expected),
                "\(scenario.testDescription)"
            )
        }
    }
}

#endif
