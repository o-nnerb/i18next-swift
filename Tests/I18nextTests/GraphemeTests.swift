// Copyright (c) 2026 Brenno Giovanini de Moura
// SPDX-License-Identifier: MIT

import Testing

@testable import I18next

/// A combining mark or a joiner makes one `Character` with the scalar before it. Delimiters and HTML are read scalar by
/// scalar, so none of them hides there.
@Suite("Delimiters next to combining marks")
struct GraphemeTests {
    private func translate(_ text: String, _ variables: [String: JSONValue] = [:]) -> String {
        let i18n = I18next { options in
            options.lng = "en"
            options.resources = ["en": ["translation": ["k": .string(text), "x": "X"]]]
        }
        return i18n.t("k", .init(variables: variables))
    }

    @Test(arguments: ["\u{301}", "\u{200D}", "\u{FE0F}"])
    func markedCharactersAreEscaped(mark: String) {
        let value = "<\(mark) >\(mark) &\(mark) \"\(mark) '\(mark)"
        #expect(
            translate("{{v}}", ["v": .string(value)])
                == "&lt;\(mark) &gt;\(mark) &amp;\(mark) &quot;\(mark) &#39;\(mark)"
        )
    }

    @Test func prependedMarkDoesNotHideATag() {
        #expect(translate("{{v}}", ["v": "\u{600}<img>"]) == "\u{600}&lt;img&gt;")
    }

    /// A zero-width non-joiner after a variable is ordinary Persian spelling; a vowel sign is ordinary in Indic ones.
    @Test(arguments: ["\u{200C}", "\u{940}", "\u{301}"])
    func placeholdersFollowedByMarksAreReplaced(mark: String) {
        #expect(translate("{{count}}\(mark)!", ["count": 3]) == "3\(mark)!")
        #expect(translate("$t(x)\(mark)!") == "X\(mark)!")
        #expect(translate("{{- v}}\(mark)", ["v": "<"]) == "<\(mark)")
        #expect(translate("{{v, custom}}\(mark)", ["v": "a"]) == "a\(mark)")
    }

    @Test func marksInsideADelimitedExpression() {
        #expect(translate("{{\u{301}}}", ["\u{301}": "ok"]) == "ok")
        #expect(translate("$t(x, {\"a\": \"\u{301}\"})") == "X")
    }
}
