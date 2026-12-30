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

    @Test func nestingThatFansOutEnds() {
        let many = { (key: String) in JSONValue.string(String(repeating: "$t(\(key))", count: 20) + "x") }
        let i18n = makeI18n(["a": many("b"), "b": many("c"), "c": many("a")])
        // One `x` for each of the thousand expansions, and one for the key itself.
        #expect(i18n.t("a").count == 1001)
        #expect(i18n.t("a", .init(context: "m")).count == 1001)
    }

    @Test(arguments: [("{\"a\":", "}"), ("[", "]")])
    func deeplyNestedJSONIsRefused(open: String, close: String) async {
        let document = { (depth: Int) in
            String(repeating: open, count: depth) + "1" + String(repeating: close, count: depth)
        }
        await Task.detached {
            #expect(throws: Never.self) { try JSONValue(json: document(64)) }
            #expect(throws: DecodingError.self) { try JSONValue(json: document(65)) }
            #expect(throws: DecodingError.self) { try JSONValue(json: document(500)) }
        }.value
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
