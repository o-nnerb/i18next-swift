// Copyright (c) 2026 Brenno Giovanini de Moura
// SPDX-License-Identifier: MIT

import I18next
import Testing

@testable import I18nextFormatters

#if canImport(FoundationEssentials)
import FoundationEssentials
#else
import Foundation
#endif

private func makeI18n(
    lng: String = "en-US",
    _ templates: [String: String]
) -> I18next {
    I18next { options in
        options.lng = lng
        let bundle: [String: JSONValue] = templates.mapValues { JSONValue.string($0) }
        options.resources = [lng: ["translation": .object(bundle)]]
        options.formats = BuiltInFormats.all
    }
}

@Suite("Built-in formatters")
struct BuiltInFormatsTests {
    @Test func numbersFollowTheLanguageAndOptions() {
        let en = makeI18n([
            "n": "{{v, number}}", "d": "{{v, number(minimumFractionDigits: 2)}}", "p": "{{v, number(style: percent)}}",
        ])
        #expect(en.t("n", .init(variables: ["v": 1234567.891])) == "1,234,567.891")
        #expect(en.t("d", .init(variables: ["v": 5])) == "5.00")
        #expect(en.t("p", .init(variables: ["v": 0.256])) == "26%")

        let de = makeI18n(lng: "de-DE", ["n": "{{v, number}}"])
        #expect(de.t("n", .init(variables: ["v": 1234567.891])) == "1.234.567,891")
    }

    @Test func roundingIsHalfAwayFromZeroLikeIntl() {
        let i18n = makeI18n(["n": "{{v, number(maximumFractionDigits: 0)}}"])
        #expect(i18n.t("n", .init(variables: ["v": 2.5])) == "3")
        #expect(i18n.t("n", .init(variables: ["v": -2.5])) == "-3")
        #expect(i18n.t("n", .init(variables: ["v": 3.5])) == "4")
    }

    @Test func currencyTakesItsCodeFromTheTemplateTheCallOrFormatParams() {
        let i18n = makeI18n([
            "t": "{{v, currency(EUR)}}", "c": "{{v, currency}}", "f": "{{amount, currency}}",
        ])
        #expect(i18n.t("t", .init(variables: ["v": 1234.5])) == "€1,234.50")
        #expect(i18n.t("c", .init(variables: ["v": 1234.5, "currency": "USD"])) == "$1,234.50")
        let params: JSONValue = ["amount": ["currency": "EUR", "locale": "de-DE"]]
        #expect(i18n.t("f", .init(variables: ["amount": 1234.5, "formatParams": params])) == "1.234,50\u{00A0}€")
    }

    @Test func datesUseTheTimeZoneGiven() {
        let i18n = makeI18n(["d": "{{when, datetime(dateStyle: long; timeZone: UTC)}}"])
        #expect(i18n.t("d", .init(variables: ["when": 1_700_000_000_000])) == "November 14, 2023")
        #expect(i18n.t("d", .init(variables: ["when": "2023-11-14T22:13:20Z"])) == "November 14, 2023")  // ISO text
    }

    @Test(arguments: ["Asia/Tokyo", "America/Los_Angeles", "Pacific/Kiritimati", "UTC"])
    func aDateWithoutAZoneIsReadInTheZoneItIsShownIn(zone: String) {
        let i18n = makeI18n([
            "d": "{{v, datetime(timeZone: \(zone))}}",
            "t": "{{v, datetime(hour: numeric; minute: numeric; timeZone: \(zone))}}",
        ])
        #expect(i18n.t("d", .init(variables: ["v": "2023-11-14"])) == "11/14/2023")
        let time = i18n.t("t", .init(variables: ["v": "2023-11-14T23:30:00"]))
        #expect(time.replacingOccurrences(of: "\u{202F}", with: " ") == "11:30 PM")
    }

