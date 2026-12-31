// Copyright (c) 2026 Brenno Giovanini de Moura
// SPDX-License-Identifier: MIT

import Testing

@testable import I18next

/// Holds the reads of the bundles it was told to, and answers each with what it had when the read arrived.
private actor GatedBackend: Backend {
    private var bundles: [String: String]
    private var held: Set<String>
    private(set) var reads: [String] = []

    init(_ bundles: [String: String], holding held: Set<String> = []) {
        self.bundles = bundles
        self.held = held
    }

    func read(language: String, namespace: String) async throws -> JSONValue {
        let key = "\(language)/\(namespace)"
        reads.append(key)
        let answer = bundles[key]
        while held.contains(key) { try await Task.sleep(nanoseconds: 1_000_000) }
        guard let answer else { throw BackendError.notFound(language: language, namespace: namespace) }
        return ["word": .string(answer)]
    }

    func publish(_ value: String, as key: String) { bundles[key] = value }
    func release(_ key: String) { held.remove(key) }

    func waitForRead(of key: String) async {
        while !reads.contains(key) { try? await Task.sleep(nanoseconds: 1_000_000) }
    }
}

private actor Remembered {
    private(set) var languages: [String] = []
    func record(_ language: String) { languages.append(language) }
}

private struct SlowDetector: LanguageDetector {
    var codes: [String] = []
    var delay: UInt64 = 0
    let remembered = Remembered()

    func detect() async -> [String] {
        try? await Task.sleep(nanoseconds: delay * 1_000_000)
        return codes
    }

    func cacheUserLanguage(_ language: String) async { await remembered.record(language) }
}

private let resources: ResourceStore.Resources = [
    "en": ["translation": ["word": "one", "both": "{{v, switch}} $t(word)", "list": ["$t(word)", "$t(word)"]]],
    "pt": ["translation": ["word": "um"]],
]

private func makeI18n(backend: (any Backend)? = nil, detector: SlowDetector? = nil) -> I18next {
    I18next { options in
        options.lng = "en"
        options.fallbackLng = ["en"]
        options.backend = backend
        options.resources = backend == nil ? resources : [:]
        options.languageDetector = detector
    }
}

@Suite("Concurrent language changes and loads")
struct LanguageRaceTests {
    @Test func theResolvedLanguageMatchesTheLanguage() async {
        let i18n = makeI18n()
        for _ in 0..<50 {
            await withTaskGroup(of: Void.self) { group in
                for index in 0..<8 { group.addTask { i18n.setLanguage(index.isMultiple(of: 2) ? "en" : "pt") } }
            }
            #expect(i18n.resolvedLanguage == i18n.language)
        }
    }

    @Test func aCallThatStartedInOneLanguageEndsInIt() {
        let i18n = makeI18n()
        i18n.addFormat("switch") { [unowned i18n] value, _ in
            i18n.setLanguage("pt")
            return value
        }

        #expect(i18n.t("both", .init(variables: ["v": "x"])) == "x one")
        #expect(i18n.language == "pt")
        #expect(i18n.t("word") == "um")
    }

    @Test func namespacesAddedDuringAChangeAreLoadedForTheNewLanguage() async {
        let backend = GatedBackend(
            ["en/translation": "a", "en/more": "b", "pt/translation": "c", "pt/more": "d"],
            holding: ["pt/translation"]
        )
        let i18n = makeI18n(backend: backend)
        await i18n.initialize()

        let change = Task { await i18n.changeLanguage("pt") }
        await backend.waitForRead(of: "pt/translation")
        await i18n.loadNamespaces(["more"])
        await backend.release("pt/translation")
        let report = await change.value

        #expect(i18n.language == "pt")
        #expect(i18n.t("more:word") == "d")
        #expect(report.loaded.map(\.description) == ["pt/more", "pt/translation"])
    }

    @Test func aForcedReloadDoesNotTakeAReadThatHadStarted() async {
        let backend = GatedBackend(["en/translation": "old"], holding: ["en/translation"])
        let i18n = makeI18n(backend: backend)

        let first = Task { await i18n.initialize() }
        await backend.waitForRead(of: "en/translation")
        await backend.publish("new", as: "en/translation")
        let reload = Task { await i18n.reloadResources() }
        let another = Task { await i18n.reloadResources() }
        try? await Task.sleep(nanoseconds: 300_000_000)
        await backend.release("en/translation")

        _ = await first.value
        #expect(await reload.value.loaded.map(\.description) == ["en/translation"])
        #expect(await another.value.loaded.map(\.description) == ["en/translation"])
        #expect(i18n.t("word") == "new")
        #expect(await backend.reads.count == 2)  // the two reloads shared one
    }

    @Test func aBundleThatFailedIsStillReportedAsFailed() async {
        let backend = GatedBackend(["en/translation": "a"])
        let i18n = makeI18n(backend: backend)
        await i18n.initialize()

        let first = await i18n.changeLanguage("pt")
        let second = await i18n.changeLanguage("pt")

        #expect(first.failures.map(\.key.description) == ["pt/translation"])
        #expect(second.failures.map(\.key.description) == ["pt/translation"])
        #expect(await backend.reads.filter { $0 == "pt/translation" }.count == 1)
    }

    @Test func everyAppliedLanguageIsRemembered() async {
        let detector = SlowDetector()
        let i18n = makeI18n(detector: detector)

        await i18n.changeLanguage("pt")
        #expect(await detector.remembered.languages == ["pt"])

        i18n.setLanguage("en")
        for _ in 0..<1000 where await detector.remembered.languages.count < 2 {
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
        #expect(await detector.remembered.languages == ["pt", "en"])
    }

    @Test func aSlowDetectionDoesNotOverrideALaterRequest() async {
        let detector = SlowDetector(codes: ["pt"], delay: 500)
        let i18n = makeI18n(detector: detector)

        let detected = Task { await i18n.changeLanguage(nil) }
        try? await Task.sleep(nanoseconds: 100_000_000)
        await i18n.changeLanguage("en")
        _ = await detected.value

        #expect(i18n.language == "en")
        #expect(await detector.remembered.languages == ["en"])
    }
}
