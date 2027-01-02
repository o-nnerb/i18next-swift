// Copyright (c) 2027 Brenno Giovanini de Moura
// SPDX-License-Identifier: MIT

import Testing

@testable import I18next

private struct Detector: LanguageDetector {
    var codes: [String] = []
    var delay: UInt64 = 0

    func detect() async -> [String] {
        try? await Task.sleep(nanoseconds: delay * 1_000_000)
        return codes
    }
}

/// Holds the read of `pt` until it is released.
private actor HeldBackend: Backend {
    private var isHeld = true
    private(set) var isReading = false

    func read(language: String, namespace: String) async throws -> JSONValue {
        if language == "pt" {
            isReading = true
            while isHeld { try await Task.sleep(nanoseconds: 1_000_000) }
        }
        return ["word": .string(language)]
    }

    func release() { isHeld = false }

    func waitForRead() async {
        while !isReading { try? await Task.sleep(nanoseconds: 1_000_000) }
    }
}

/// Defects found in review.
@Suite("Regressions")
struct RegressionTests {
    @Test(arguments: ["pt-PT", "pt-pt", "pt_PT"])
    func portugueseOfPortugalKeepsItsPluralRulesHoweverItIsWritten(code: String) {
        let resolver = PluralResolver()

        #expect(resolver.suffix(for: 0, lng: code) == "_other")
        #expect(resolver.categories(for: code) == resolver.categories(for: "pt-PT"))
    }

    @Test func aLowerCasedPortugalCodeIsPluralizedAsPortugal() {
        let i18n = I18next { options in
            options.lng = "pt-PT"
            options.lowerCaseLng = true
            options.resources = ["pt-pt": ["translation": ["n_one": "um", "n_other": "vários"]]]
        }

        #expect(i18n.t("n", .init(count: 0)) == "vários")
    }

    @Test func aDetectorThatFindsNothingKeepsTheLanguage() async {
        let i18n = I18next { options in
            options.lng = "en"
            options.languageDetector = Detector()
        }

        await i18n.changeLanguage(nil)

        #expect(i18n.language == "en")
    }

    @Test(arguments: [0, 300] as [UInt64])
    func aDetectionThatFindsNothingDoesNotGiveUpAnEarlierChange(delay: UInt64) async {
        let backend = HeldBackend()
        let i18n = I18next { options in
            options.lng = "en"
            options.backend = backend
            options.languageDetector = Detector(delay: delay)
        }
        await i18n.initialize()

        let earlier = Task { await i18n.changeLanguage("pt") }
        await backend.waitForRead()
        // With a delay, `pt` finishes loading while the detection is still running, and waits for it.
        let detected = Task { await i18n.changeLanguage(nil) }
        try? await Task.sleep(nanoseconds: 50_000_000)
        await backend.release()
        _ = await earlier.value
        _ = await detected.value

        #expect(i18n.language == "pt")
    }

    @Test func anUnsupportedLanguageGivesWayToASupportedOne() async {
        let i18n = I18next { options in
            options.lng = "en"
            options.fallbackLng = ["en"]
            options.supportedLngs = ["en", "de", "pt-BR"]
        }

        await i18n.changeLanguage("de-AT")
        #expect(i18n.language == "de-AT")  // its language is supported, so the region is kept

        await i18n.changeLanguage("fr")
        #expect(i18n.language == "en")

        await i18n.changeLanguage("pt")
        #expect(i18n.language == "pt-BR")

        await i18n.changeLanguage("cimode")
        #expect(i18n.language == "cimode")
    }

    @Test func aLanguageWithTranslationsIsKeptThoughUnsupported() async {
        let i18n = I18next { options in
            options.lng = "en"
            options.fallbackLng = ["en"]
            options.supportedLngs = ["en"]
            options.resources = ["fr": ["translation": ["hello": "Salut"]]]
        }

        await i18n.changeLanguage("fr")

        #expect(i18n.language == "fr")
    }
}
