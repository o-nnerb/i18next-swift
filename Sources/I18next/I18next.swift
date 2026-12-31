// Copyright (c) 2026 Brenno Giovanini de Moura
// SPDX-License-Identifier: MIT

public final class I18next: Sendable {
    /// What a formatter is told: the language, and every option that applies to the value.
    public struct FormatContext: Sendable {
        /// The language to format for: the variable's `formatParams` locale, the call's `lng`, or the active language.
        public let language: String?
        /// The arguments written in the template (`number(minimumFractionDigits: 2)`), the call's options and
        /// variables, and the `formatParams` entry for the variable, the last one winning.
        public let options: [String: JSONValue]
        /// The name of the variable being formatted.
        public let variable: String

        /// For calling a formatter outside a template, as a ``MessageFormat`` or a test does.
        public init(language: String?, options: [String: JSONValue] = [:], variable: String = "value") {
            self.language = language
            self.options = options
            self.variable = variable
        }
    }

    /// A `{{value, name(arg: x)}}` formatter. Throwing leaves the value as it was, as in i18next.
    public typealias Format = @Sendable (_ value: JSONValue, _ context: FormatContext) throws -> JSONValue

    /// What a post-processor is told about the translation it is handed.
    public struct PostProcessContext: Sendable {
        /// The keys `t` was called with (i18next passes the same array).
        public let keys: [String]
        /// The language the text is for: the call's `lng`, the active language, or the one the key was found in.
        public let language: String?
        /// The call's options. Variables passed to `t` are in ``TranslationOptions/variables``.
        public let options: TranslationOptions
        /// Where the text came from, as `details(_:_:)` reports it (i18next's `postProcessPassResolved`).
        public let usedKey: String
        public let usedLng: String?
        public let usedNS: String?
        /// The instance doing the translating.
        public let translator: I18next
    }

    /// Transforms a finished translation. Returning `nil` keeps the text as it was, as in i18next.
    public typealias PostProcessor = @Sendable (_ value: String, _ context: PostProcessContext) -> String?

    /// A `{{variable}}` that `t` was not given a value for.
    public struct MissingInterpolation: Sendable {
        /// The text being interpolated (earlier placeholders may already be replaced).
        public let text: String
        /// The whole placeholder, e.g. `{{name}}`.
        public let placeholder: String
        /// What is inside it, e.g. `name` or `name, number`.
        public let expression: String
        public let options: TranslationOptions
    }

    /// Supplies the text for a variable that wasn't provided; `nil` means an empty string. The text is escaped
    /// like any other value.
    public typealias MissingInterpolationHandler = @Sendable (MissingInterpolation) -> String?

    /// Called instead of returning the key when `t` hits an object or array and `returnObjects` is off. Gets the key
    /// that matched, the object and the call's options (with `ns` set to the namespaces searched).
    public typealias ReturnedObjectHandler =
        @Sendable (_ key: String, _ value: JSONValue, _ options: TranslationOptions) -> JSONValue

