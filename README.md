# i18next-swift

A from-scratch Swift port of [i18next](https://github.com/i18next/i18next). Swift 6.4, language mode 6, `defaultIsolation(nil)`.

| | |
|---|---|
| Platforms | macOS 12, iOS 15, tvOS 15, watchOS 9, visionOS 1, Linux, Windows |
| Foundation | `FoundationEssentials` where it exists; the system `Foundation` on Apple SDKs (only `JSONValue` and `FileSystemBackend` import it) |
| Dependencies | [swift-async-stream](https://github.com/o-nnerb/swift-async-stream) for `Lock` and `AsyncSemaphore` (internal import); `I18nextHTTP` also pulls [request-dl-nio](https://github.com/request-dl/request-dl-nio); `I18nextFormatters` and `I18nextICU` use Foundation (the full one on Linux) |

Reads the i18next v4 JSON format (`key_one` / `key_other`, `key_ordinal_one`, `key_context`, `ns:key`, `{{var}}`, `$t(key)`).

```swift
let i18n = I18next { o in
    o.lng = "pt-BR"
    o.fallbackLng = ["en"]
    o.ns = ["translation", "common"]
    o.backend = FileSystemBackend(directory: localesPath)   // {{lng}}/{{ns}}.json
}
await i18n.initialize()                      // loads pt-BR, pt, en for both namespaces

i18n.t("item", .init(count: 3))              // synchronous
await i18n.changeLanguage("en")              // loads first, applies after; the latest request wins
```

## Installation

Add the package and the products you use to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/o-nnerb/i18next-swift.git", from: "0.1.8")
],
targets: [
    .target(
        name: "YourTarget",
        dependencies: [
            .product(name: "I18next", package: "i18next-swift"),
            // Optional: "I18nextHTTP", "I18nextFormatters", "I18nextICU"
        ]
    )
]
```

It needs Swift 6.4.

## Backends

Implement `Backend.read(language:namespace:)`. Failures never throw out of `initialize()` / `changeLanguage(_:)`;
they come back in the `LoadReport`, and translation keeps falling through the language chain.

- Concurrent requests for one bundle share a single read; bundles already in the store aren't re-read.
- Failed bundles (`pt-BR` when only `pt` exists) aren't requested again until `reloadResources()`, though loads keep reporting them.
- Errors conforming to `RetryableBackendError` are retried with exponential back-off (`maxRetries`, `retryDelayMilliseconds`).
- `maxParallelReads` caps simultaneous reads, and `maxParallelCreates` the missing keys being saved. A key is created once.
- A read that takes longer than `readTimeoutMilliseconds` (60 s) is given up with `BackendTimeoutError`.
- `resources` passed in the options disable the backend unless `partialBundledLanguages` is true, as in i18next.

Included: `InMemoryBackend`, `FileSystemBackend`, and `HTTPBackend` (separate `I18nextHTTP` product).

### HTTP

`HTTPBackend` uses [RequestDL](https://github.com/request-dl/request-dl-nio), with the transport fixed per platform:
`URLSession` on Apple platforms, SwiftNIO (`.nio`) everywhere else.

```swift
o.backend = try HTTPBackend(
    baseURL: "https://cdn.example.com/app",
    loadPath: "locales/{{lng}}/{{ns}}.json",      // query values may use the placeholders too
    addPath: "locales/add/{{lng}}/{{ns}}",        // where `saveMissing` posts keys; nil turns it off
    headers: ["X-Api-Key": key]
)
```

2xx is parsed as JSON; 404/410 are `notFound`; 408/425/429/5xx and network errors are `HTTPTransientError` (retried);
anything else is final.

With `saveMissing`, each missing key is sent to `addPath` as a JSON `POST` once per language, with the body
`{"<key>": "<default value>"}` (an empty string when there is no default), as i18next-http-backend does. Every language
is attempted, and a failure is not retried.

## Formatters

`import I18nextFormatters` adds i18next's `number`, `currency`, `datetime`, `relativetime` and `list` formatters on top of
Foundation (`Intl`'s options, mapped onto `FormatStyle`, `DateFormatter` and `RelativeDateTimeFormatter`):

```swift
options.formats = BuiltInFormats.all   // or: i18n.addBuiltInFormats()
// "Total: {{amount, currency(EUR)}}"  →  "Total: €1,234.50"
```

They are checked against i18next on 13,043 values on Apple platforms. `unit` lists, time zone names and relative times
(quarters and fractions included, on every platform) match, the last for 48 locales that have generated data
(Arabic, Bengali, Bulgarian, Catalan, Chinese, Croatian, Czech, Danish, Dutch, English, Finnish, French, German, Greek,
Hebrew, Hindi, Hungarian, Indonesian, Italian, Japanese, Korean, Malay, Norwegian, Persian, Polish, Portuguese,
Romanian, Russian, Serbian, Slovak, Slovenian, Spanish, Swedish, Thai, Turkish, Ukrainian, Vietnamese, and the regional
variants listed in the DocC page). Other locales get whole-number relative times from `RelativeDateTimeFormatter` on
Apple platforms only. Long compact numbers (`1.2 million`) and the units `day`, `week`, `month`, `year`, `percent`,
`mile-scandinavian`, `millisecond`, `microsecond` and `nanosecond` match on every platform, from generated data. The
remaining gap is most per-compounds; the other units need Apple platforms.

## ICU MessageFormat

`import I18nextICU` replaces `{{value}}` interpolation with ICU MessageFormat, as the
[i18next-icu](https://github.com/i18next/i18next-icu) plugin does:

```swift
options.messageFormat = ICUMessageFormat()
// "{count, plural, =0 {No files} one {# file} other {# files}}"  →  "1,500 files"
```

`{name}`, `number`, `date`, `time`, `plural` (with `offset:` and `=N`), `selectordinal` and `select` are read the way
`intl-messageformat` reads them, apostrophe escapes included; numbers and dates are printed by the formatters above.
Keys get no plural or context suffix, `$t()` and `{{}}` are not processed, and a message that can't be formatted is
shown as written (or passed to `errorHandler`). Rich-text tags stay as text.

It is checked against i18next with i18next-icu on 4,772 scenarios on Apple platforms. The differences: with a boolean
argument the plugin hands back a list of pieces and the port prints the text; and `date` also reads ISO 8601 text.
`measure-unit` covers the same units as the `number` formatter.

Another syntax can be plugged in the same way, by conforming to `MessageFormat`.

## Conformance

`Tests/I18nextTests/ConformanceFixtures.swift` holds 2,226 scenarios, most taken from the i18next test suite (lookup, plurals,
context, namespaces, separators, interpolation, nesting, language hierarchy, store lookup, post-processors; also written for
this port: store writes, `hydrate`, `cloneInstance` and BCP 47 aliases), each with the answer
**i18next 27.2.2 itself gives**. `Scripts/conformance/generate.swift` computes them by running the real i18next inside
JavaScriptCore, so no Node is needed (macOS only):

```sh
swift Scripts/conformance/generate.swift path/to/i18next.js 27.2.2 Tests/I18nextTests/ConformanceFixtures.swift
```

`cases.js` holds only inputs; add a scenario there and regenerate. A known difference is listed, with its reason, in
`ConformanceTests.swift`, and the run fails if one of them starts matching.

ICU MessageFormat has its own scenarios, `cases-icu.js`, run with
[`i18nextICU.min.js`](https://github.com/i18next/i18next-icu) as a plugin:

```sh
swift Scripts/conformance/generate.swift path/to/i18next.js 27.2.2 Tests/I18nextICUTests/ICUFixtures.swift \
    cases-icu.js ICUFixtures path/to/i18nextICU.min.js
```

## Plural rules

`Sources/I18next/CLDRPluralData.swift` is generated from CLDR's `plurals.xml` and `ordinals.xml` (Unicode License v3):

```sh
Scripts/generate-plurals.py --tag release-49
```

The script also writes `Tests/I18nextTests/CLDRPluralSamples.swift`, CLDR's own published samples (~12k), and the
conformance tests run every rule against them. To update, pass a newer tag and run `swift test`.
Compact-notation operands (`c`, `e`) are always 0, as for any plain number.

## BCP 47 aliases

`Sources/I18next/BCP47AliasData.swift` holds the language, region, script and sign-language aliases that
`Intl.getCanonicalLocales` applies (`iw` → `he`, `UK` → `GB`, `840` → `US`, `sgn-US` → `ase`). It is read from the
system's ICU through JavaScriptCore, the same engine the conformance scenarios run i18next in, so the two agree; it
needs macOS to regenerate:

```sh
swift Scripts/generate-bcp47-aliases.swift Sources/I18next/BCP47AliasData.swift
```

Not covered: the values of `-u-` keywords (`-u-ca-islamicc` → `-u-ca-islamic-civil`) and the old grandfathered tags
(`i-klingon`, `en-gb-oed`), which JavaScriptCore rejects anyway. `sgn-BE-FR`, `sgn-BE-NL` and `sgn-CH-DE` become
`sfb`, `vgt` and `sgg` as the CLDR defines; JavaScriptCore's ICU rejects them, so that one scenario is a known
difference.

## Status

Implemented: resource store (`getDataByLanguage` included), language hierarchy (`load`, `supportedLngs`, script
parts, per-language fallbacks, BCP 47 aliases),
CLDR 49 plurals (cardinal for 227 locales, ordinal for 110, generated), context, namespaces, interpolation with
escaping, nesting, `returnObjects`, `joinArrays`, `returnDetails`, custom formats, `postProcess`, `getFixedT` (with
`keyPrefix`), `resolvedLanguage`, `dir`, `hasLoadedNamespace`, async backends, language detection, events,
`saveMissing` with `missingKeyHandler` / backend `create`, `missingInterpolationHandler`, `returnNull`,
`returnedObjectHandler`, `missingKeyNoValueFallbackToKey`, `useRawValueToEscape`, `hydrate`, `cloneInstance`
(shared or forked store), and conformance with i18next 27.2.2 (2,226 scenarios, 4 known differences).

Also: the `I18nextFormatters` product (`number`, `currency`, `datetime`, `relativetime`, `list`), and `messageFormat`
(i18next's `i18nFormat`) with the `I18nextICU` product.

Not ported: the `-u-` keyword aliases of BCP 47 tags.

Not ported, by design: `overloadTranslationOptionHandler` turns `t("key", "default")`-style positional arguments into
an options object; `t` takes a typed `TranslationOptions`, so there is nothing to interpret (an extension can add the
short form). `alwaysFormat` has no equivalent: i18next's own formatter returns the value untouched when no format is named.
