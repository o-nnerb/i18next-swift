// Copyright (c) 2026 Brenno Giovanini de Moura
// SPDX-License-Identifier: MIT

/// Backend-driven loading. All of these are no-ops (returning an empty report) when no backend is in use.
extension I18next {
    /// Loads the active language, its fallbacks and `preload` for every configured namespace.
    /// Call once after creating the instance, like `i18next.init()`. If the task is cancelled, the call returns at once
    /// and the instance isn't marked as initialized.
    @discardableResult
    public func initialize() async -> LoadReport {
        if language == nil { await detectLanguage() }
        if let current = language { await cacheLanguage(current) }
        let report = await load(languages: languagesToLoad(for: language), namespaces: namespacesToLoad())
        guard !Task.isCancelled else { return report }
        state.withLock { $0.isInitialized = true }
        refreshResolvedLanguage()
        hub.emit(.initialized)
        return report
    }

    /// Asks the language detector for candidates and picks the best supported one. Without a detector, nothing
    /// changes.
    func detectLanguage() async {
        guard let detector = options.languageDetector else { return }
        let candidates = await detector.detect()
        guard let chosen = languageUtils.bestMatch(from: candidates) else { return }
        state.withLock { state in
            guard state.language == nil else { return }
            state.language = chosen
        }
        refreshResolvedLanguage()
    }

    /// Hands the active language to the detector to remember. Writes can finish out of order, so it repeats until
    /// what was written last is still the language.
    func cacheLanguage(_ lng: String) async {
        guard let detector = options.languageDetector else { return }
        var written = lng
        while true {
            await detector.cacheUserLanguage(written)
            guard let current = language, current != written else { return }
            written = current
        }
    }

    /// Loads `lng` (and its fallbacks), then makes it the active language. One that
    /// ``I18next/Options/supportedLngs`` has neither as itself nor as its language, and that has no translations,
    /// gives way to the closest supported one, or the first fallback; with neither, it is taken as asked. `nil` asks
    /// the detector, and changes nothing without one, or when it finds nothing and there is no fallback.
    ///
    /// The most recently *requested* change wins, whatever order the loads finish in. Cancelling the task gives the
    /// change up: the call returns at once, and the latest change that wasn't cancelled is the one made.
    @discardableResult
    public func changeLanguage(_ lng: String?) async -> LoadReport {
        guard lng != nil || options.languageDetector != nil else {
            hub.emit(.languageChanging(nil))
            return LoadReport()
        }
        // Taken before anything is awaited, so that a slow detector can't override a later request.
        let token = state.withLock { state -> Int in
            state.languageChangeToken += 1
            state.pendingChanges.insert(state.languageChangeToken)
            return state.languageChangeToken
        }
        var requested = lng
        if requested == nil, let detector = options.languageDetector {
            requested = languageUtils.bestMatch(from: await detector.detect())
        }
        guard let requested else {
            hub.emit(.languageChanging(nil))
            await abandonChange(token)
            return LoadReport()
        }
        let formatted = supportedLanguage(languageUtils.format(requested))
        hub.emit(.languageChanging(formatted))

        let languages = languagesToLoad(for: formatted)
        var namespaces = namespacesToLoad()
        var report = await load(languages: languages, namespaces: namespaces)

        while !Task.isCancelled {
            let resolved = resolvedLanguage(for: formatted)
            let step = state.withLock { state -> ChangeStep in
                guard token > state.appliedChange, token > state.finishedChange?.token ?? 0 else {
                    state.pendingChanges.remove(token)
                    return .done(state.applyFinishedChange())
                }
                // `loadNamespaces` loaded these for the previous language, while this one was loading.
                let added = state.namespaces.filter { !namespaces.contains($0) }
                guard added.isEmpty else { return .needs(added) }
                state.pendingChanges.remove(token)
                state.finishedChange = LanguageChange(token: token, language: formatted, resolved: resolved)
                return .done(state.applyFinishedChange())
            }
            switch step {
            case .needs(let added):
                namespaces += added
                report.merge(await load(languages: languages, namespaces: added))
            case .done(let change):
                await announce(change)
                return report
            }
        }
        await abandonChange(token)
        return report
    }