    public struct Options: Sendable {
        public var lng: String?
        public var fallbackLng: FallbackLanguages = .none
        public var load: LoadStrategy = .all
        /// `pt-br` → `pt-br` instead of `pt-BR`.
        public var lowerCaseLng = false
        /// Lower-cases codes that aren't well-formed tags too. `nil` leaves them alone, as i18next does by default.
        public var cleanCode: Bool?
        /// Only these languages are resolved and loaded (`cimode` is always allowed).
        public var supportedLngs: [String]?
        /// With `supportedLngs`, accept `de-AT` when `de` is supported.
        public var nonExplicitSupportedLngs = false
        /// Formatters available from the start, by lower-cased name. See the `I18nextFormatters` product for the
        /// ones i18next ships (`number`, `currency`, `datetime`, `relativetime`, `list`).
        public var formats: [String: Format] = [:]
        /// A message syntax that replaces interpolation and nesting, as i18next's `i18nFormat` plugins do. See
        /// ``MessageFormat`` for what else changes with one.
        public var messageFormat: (any MessageFormat)?
        /// Post-processors available from the start, by name (case-sensitive).
        public var postProcessors: [String: PostProcessor] = [:]
        /// Post-processors applied, in order, to every translation. A call's ``TranslationOptions/postProcess``
        /// replaces them (an empty list switches them off for that call). Names that aren't registered are skipped.
        public var postProcess: [String] = []
        /// Reports keys that `t` could not find, to `missingKeyHandler` or the backend.
        public var saveMissing = false
        public var saveMissingTo: SaveMissingTo = .fallback
        /// With a count, report every plural form of the language instead of the bare key.
        public var saveMissingPlurals = true
        /// Also report keys that exist but whose text differs from the `defaultValue` given.
        public var updateMissing = false
        /// A missing key comes back as `ns:key`.
        public var appendNamespaceToMissingKey = false
        /// Receives every key reported by `saveMissing`; without it the backend's `create` is used.
        public var missingKeyHandler: (@Sendable (MissingKey) -> Void)?
        /// Maps a missing key (and the default value, when one was used) to the text `t` returns.
        public var parseMissingKeyHandler: (@Sendable (String, String?, TranslationOptions) -> String)?
        /// Chooses the language when `lng` is not set. See ``LanguageDetector``.
        public var languageDetector: (any LanguageDetector)?
        /// In `cimode`, `t` returns `ns:key` instead of `key`.
        public var appendNamespaceToCIMode = false
        /// Languages to load in addition to the active one (and its fallbacks).
        public var preload: [String] = []
        public var defaultNS: [String] = ["translation"]
        /// Namespaces loaded from the backend. `defaultNS` is always included.
        public var ns: [String]?
        public var fallbackNS: [String] = []
        public var resources: ResourceStore.Resources = [:]
        /// `nil` switches the separator off (i18next's `keySeparator: false`).
        public var keySeparator: String? = "." { didSet { userDefinedKeySeparator = true } }
        public var nsSeparator: String? = ":" { didSet { userDefinedNsSeparator = true } }
        var userDefinedKeySeparator = false
        var userDefinedNsSeparator = false
        public var contextSeparator = "_"
        public var pluralSeparator = "_"
        /// When false (i18next's default), an empty string value is treated as missing.
        public var returnEmptyString = false
        /// When true, a `null` value in the resources is a valid translation (and `t` returns an empty string for
        /// it, ``I18next/object(_:_:)`` returns `null`). By default `null` counts as missing.
        public var returnNull = false
        /// See ``I18next/ReturnedObjectHandler``.
        public var returnedObjectHandler: ReturnedObjectHandler?
        /// Used for every variable that isn't provided, unless the call sets its own.
        public var missingInterpolationHandler: MissingInterpolationHandler?
        /// With `saveMissing`, a key that has no `defaultValue` is reported without a value, instead of with the key as
        /// its value.
        public var missingKeyNoValueFallbackToKey = false
        /// Objects and arrays are returned by ``I18next/object(_:_:)`` regardless; this also lets `t` stringify them.
        public var returnObjects = false
        /// Joins array resources into a string with this separator when set.
        public var joinArrays: String?
        public var interpolation = InterpolationOptions()

        /// Where missing bundles are loaded from. Without one, only `resources` are available.
        public var backend: (any Backend)?
        public var backendOptions = BackendOptions()
        /// With `resources` set, the backend is ignored unless this is true (bundled resources are the whole truth).
        public var partialBundledLanguages = false

        public init() {}
    }

    /// Which languages `saveMissing` reports a key for.
    public enum SaveMissingTo: Sendable {
        /// The fallback languages (the current one when there are none).
        case fallback
        case current
        /// The whole resolution hierarchy.
        case all
    }

    struct State: Sendable {
        var language: String?
        var namespaces: [String]
        var formats: [String: Format] = [:]
        var postProcessors: [String: PostProcessor] = [:]
        var defaultNS: [String]
        /// The first language of the hierarchy that has translations (i18next's `resolvedLanguage`).
        var resolvedLanguage: String?
        /// False for an instance with a backend until `initialize()` has run.
        var isInitialized: Bool
        /// Numbers the language changes as they are requested.
        var languageChangeToken = 0
        /// The changes still being loaded.
        var pendingChanges: Set<Int> = []
        /// The latest change that finished loading while a later one hadn't.
        var finishedChange: LanguageChange?
        /// The latest change that was made.
        var appliedChange = 0
        /// ``I18next/hydrate(_:lng:)`` seeds the store and the language once each.
        var hydratedStore = false
        var hydratedLanguage = false
    }