    @Test func oneFormatterServesManyThreads() async {
        let i18n = makeI18n(["d": "{{v, datetime(dateStyle: long; timeStyle: medium; timeZone: UTC)}}"])
        let expected = i18n.t("d", .init(variables: ["v": 0]))
        await withTaskGroup(of: String.self) { group in
            for _ in 0..<500 { group.addTask { i18n.t("d", .init(variables: ["v": 0])) } }
            for await text in group { #expect(text == expected) }
        }
    }

    @Test func largeAmountsKeepTheCurrencysDecimals() {
        let i18n = makeI18n(["v": "{{v, currency(HUF)}}", "bad": "{{v, currency(EURO)}}"])
        let text = i18n.t("v", .init(variables: ["v": 1234.5]))
        #expect(text.replacingOccurrences(of: "\u{00A0}", with: " ") == "HUF 1,234.50")
        #expect(i18n.t("bad", .init(variables: ["v": 1])) == "1")
    }

    @Test func twoDigitHoursStayPadded() {
        let i18n = makeI18n(["t": "{{when, datetime(hour: 2-digit; minute: 2-digit; timeZone: UTC)}}"])
        let text = i18n.t("t", .init(variables: ["when": 32_730_000]))  // 09:05:30 UTC
        #expect(text.hasPrefix("09:05"))
    }

    @Test func blankTextIsZeroAsInIntl() {
        let i18n = makeI18n(["n": "{{v, number}}", "d": "{{v, datetime(timeZone: UTC)}}"])
        #expect(i18n.t("n", .init(variables: ["v": ""])) == "0")
        #expect(i18n.t("d", .init(variables: ["v": " "])) == "1/1/1970")
    }

    @Test func relativeTimesComeFromTheLocaleDataOnEveryPlatform() {
        let i18n = makeI18n([
            "r": "{{n, relativetime(day)}}", "a": "{{n, relativetime(range: day; numeric: auto)}}",
            "q": "{{n, relativetime(quarter)}}", "s": "{{n, relativetime(range: week; style: short)}}",
        ])
        #expect(i18n.t("r", .init(variables: ["n": -3])) == "3 days ago")
        #expect(i18n.t("r", .init(variables: ["n": 1])) == "in 1 day")
        #expect(i18n.t("r", .init(variables: ["n": 2.5])) == "in 2.5 days")
        #expect(i18n.t("a", .init(variables: ["n": 1])) == "tomorrow")
        #expect(i18n.t("q", .init(variables: ["n": 2])) == "in 2 quarters")
        #expect(i18n.t("s", .init(variables: ["n": -1])) == "1 wk. ago")

        let ru = makeI18n(lng: "ru", ["r": "{{n, relativetime(day)}}"])
        #expect(ru.t("r", .init(variables: ["n": 5])) == "через 5 дней")
        #expect(ru.t("r", .init(variables: ["n": 2.5])) == "через 2,5 дня")

        // `es-MX` has data of its own, `es-AR` reads Latin American Spanish's.
        let mx = makeI18n(lng: "es-MX", ["m": "{{n, relativetime(range: minute; style: short)}}"])
        #expect(mx.t("m", .init(variables: ["n": 2])) == "en 2 min")
    }

    @Test func relativeTimesOfLocalesWithoutDataNeedAppleFoundation() {
        let i18n = makeI18n(lng: "sw-KE", ["r": "{{n, relativetime(day)}}", "q": "{{n, relativetime(quarter)}}"])
        #if canImport(Darwin)
        #expect(i18n.t("r", .init(variables: ["n": -3])) != "-3")  // Apple's RelativeDateTimeFormatter
        #else
        #expect(i18n.t("r", .init(variables: ["n": -3])) == "-3")
        #endif
        #expect(i18n.t("q", .init(variables: ["n": 2])) == "2")  // no quarters, and no data
        #expect(i18n.t("r", .init(variables: ["n": 2.5])) == "2.5")  // whole numbers only without data
    }

    @Test func lists() {
        let i18n = makeI18n(["l": "{{items, list}}", "o": "{{items, list(type: disjunction)}}"])
        let items: JSONValue = ["a", "b", "c"]
        #expect(i18n.t("l", .init(variables: ["items": items])) == "a, b, and c")
        #expect(i18n.t("o", .init(variables: ["items": items])) == "a, b, or c")
    }

    @Test func unitListsJoinWithTheLocalesUnitPatterns() {
        let items: JSONValue = ["5 km", "3 m", "2 cm"]
        let en = makeI18n([
            "l": "{{items, list(type: unit)}}", "n": "{{items, list(type: unit; style: narrow)}}",
        ])
        #expect(en.t("l", .init(variables: ["items": items])) == "5 km, 3 m, 2 cm")
        #expect(en.t("n", .init(variables: ["items": items])) == "5 km 3 m 2 cm")
        #expect(en.t("l", .init(variables: ["items": ["a"]])) == "a")
        #expect(en.t("l", .init(variables: ["items": []])) == "")

        let pt = makeI18n(lng: "pt-BR", ["l": "{{items, list(type: unit)}}"])
        #expect(pt.t("l", .init(variables: ["items": ["a", "b"]])) == "a e b")
        #expect(pt.t("l", .init(variables: ["items": ["a", "b", "c"]])) == "a, b e c")
    }

    @Test func unitListsIsolateItemsThatReadAgainstTheLocale() {
        let ar = makeI18n(lng: "ar", ["l": "{{items, list(type: unit; style: short)}}"])
        #expect(ar.t("l", .init(variables: ["items": ["a", "b"]])) == "\u{2068}a\u{2069} \u{2068}b\u{2069}")
    }

    #if canImport(Darwin)
    @Test func numbersWithUnits() {
        let i18n = makeI18n([
            "s": "{{v, number(style: unit; unit: kilometer-per-hour)}}",
            "l": "{{v, number(style: unit; unit: liter; unitDisplay: long)}}",
            "p": "{{v, number(style: unit; unit: parsec)}}",
            "m": "{{v, number(style: unit)}}",
        ])
        #expect(i18n.t("s", .init(variables: ["v": 88.5])) == "88.5 km/h")
        #expect(i18n.t("l", .init(variables: ["v": 2])) == "2 liters")
        #expect(i18n.t("l", .init(variables: ["v": 1])) == "1 liter")
        #expect(i18n.t("p", .init(variables: ["v": 3])) == "3")  // not a sanctioned unit
        #expect(i18n.t("m", .init(variables: ["v": 3])) == "3")  // no unit given
    }

    @Test func zoneNamesFollowIntl() {
        let i18n = makeI18n([
            "s": "{{d, datetime(hour: numeric; minute: numeric; timeZoneName: short; timeZone: UTC)}}",
            "l": "{{d, datetime(timeZoneName: long; timeZone: Europe/Berlin)}}",
        ])
        // A plain or narrow no-break space before PM, depending on the ICU
        #expect(i18n.t("s", .init(variables: ["d": 1_700_000_000_000])).hasSuffix("PM UTC"))
        #expect(i18n.t("l", .init(variables: ["d": 1_700_000_000_000])) == "11/14/2023, Central European Standard Time")
    }
    #endif

    @Test func unitsWithoutAFoundationUnitFollowThePluralRules() {
        let en = makeI18n([
            "d": "{{v, number(style: unit; unit: day; unitDisplay: long)}}",
            "w": "{{v, number(style: unit; unit: week; unitDisplay: narrow)}}",
            "p": "{{v, number(style: unit; unit: percent)}}",
        ])
        #expect(en.t("d", .init(variables: ["v": 1])) == "1 day")
        #expect(en.t("d", .init(variables: ["v": 1234.5])) == "1,234.5 days")
        #expect(en.t("w", .init(variables: ["v": 3])) == "3w")
        #expect(en.t("p", .init(variables: ["v": 50])) == "50%")  // not multiplied by 100

        // Arabic has a word for two days, with no number in it.
        let ar = makeI18n(lng: "ar", ["d": "{{v, number(style: unit; unit: day; unitDisplay: long)}}"])
        #expect(ar.t("d", .init(variables: ["v": 2])) == "يومان")

        // A scientific number takes the plural form of the number in full: 1235 is "many" in Russian.
        let ru = makeI18n(
            lng: "ru",
            ["d": "{{v, number(style: unit; unit: day; unitDisplay: long; notation: scientific)}}"]
        )
        #expect(ru.t("d", .init(variables: ["v": 1234.5])).hasSuffix(" дней"))
    }

    @Test func subSecondAndScandinavianMileUnitsWorkOnEveryPlatform() {
        let templates = [
            "ms": "{{v, number(style: unit; unit: millisecond)}}",
            "us": "{{v, number(style: unit; unit: microsecond; unitDisplay: long)}}",
            "ns": "{{v, number(style: unit; unit: nanosecond; unitDisplay: narrow)}}",
            "smi": "{{v, number(style: unit; unit: mile-scandinavian)}}",
        ]
        let i18n = makeI18n(lng: "en", templates)
        #expect(i18n.t("ms", .init(variables: ["v": 2.5])) == "2.5 ms")
        #expect(i18n.t("us", .init(variables: ["v": 2])) == "2 microseconds")
        #expect(i18n.t("ns", .init(variables: ["v": 1])) == "1ns")
        #expect(i18n.t("smi", .init(variables: ["v": 3])) == "3 smi")
    }

    @Test func longCompactNamesAgreeWithTheNumber() {
        let en = makeI18n([
            "n": "{{v, number(notation: compact; compactDisplay: long)}}",
            "u": "{{v, number(notation: compact; compactDisplay: long; style: unit; unit: day; unitDisplay: long)}}",
        ])
        #expect(en.t("n", .init(variables: ["v": 999])) == "999")
        #expect(en.t("n", .init(variables: ["v": 999.6])) == "1 thousand")
        #expect(en.t("n", .init(variables: ["v": 999_999])) == "1 million")
        #expect(en.t("n", .init(variables: ["v": -1_234_567])) == "-1.2 million")
        #expect(en.t("u", .init(variables: ["v": 1000])) == "1 thousand days")

        // French writes exactly one thousand without its number, and German declines the million.
        let fr = makeI18n(lng: "fr", ["n": "{{v, number(notation: compact; compactDisplay: long)}}"])
        #expect(fr.t("n", .init(variables: ["v": 1000])) == "mille")
        let de = makeI18n(lng: "de", ["n": "{{v, number(notation: compact; compactDisplay: long)}}"])
        #expect(de.t("n", .init(variables: ["v": 1_000_000])) == "1 Million")
        #expect(de.t("n", .init(variables: ["v": 2_000_000])) == "2 Millionen")
    }

    @Test func valuesAFormatterRefusesAreLeftAsTheyAre() {
        let i18n = makeI18n([
            "q": "{{n, relativetime(century)}}", "l": "{{items, list}}", "x": "{{v, number(style: weird)}}",
        ])
        #expect(i18n.t("q", .init(variables: ["n": 2])) == "2")  // not a unit of Intl.RelativeTimeFormat
        #expect(i18n.t("l", .init(variables: ["items": [1, 2]])) == "1,2")  // Intl.ListFormat wants strings
        #expect(i18n.t("x", .init(variables: ["v": 7])) == "7")  // an invalid option is a RangeError
    }

    @Test func formatNamesAreCaseInsensitiveAndNullIsNotFormatted() {
        let i18n = makeI18n(["a": "{{ v , NUMBER }}", "b": "{{v, number}}"])
        #expect(i18n.t("a", .init(variables: ["v": 1000])) == "1,000")
        #expect(i18n.t("b", .init(variables: ["v": nil])) == "")
    }

    @Test(arguments: [1e30, .infinity, -.infinity, .nan, 9_223_372_036_854_775_807, 22, 0])
    func digitOptionsOutOfRangeKeepTheValue(digits: Double) {
        let i18n = makeI18n(["n": "{{v, number}}"])
        for option in [
            "minimumIntegerDigits", "minimumFractionDigits", "maximumFractionDigits", "minimumSignificantDigits",
            "maximumSignificantDigits",
        ] where digits != 0 || !option.hasSuffix("FractionDigits") {
            if digits == 22, option.hasSuffix("FractionDigits") { continue }  // up to 100
            #expect(i18n.t("n", .init(variables: ["v": 1, option: .number(digits)])) == "1", "\(option)")
        }
        let written = makeI18n(["n": "{{v, number(minimumIntegerDigits: 9223372036854775807)}}"])
        #expect(written.t("n", .init(variables: ["v": 1])) == "1")
    }

    /// `sw` has no generated data, so it goes through `RelativeDateTimeFormatter`, which takes an `Int`.
    @Test(arguments: ["second", "minute", "hour", "day", "week", "month", "quarter", "year"])
    func hugeRelativeTimesDoNotTrap(unit: String) {
        let i18n = makeI18n(lng: "sw", ["n": "{{v, relativetime(\(unit))}}"])
        for value: JSONValue in [1e300, -1e300, "1e19", 1e15, -1e15] {
            _ = i18n.t("n", .init(variables: ["v": value]))
        }
        #expect(i18n.t("n", .init(variables: ["v": 1e300])).hasPrefix("1"))
    }

    @Test func unitListsLeaveBracesInItemsAlone() {
        let i18n = makeI18n(["l": "{{- v, list(type: unit)}}"])
        #expect(i18n.t("l", .init(variables: ["v": ["{1}", "b"]])) == "{1}, b")
        #expect(i18n.t("l", .init(variables: ["v": ["a{1}", "{0}", "c"]])) == "a{1}, {0}, c")
        let many = [JSONValue](repeating: "{1}{1}", count: 40)
        #expect(i18n.t("l", .init(variables: ["v": .array(many)])).count < 400)
    }

    @Test func addBuiltInFormatsRegistersThemOnAnInstance() {
        let i18n = I18next { options in
            options.lng = "en-US"
            options.resources = ["en-US": ["translation": ["n": "{{v, number}}"]]]
        }
        #expect(i18n.t("n", .init(variables: ["v": 1000])) == "1000")  // no formatters yet
        i18n.addBuiltInFormats()
        #expect(i18n.t("n", .init(variables: ["v": 1000])) == "1,000")
    }
}