    /// A regional variant of a supported language is kept, for the formats to follow the region.
    private func supportedLanguage(_ lng: String) -> String {
        let isKnown =
            languageUtils.isSupported(lng)
            || languageUtils.isSupported(languageUtils.languagePart(lng))
            || store.hasLanguageSomeTranslations(lng: lng)
        return isKnown ? lng : languageUtils.bestMatch(from: [lng]) ?? lng
    }

    /// Gives the change up. An earlier one may have been waiting to know whether this one would happen.
    private func abandonChange(_ token: Int) async {
        let change = state.withLock { state in
            state.pendingChanges.remove(token)
            return state.applyFinishedChange()
        }
        await announce(change)
    }

    private enum ChangeStep {
        case needs([String])
        case done(LanguageChange?)
    }

    private func announce(_ change: LanguageChange?) async {
        guard let change else { return }
        hub.emit(.languageChanged(change.language))
        if let language = change.language { await cacheLanguage(language) }
    }

    /// Adds namespaces to the ones kept loaded and loads them for the active language.
    @discardableResult
    public func loadNamespaces(_ namespaces: [String]) async -> LoadReport {
        let current = state.withLock { state in
            for ns in namespaces where !state.namespaces.contains(ns) { state.namespaces.append(ns) }
            return state.language
        }
        return await load(languages: languagesToLoad(for: current), namespaces: namespaces)
    }

    /// Loads other languages without activating them.
    @discardableResult
    public func loadLanguages(_ languages: [String]) async -> LoadReport {
        var codes: [String] = []
        for language in languages {
            for code in languagesToLoad(for: language) where !codes.contains(code) { codes.append(code) }
        }
        return await load(languages: codes, namespaces: namespacesToLoad())
    }

    /// Re-reads bundles from the backend, replacing what is stored (and retrying earlier failures).
    @discardableResult
    public func reloadResources(languages: [String]? = nil, namespaces: [String]? = nil) async -> LoadReport {
        guard let connector else { return LoadReport() }
        return await connector.load(
            languages: languages ?? languagesToLoad(for: language),
            namespaces: namespaces ?? namespacesToLoad(),
            force: true,
            onEvent: { [hub] in hub.emit($0) }
        )
    }

    // MARK: Helpers

    private func load(languages: [String], namespaces: [String]) async -> LoadReport {
        guard let connector else { return LoadReport() }
        return await connector.load(languages: languages, namespaces: namespaces) { [hub] in hub.emit($0) }
    }

    func languagesToLoad(for code: String?) -> [String] {
        var codes = languageUtils.hierarchy(for: code)
        for preloaded in options.preload {
            let extra = languageUtils.hierarchy(for: preloaded, fallback: FallbackLanguages.none)
            for candidate in extra where !codes.contains(candidate) { codes.append(candidate) }
        }
        // `cimode` is a key-echo mode and `dev` is i18next's placeholder fallback; neither has files to fetch.
        return codes.filter { $0 != "cimode" && $0 != "dev" }
    }

    func namespacesToLoad() -> [String] {
        var namespaces = state.withLock { $0.namespaces }
        for ns in options.fallbackNS where !namespaces.contains(ns) { namespaces.append(ns) }
        return namespaces
    }
}

extension I18next.State {
    /// Makes the change that finished, once no later one is still loading.
    mutating func applyFinishedChange() -> I18next.LanguageChange? {
        guard let change = finishedChange, !pendingChanges.contains(where: { $0 > change.token }) else { return nil }
        finishedChange = nil
        appliedChange = change.token
        language = change.language
        resolvedLanguage = change.resolved
        return change
    }
}