    public let options: Options
    public let store: ResourceStore
    let plurals: PluralResolver
    public let languageUtils: LanguageUtils
    let state: Protected<State>
    let connector: BackendConnector?
    let hub: EventHub
    /// What ``LanguageUtils/hierarchy(for:fallback:)`` answered, as every `t` asks for it.
    private let hierarchies = Protected<[HierarchyRequest: [String]]>([:])

    struct LanguageChange: Sendable {
        let token: Int
        let language: String?
        let resolved: String?
    }

    private struct HierarchyRequest: Hashable {
        let code: String?
        let fallback: FallbackLanguages?
    }
    /// The instance this one was cloned from. Formats and post-processors it registers stay visible here.
    let parent: I18next?

    /// Whether ``cloneInstance(forkResourceStore:_:)`` made this instance (i18next's `options.isClone`).
    public var isClone: Bool { parent != nil }

    public convenience init(_ options: Options = Options()) {
        let hub = EventHub()
        let store = ResourceStore(
            data: options.resources,
            keySeparator: options.keySeparator,
            ignoreJSONStructure: true,
            onChange: { hub.emit($0) }
        )
        let languageUtils = Self.makeLanguageUtils(options)

        var namespaces = options.ns ?? options.defaultNS
        for ns in options.defaultNS where !namespaces.contains(ns) { namespaces.append(ns) }
        let connector = Self.connector(for: options, store: store)
        var state = State(
            language: options.lng.map(languageUtils.format),
            namespaces: namespaces,
            defaultNS: options.defaultNS,
            isInitialized: connector == nil
        )
        for (name, format) in options.formats { state.formats[Self.formatName(name)] = format }
        state.postProcessors = options.postProcessors

        self.init(
            options: options,
            hub: hub,
            store: store,
            connector: connector,
            languageUtils: languageUtils,
            state: state,
            parent: nil
        )
    }

    init(
        options: Options,
        hub: EventHub,
        store: ResourceStore,
        connector: BackendConnector?,
        languageUtils: LanguageUtils,
        state: State,
        parent: I18next?
    ) {
        self.options = options
        self.hub = hub
        self.store = store
        self.connector = connector
        self.languageUtils = languageUtils
        self.plurals = PluralResolver(separator: options.pluralSeparator)
        self.state = Protected(state)
        self.parent = parent
        refreshResolvedLanguage()
    }

    /// The loader of the backend, when it is in use: bundled resources replace it unless they are partial.
    static func connector(for options: Options, store: ResourceStore) -> BackendConnector? {
        guard options.resources.isEmpty || options.partialBundledLanguages else { return nil }
        return options.backend.map { BackendConnector(backend: $0, store: store, options: options.backendOptions) }
    }

    static func makeLanguageUtils(_ options: Options) -> LanguageUtils {
        LanguageUtils(
            fallbackLng: options.fallbackLng,
            load: options.load,
            lowerCaseLng: options.lowerCaseLng,
            cleanCode: options.cleanCode,
            supportedLngs: options.supportedLngs.map { $0.contains("cimode") ? $0 : $0 + ["cimode"] },
            nonExplicitSupportedLngs: options.nonExplicitSupportedLngs
        )
    }

    public convenience init(configure: (inout Options) -> Void) {
        var options = Options()
        configure(&options)
        self.init(options)
    }

    // MARK: Events

    /// A stream of what happens to this instance: loading, language changes, missing keys, store changes. Every call
    /// returns an independent stream that sees events from the moment it is created.
    ///
    /// The stream ends when the instance is released, so a task that reads it should hold the stream, not the
    /// instance. It keeps the newest 1000 events that weren't read yet.
    public var events: AsyncStream<I18nextEvent> { hub.stream() }

    deinit { hub.finish() }

    // MARK: Language

    public var language: String? {
        state.withLock { $0.language }
    }

    /// Languages searched for the active language, in priority order.
    public var languages: [String] {
        hierarchy(for: language)
    }

    /// ``LanguageUtils/hierarchy(for:fallback:)``, remembered. Cleared when it grows large, so that codes that come
    /// from outside can't pile up.
    func hierarchy(for code: String?, fallback: FallbackLanguages? = nil) -> [String] {
        let request = HierarchyRequest(code: code, fallback: fallback)
        if let known = hierarchies.withLock({ $0[request] }) { return known }
        let codes = languageUtils.hierarchy(for: code, fallback: fallback)
        hierarchies.withLock { known in
            if known.count >= 200 { known.removeAll() }
            known[request] = codes
        }
        return codes
    }

