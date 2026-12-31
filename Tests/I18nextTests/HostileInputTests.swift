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

    // i18next overflows its stack on these: a leaf named `a:obj` is looked up as `obj`, its own object, in `fallbackNS`.
    private func makeObjects(_ translation: JSONValue) -> I18next {
        I18next { options in
            options.lng = "en"
            options.fallbackNS = ["translation"]
            options.returnObjects = true
            options.resources = ["en": ["translation": translation]]
        }
    }

    @Test func aLeafThatLeadsBackToItsObjectKeepsItsText() async {
        let i18n = makeObjects([
            "obj": ["a:obj": "x"], "list": [["a:list": "y"]], "p": ["z:q": "p to q"], "q": ["z:p": "q to p"],
        ])
        await Task.detached {
            #expect(i18n.object("obj") == ["a:obj": "x"])
            #expect(i18n.object("list") == [["a:list": "y"]])
            #expect(i18n.object("p") == ["z:q": ["z:p": "q to p"]])
        }.value
    }

    @Test func objectsThatAllLeadToEachOtherEnd() async {
        var objects: [String: JSONValue] = [:]
        for name in 0..<12 {
            let others = (0..<12).filter { $0 != name }.map { ("z:o\($0)", JSONValue.string("leaf")) }
            objects["o\(name)"] = .object(Dictionary(uniqueKeysWithValues: others))
        }
        let i18n = makeObjects(.object(objects))
        await Task.detached { #expect(i18n.object("o0").isContainer) }.value
    }

    @Test func aLongChainOfObjectsEnds() async {
        var objects: [String: JSONValue] = [:]
        for name in 0..<2000 { objects["o\(name)"] = ["z:o\(name + 1)": "leaf"] }
        let i18n = makeObjects(.object(objects))
        await Task.detached { #expect(i18n.object("o0").isContainer) }.value
    }

    @Test func aDeeplyNestedObjectIsTranslatedToTheBottom() async {
        // Far deeper than one call per level would leave room for on a thread of the concurrency pool.
        var tree: JSONValue = "{{v}}"
        for _ in 0..<400 { tree = ["k": tree] }
        let i18n = makeObjects(["tree": tree])
        var expected: JSONValue = "1"
        for _ in 0..<400 { expected = ["k": expected] }
        await Task.detached { [expected] in
            #expect(i18n.object("tree", .init(variables: ["v": 1])) == expected)
        }.value
    }

    @Test func aLeafThatNestsItsOwnObjectEnds() async {
        let i18n = makeObjects(["obj": ["a": "$t(obj)", "b": "$t(obj, {\"returnObjects\": true})"]])
        await Task.detached { #expect(i18n.object("obj").isContainer) }.value
    }

    // Quadratic in the number of prefixes, these would take minutes.
    @Test(arguments: [("{{\n", ""), ("{{", "\n}}")])
    func placeholdersThatNeverCloseOnTheirLineAreReadOnce(open: String, end: String) {
        let text = String(repeating: open, count: 100_000) + end
        #expect(makeI18n(["k": .string(text)]).t("k") == text)
    }

    @Test func aPlaceholderAfterABrokenOneIsStillFound() {
        let i18n = makeI18n(["k": "{{a\n}} {{a}}\r\n{{ {{\u{2028}{{a}}"])
        #expect(i18n.t("k", .init(variables: ["a": "1"])) == "{{a\n}} 1\r\n{{ {{\u{2028}1")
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
