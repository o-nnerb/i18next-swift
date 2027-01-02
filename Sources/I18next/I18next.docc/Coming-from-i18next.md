# Coming from i18next

What the calls you know are named here, and where the port behaves differently.

## The same files

Translation files in the i18next v4 JSON format work unchanged: plural and context suffixes, nested objects,
`ns:key`, `{{variables}}` and `$t()`.

## Calls

| i18next | Here |
|---|---|
| `i18next.init(options)` | ``I18next/init(configure:)``, then ``I18next/initialize()`` if there is a backend |
| `t("key", { count: 2 })` | `t("key", .init(count: 2))` |
| `t("key", { name: "Ana" })` | `t("key", .init(variables: ["name": "Ana"]))` |
| `t(key, { returnObjects: true })` | ``I18next/object(_:_:)`` |
| `t(key, { returnDetails: true })` | ``I18next/details(_:_:)`` |
| `exists` | ``I18next/exists(_:_:)`` |
| `changeLanguage` | ``I18next/changeLanguage(_:)`` |
| `loadNamespaces`, `loadLanguages`, `reloadResources` | ``I18next/loadNamespaces(_:)``, ``I18next/loadLanguages(_:)``, ``I18next/reloadResources(languages:namespaces:)`` |
| `on("languageChanged", …)` | ``I18next/events`` |
| `getFixedT` | ``I18next/getFixedT(lng:ns:keyPrefix:lngs:)`` |
| `i18n.services.formatter.add` | ``I18next/addFormat(_:_:)`` |
| `use(postProcessor)` | ``I18next/addPostProcessor(_:_:)`` |
| `use(backend)` | ``I18next/Options/backend`` |
| `use(languageDetector)` | ``I18next/Options/languageDetector`` |

## Conformance

The tests hold 2,226 scenarios with the answer i18next 27.2.2 itself gives for each, computed by running it inside
JavaScriptCore. Four are known differences, listed with their reasons in `ConformanceTests.swift`.

## Changing to a language `supportedLngs` leaves out

``I18next/changeLanguage(_:)`` keeps a regional variant of a supported language (`de-AT` when `de` is supported), so
that formats follow the region, where i18next switches to `de` unless `de-AT` has translations. And when nothing
supported matches and there is no fallback, the port takes the language as asked, while i18next keeps the current one.

## Not ported: `overloadTranslationOptionHandler`

i18next lets `t("key", "default value")` and `t("key", "default", { ... })` stand for `t("key", { defaultValue: ... })`,
and `overloadTranslationOptionHandler` turns such positional arguments into an options object. A Swift call states the
options with ``TranslationOptions`` (`t("key", .init(defaultValue: "default value"))`), checked at compile time, so
there is no untyped argument list to interpret. If you prefer the short form, an extension on ``I18next`` does it:

```swift
extension I18next {
    func t(_ key: String, _ defaultValue: String) -> String {
        t(key, TranslationOptions(defaultValue: defaultValue))
    }
}
```

## Also not ported

The values of the `-u-` keywords of BCP 47 tags are not canonicalized (`-u-ca-islamicc` stays as written), and neither
are the grandfathered tags (`i-klingon`, `en-gb-oed`). `alwaysFormat` has no equivalent: i18next's own formatter
returns the value untouched when no format is named.
