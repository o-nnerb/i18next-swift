// Copyright (c) 2026 Brenno Giovanini de Moura
// SPDX-License-Identifier: MIT

import Testing

@testable import I18next

/// Translation files, keys and variables may come from outside: none of them may take the process down.
@Suite("Hostile input")
struct HostileInputTests {
    private func makeI18n(_ translation: JSONValue, saveMissing: Bool = false) -> I18next {
        I18next { options in
            options.lng = "en"
            options.saveMissing = saveMissing
            options.resources = ["en": ["translation": translation]]
        }
    }

    @Test func aKeyWithThousandsOfSegmentsIsSaved() async {
        let i18n = makeI18n([:], saveMissing: true)
        let key = String(repeating: "a.", count: 20_000) + "b"
        // A thread of the concurrency pool has a small stack, which is where the recursion used to overflow.
        await Task.detached { #expect(i18n.t(key) == key) }.value
        #expect(i18n.exists(key))
    }

    @Test func aFarIndexDoesNotGrowAList() {
        let i18n = makeI18n(["list": ["a"]])
        i18n.store.addResource(lng: "en", ns: "translation", key: "list.1000000000", value: "z")
        #expect(i18n.t("list.1000000000") == "z")
        i18n.store.addResource(lng: "en", ns: "translation", key: "list.name", value: "n")
        #expect(i18n.t("list.name") == "n")
        #expect(i18n.object("list") == ["a"])
    }
}
