// Copyright (c) 2026 Brenno Giovanini de Moura
// SPDX-License-Identifier: MIT

import I18next
import Testing

@testable import I18nextICU

private func format(
    _ message: String,
    _ values: [String: JSONValue] = [:],
    language: String = "en",
    using icu: ICUMessageFormat = ICUMessageFormat()
) -> String {
    icu.format(message, .init(key: "k", language: language, values: values))
}

private let files = "{count, plural, =0 {No files} one {# file} other {# files}}"

@Suite("ICU MessageFormat")
struct ICUMessageFormatTests {
    @Test func insertsArgumentsAsTheyAre() {
        #expect(format("Hi {name}!", ["name": "<Ana>"]) == "Hi <Ana>!")
        #expect(
            format("{ n }|{yes}|{no}{nothing}", ["n": 1234.5, "yes": true, "no": false, "nothing": .null])
                == "1234.5|true|"
        )
    }

    @Test func escapesCharactersThatCarryAMark() {
        let escaping = ICUMessageFormat(escapeVariables: true)
        #expect(
            format("{v}", ["v": "<\u{301}\"\u{200D}\u{600}<"], using: escaping)
                == "&lt;\u{301}&quot;\u{200D}\u{600}&lt;"
        )
    }

    @Test func escapesWhenAsked() {
        let icu = ICUMessageFormat(escapeVariables: true)
        #expect(format("{name}", ["name": "<a href='x'>&\""], using: icu) == "&lt;a href=&#39;x&#39;&gt;&amp;&quot;")
    }

    @Test func escapesStringsInLists() {
        let icu = ICUMessageFormat(escapeVariables: true)
        let values: [String: JSONValue] = ["v": ["<b>", ["\"&", 1], "'"]]
        let escaped = "&lt;b&gt;,&quot;&amp;,1,&#39;"
        #expect(format("{v}", values, using: icu) == escaped)
        #expect(format("{v, select, other {{v}}}", values, using: icu) == escaped)
        #expect(format("{v}", values) == "<b>,\"&,1,'")
    }

    @Test func choosesPluralForms() {
        #expect(format(files, ["count": 0]) == "No files")
        #expect(format(files, ["count": 1]) == "1 file")
        #expect(format(files, ["count": 1500]) == "1,500 files")
        #expect(format(files, ["count": "2"]) == "2 files")
        let few = "{n, plural, one {# plik} few {# pliki} many {# plików} other {# pliku}}"
        #expect(format(few, ["n": 3], language: "pl") == "3 pliki")
        #expect(format(few, ["n": 5], language: "pl") == "5 plików")
    }

    @Test func appliesOffsetsAndOrdinals() {
        let guests = "{n, plural, offset:1 =0 {nobody} =1 {only you} one {you and # other} other {you and # others}}"
        #expect(format(guests, ["n": 1]) == "only you")
        #expect(format(guests, ["n": 2]) == "you and 1 other")
        #expect(format(guests, ["n": 5]) == "you and 4 others")
        let place = "{n, selectordinal, one {#st} two {#nd} few {#rd} other {#th}}"
        #expect([1, 2, 3, 4, 21].map { format(place, ["n": .number($0)]) } == ["1st", "2nd", "3rd", "4th", "21st"])
    }

    @Test func selectsAndNests() {
        let message = "{g, select, female {{n, plural, one {her file} other {her # files}}} other {# {g}}}"
        #expect(format(message, ["g": "female", "n": 2]) == "her 2 files")
        #expect(format(message, ["g": "x", "n": 2]) == "# x")
        // `#` is only the number directly inside the plural.
        let nested = "{n, plural, other {{g, select, other {#}} = #}}"
        #expect(format(nested, ["n": 3, "g": "a"]) == "# = 3")
    }

    @Test func readsApostrophesAsIntlMessageFormatDoes() {
        #expect(format("It''s {a}", ["a": 1]) == "It's 1")
        #expect(format("It's {a}", ["a": 1]) == "It's 1")
        #expect(format("'{a}' is {a}", ["a": 1]) == "{a} is 1")
        #expect(format("'{it''s}'") == "{it's}")
        #expect(format("{n, plural, other {'#' is #}}", ["n": 4]) == "# is 4")
        #expect(format("'#' } <b>") == "'#' } <b>")
    }

    @Test func formatsNumbers() {
        let values: [String: JSONValue] = ["n": 1234.5678, "r": 0.25]
        #expect(format("{n, number}", values) == "1,234.568")
        #expect(format("{n, number, integer}", values) == "1,235")
        #expect(format("{r, number, percent}", values) == "25%")
        #expect(format("{r, number, ::percent}", values) == "25%")
        #expect(format("{n, number, ::currency/EUR}", values) == "€1,234.57")
        #expect(format("{n, number, ::.0 group-off}", values) == "1234.6")
        let styled = ICUMessageFormat(styles: .init(number: ["eur": ["style": "currency", "currency": "EUR"]]))
        #expect(format("{n, number, eur}", values, using: styled) == "€1,234.57")
    }

    @Test func readsNumberSkeletons() {
        let n: [String: JSONValue] = ["n": 1234.5]
        #expect(format("{n, number, ::@@#}", n) == "1,230")
        #expect(format("{n, number, ::scientific}", ["n": 1236]) == "1.236E3")
        #expect(format("{n, number, ::000000 group-off}", ["n": 7]) == "000007")
        #expect(format("{n, number, ::integer-width/*000}", ["n": 7]) == "007")
        #expect(format("{n, number, ::.00*}", ["n": 7]) == "7.00")
        // Unknown to `intl-messageformat` too, so ignored.
        #expect(format("{n, number, ::bogus}", ["n": 7]) == "7")
    }

    // These also run where the conformance scenarios don't.
    @Test func readsNotationSignAndRoundingSkeletons() {
        #expect(format("{n, number, ::engineering}", ["n": 12345]) == "12.345E3")
        #expect(format("{n, number, ::EE+!0}", ["n": 12345]) == "+12.345E3")
        #expect(format("{n, number, ::%x100}", ["n": 0.5]) == "5,000%")
        #expect(format("{n, number, ::currency/USD sign-accounting}", ["n": -1]) == "($1.00)")
        #expect(format("{n, number, ::currency/USD ()!}", ["n": 1]) == "+$1.00")
        #expect(format("{n, number, ::precision-integer rounding-mode-half-down}", ["n": 2.5]) == "2")
        #expect(format("{n, number, ::precision-integer rounding-mode-half-up}", ["n": 2.5]) == "3")
        #expect(format("{n, number, ::precision-integer rounding-mode-floor}", ["n": -2.5]) == "-3")
        #expect(format("{n, number, ::.00 rounding-mode-up}", ["n": 1.001]) == "1.01")
        #expect(format("{n, number, ::percent compact-short rounding-mode-ceiling}", ["n": 0.07]) == "7%")
    }

    @Test func addsToABuiltInStyle() {
        let icu = ICUMessageFormat(styles: .init(number: ["integer": ["useGrouping": false]]))
        #expect(format("{n, number, integer}", ["n": 1234.5], using: icu) == "1235")
    }

    @Test func formatsDatesAndTimes() {
        let utc = ICUMessageFormat(
            styles: .init(date: ["day": ["day": "numeric", "month": "long", "timeZone": "UTC"]])
        )
        #expect(format("{d, date, day}", ["d": 1_700_000_000_000], using: utc) == "November 14")
        #expect(format("{d, date, ::yMMMM}", ["d": 1_700_000_000_000]) == "November 2023")
    }

    @Test func readsLongCompactAndDurationSkeletons() {
        #expect(format("{n, number, ::compact-long}", ["n": 1_500_000]) == "1.5 million")
        #expect(format("{n, number, ::KK}", ["n": 2000]) == "2 thousand")
        #expect(format("{n, number, ::measure-unit/duration-day unit-width-full-name}", ["n": 3]) == "3 days")
    }

    @Test(arguments: [
        "{", "{}", "{a", "{a, plural}", "{a, plural, one {x}}", "{a, select, other {x}", "{a, unknown}",
        "{a, number, }", "{first-name}", "{a, number, ::E}",
        "{a, plural, other {x} other {y}}",
    ])
    func keepsABrokenMessageAsWritten(message: String) {
        #expect(format(message, ["a": 1, "first": 1]) == message)
    }

    @Test func reportsWhatWentWrong() {
        let icu = ICUMessageFormat { error, message, context in "\(context.key): \(error) in \(message)" }
        #expect(format("{a}", using: icu) == "k: no value for a in {a}")
        #expect(format("{a, plural, one {x}}", using: icu) == "k: missing the other case in {a, plural, one {x}}")
    }

    @Test func stopsAtAHostileDepth() {
        let message = String(repeating: "{a, select, other {", count: 5000) + String(repeating: "}}", count: 5000)
        #expect(format(message, ["a": "x"]) == message)
    }

    @Test func worksThroughTranslate() {
        var options = I18next.Options()
        options.lng = "pt"
        options.messageFormat = ICUMessageFormat()
        options.resources = [
            "pt": ["translation": ["files": "{count, plural, one {# arquivo} other {# arquivos}} de {name}"]]
        ]
        let i18n = I18next(options)
        #expect(i18n.t("files", .init(count: 2000, variables: ["name": "Ana"])) == "2.000 arquivos de Ana")
    }
}