    /// The first language of the active language's hierarchy that has translations: `pt` while `pt-BR` is active
    /// but only `pt` is loaded. `nil` for `cimode`, `dev` and when nothing is loaded for any of them.
    ///
    /// It is worked out when the language changes and when ``initialize()`` finishes, as in i18next, so resources
    /// added later don't change it until the next change.
    public var resolvedLanguage: String? {
        state.withLock { $0.resolvedLanguage }
    }

    /// What ``resolvedLanguage`` is while `current` is the active language.
    func resolvedLanguage(for current: String?) -> String? {
        guard let current, current != "cimode", current != "dev" else { return nil }
        let hierarchy = languageUtils.hierarchy(for: current)
        let resolved = hierarchy.first {
            $0 != "cimode" && $0 != "dev" && store.hasLanguageSomeTranslations(lng: $0)
        }
        if resolved == nil, !hierarchy.contains(current), store.hasLanguageSomeTranslations(lng: current) {
            return current
        }
        return resolved
    }

    func refreshResolvedLanguage() {
        let current = language
        let resolved = resolvedLanguage(for: current)
        state.withLock { state in
            // A change that got in between has written its own.
            guard state.language == current else { return }
            state.resolvedLanguage = resolved
        }
    }

    /// Switches the language immediately, without touching the backend. Use ``changeLanguage(_:)``
    /// to load the new language's resources first.
    public func setLanguage(_ lng: String?) {
        let formatted = lng.map(languageUtils.format)
        let resolved = resolvedLanguage(for: formatted)
        state.withLock { state in
            state.languageChangeToken += 1
            state.appliedChange = state.languageChangeToken
            state.finishedChange = nil
            state.language = formatted
            state.resolvedLanguage = resolved
        }
        hub.emit(.languageChanged(formatted))
        if let formatted, options.languageDetector != nil {
            Task { await cacheLanguage(formatted) }
        }
    }

    // MARK: Namespaces

    /// The namespaces `t` searches when a call names none.
    public var defaultNamespaces: [String] {
        state.withLock { $0.defaultNS }
    }

    /// Replaces the default namespaces (i18next's `setDefaultNamespace`). Nothing is loaded.
    public func setDefaultNamespace(_ namespaces: [String]) {
        state.withLock { $0.defaultNS = namespaces }
    }

    public func setDefaultNamespace(_ namespace: String) {
        setDefaultNamespace([namespace])
    }

    /// Whether `ns` is ready for `lng` (the resolved or active language by default), as i18next's
    /// `hasLoadedNamespace`: it is stored, or its load has finished (even unsuccessfully) for `lng` and for the last
    /// fallback. An instance without a backend, or with bundled resources only, is always ready; one with a backend
    /// isn't until ``initialize()`` has run, nor for a namespace that was never requested.
    public func hasLoadedNamespace(_ ns: String, lng: String? = nil) -> Bool {
        guard state.withLock({ $0.isInitialized }) else { return false }
        let hierarchy = languages
        guard language != nil, let first = hierarchy.first, let last = hierarchy.last else { return false }

        let code = lng ?? resolvedLanguage ?? first
        if code.lowercased() == "cimode" { return true }
        if hasResourceBundle(lng: code, ns: ns) { return true }
        guard let connector else { return true }

        let loadLng: String? =
            lng == nil
            ? code
            : (languageUtils.isSupported(code)
                ? languageUtils.hierarchy(for: code, fallback: FallbackLanguages.none).first : nil)
        let hasFallback = options.fallbackLng != .none
        let language = loadLng.map { connector.isSettled(ResourceKey(language: $0, namespace: ns)) } ?? true
        let fallback = !hasFallback || connector.isSettled(ResourceKey(language: last, namespace: ns))
        return language && fallback
    }

    // MARK: Formats

    public func addFormat(_ name: String, _ format: @escaping Format) {
        state.withLock { $0.formats[Self.formatName(name)] = format }
    }

    /// The formats this instance can use: its own over those of the instance it was cloned from.
    func registeredFormats() -> [String: Format] {
        var merged = parent?.registeredFormats() ?? [:]
        for (name, format) in state.withLock({ $0.formats }) { merged[name] = format }
        return merged
    }

    /// Format names are case-insensitive and ignore surrounding whitespace.
    static func formatName(_ name: String) -> String {
        Interpolator.trimmed(name).lowercased()
    }

