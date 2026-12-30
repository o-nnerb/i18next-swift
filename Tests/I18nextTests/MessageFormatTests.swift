// Copyright (c) 2026 Brenno Giovanini de Moura
// SPDX-License-Identifier: MIT

import Testing

@testable import I18next

/// Shows what it was handed, so the tests can see it.
private struct Echo: MessageFormat {
    func format(_ message: String, _ context: I18next.MessageContext) -> String {
        let values = context.values.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value.interpolationString)" }
        return
            "[\(context.language ?? "-")|\(context.namespace ?? "-")|\(context.key)|\(values.joined(separator: ","))] "
            + message
    }
}

private func makeI18n(configure: (inout I18next.Options) -> Void = { _ in }) -> I18next {
    I18next { options in
        options.lng = "en"
        options.messageFormat = Echo()
        options.resources = [
            "en": [
                "translation": [
                    "greeting": "Hello {name} {{name}} $t(other)",
                    "item": "plain",
                    "item_one": "suffixed",
                    "friend": "neutral",
                    "friend_male": "suffixed",
                    "steps": ["one", "two"],
                    "group": ["title": "Title"],
                ]
            ]
        ]
        configure(&options)
    }
}

@Suite("Message format")
struct MessageFormatTests {
    @Test func takesThePlaceOfInterpolationAndNesting() {
        let i18n = makeI18n()
        #expect(
            i18n.t("greeting", .init(variables: ["name": "Ana"]))
                == "[en|translation|greeting|name=Ana] Hello {name} {{name}} $t(other)"
        )
        #expect(i18n.t("item", .init(skipInterpolation: true)) == "[en|translation|item|] plain")
    }

    @Test func looksKeysUpWithoutSuffixes() {
        let i18n = makeI18n()
        #expect(i18n.t("item", .init(count: 1)) == "[en|translation|item|count=1] plain")
        #expect(i18n.t("friend", .init(context: "male")) == "[en|translation|friend|context=male] neutral")
    }

    @Test func leavesObjectsAndArraysAlone() {
        let i18n = makeI18n { options in
            options.returnedObjectHandler = { _, _, _ in
                Issue.record("asked about an object")
                return ""
            }
        }
        #expect(i18n.object("group") == ["title": "Title"])
        #expect(i18n.object("steps", .init(joinArrays: "+")) == ["one", "two"])
    }

    @Test func alsoFormatsDefaultsAndMissingKeys() {
        let i18n = makeI18n { $0.interpolation.defaultVariables = ["app": "x", "name": "nobody"] }
        #expect(
            i18n.t("absent", .init(defaultValue: "fallback", variables: ["name": "Ana"]))
                == "[en|translation|absent|app=x,name=Ana] fallback"
        )
        #expect(i18n.t("absent") == "[en|translation|absent|app=x,name=nobody] absent")
    }

    @Test func postProcessorsStillRun() {
        let i18n = makeI18n { options in
            options.postProcessors = ["upper": { text, _ in text.uppercased() }]
            options.postProcess = ["upper"]
        }
        #expect(i18n.t("item") == "[EN|TRANSLATION|ITEM|] PLAIN")
    }
}