    // MARK: Post-processors

    /// Registers (or replaces) a post-processor. Use it through ``Options/postProcess`` or
    /// ``TranslationOptions/postProcess``.
    public func addPostProcessor(_ name: String, _ processor: @escaping PostProcessor) {
        state.withLock { $0.postProcessors[name] = processor }
    }

    /// The post-processors this instance can use: its own over those of the instance it was cloned from.
    func registeredPostProcessors() -> [String: PostProcessor] {
        var merged = parent?.registeredPostProcessors() ?? [:]
        for (name, processor) in state.withLock({ $0.postProcessors }) { merged[name] = processor }
        return merged
    }

    // MARK: Translation

    public func t(_ key: String, _ options: TranslationOptions = TranslationOptions()) -> String {
        translate([key], options)
    }

    /// Tries the keys in order and uses the first that resolves; if none does, the last key is returned.
    public func t(_ keys: [String], _ options: TranslationOptions = TranslationOptions()) -> String {
        translate(keys, options)
    }

    /// What the resource holds, with objects and arrays returned (their leaves translated), like `t` with
    /// `returnObjects: true`. A string resource comes back as a string, a missing key as the key.
    public func object(_ key: String, _ options: TranslationOptions = TranslationOptions()) -> JSONValue {
        var options = options
        options.returnObjects = true
        return translateValue([key], options)
    }

    /// `t` with i18next's `returnDetails`: the result plus which key, language and namespace it came from.
    public func details(_ key: String, _ options: TranslationOptions = TranslationOptions()) -> TranslationDetails {
        translateDetails([key], options)
    }

    public func exists(_ key: String, _ options: TranslationOptions = TranslationOptions()) -> Bool {
        let resolved = resolve([key], options)
        guard let value = resolved.value else { return false }
        // Like i18next, anything that was found counts, `null` and `""` included; an object only when objects may be
        // returned.
        if options.returnObjects == false, value.isContainer { return false }
        return true
    }

    /// A translate function bound to a language (or a list of them), to namespaces and to a key prefix. What a call
    /// passes itself wins; the prefix is joined to the key with the instance's `keySeparator` (`.` when it is off).
    public func getFixedT(
        lng: String? = nil,
        ns: [String]? = nil,
        keyPrefix: String? = nil,
        lngs: [String]? = nil
    ) -> FixedT {
        FixedT(i18n: self, lng: lng, lngs: lngs, ns: ns, keyPrefix: keyPrefix)
    }

    public struct FixedT: Sendable {
        let i18n: I18next
        let lng: String?
        let lngs: [String]?
        let ns: [String]?
        let keyPrefix: String?

        public func callAsFunction(_ key: String, _ options: TranslationOptions = TranslationOptions()) -> String {
            callAsFunction([key], options)
        }

        public func callAsFunction(_ keys: [String], _ options: TranslationOptions = TranslationOptions()) -> String {
            var options = options
            options.lng = options.lng ?? lng
            options.lngs = options.lngs ?? lngs
            options.ns = options.ns ?? ns

            // `""` on the call switches the prefix off; an empty one anywhere else counts as none.
            let call = options.keyPrefix
            let prefix = call == "" ? nil : (call.flatMap { $0.isEmpty ? nil : $0 } ?? keyPrefix)
            var resolved = keys
            if let prefix, !prefix.isEmpty {
                let separator = i18n.options.keySeparator.flatMap { $0.isEmpty ? nil : $0 } ?? "."
                resolved = keys.map { "\(prefix)\(separator)\($0)" }
            }
            return i18n.translate(resolved, options)
        }
    }

    // MARK: Resources (forwarded to the store)

    public func addResourceBundle(
        lng: String,
        ns: String,
        resources: JSONValue,
        deep: Bool = false,
        overwrite: Bool = false
    ) {
        store.addResourceBundle(lng: lng, ns: ns, resources: resources, deep: deep, overwrite: overwrite)
    }

    public func hasResourceBundle(lng: String, ns: String) -> Bool {
        store.hasResourceBundle(lng: lng, ns: ns)
    }

    /// Every namespace stored for `lng`, or `nil` when there is none (i18next's `getDataByLanguage`).
    public func getDataByLanguage(lng: String) -> [String: JSONValue]? {
        store.getDataByLanguage(lng: lng)
    }
}
