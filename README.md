# i18next-swift

[![Swift versions](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fo-nnerb%2Fi18next-swift%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/o-nnerb/i18next-swift)
[![Platforms](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fo-nnerb%2Fi18next-swift%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/o-nnerb/i18next-swift)
[![CI](https://github.com/o-nnerb/i18next-swift/actions/workflows/swift-ci.yaml/badge.svg)](https://github.com/o-nnerb/i18next-swift/actions/workflows/swift-ci.yaml)

A from-scratch Swift port of [i18next](https://github.com/i18next/i18next). Swift 6.4, language mode 6, `defaultIsolation(nil)`.

Reads the i18next v4 JSON format (`key_one` / `key_other`, `key_ordinal_one`, `key_context`, `ns:key`, `{{var}}`, `$t(key)`).

## Documentation

| Product | What it does |
|---|---|
| [`I18next`](https://swiftpackageindex.com/o-nnerb/i18next-swift/documentation/i18next) | Lookup, plurals, context, interpolation, backends |
| [`I18nextHTTP`](https://swiftpackageindex.com/o-nnerb/i18next-swift/documentation/i18nexthttp) | Loads translation bundles from a server |
| [`I18nextFormatters`](https://swiftpackageindex.com/o-nnerb/i18next-swift/documentation/i18nextformatters) | `number`, `currency`, `datetime`, `relativetime`, `list` |
| [`I18nextICU`](https://swiftpackageindex.com/o-nnerb/i18next-swift/documentation/i18nexticu) | ICU MessageFormat, as `i18next-icu` does |

Start with [Getting started](https://swiftpackageindex.com/o-nnerb/i18next-swift/documentation/i18next/getting-started). If you already use i18next, read
[Coming from i18next](https://swiftpackageindex.com/o-nnerb/i18next-swift/documentation/i18next/coming-from-i18next).

## Usage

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
    .package(url: "https://github.com/o-nnerb/i18next-swift.git", from: "27.0.0")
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

## Requirements

Swift 6.4.

| | |
|---|---|
| Platforms | macOS 12, iOS 15, tvOS 15, watchOS 9, visionOS 1, Linux, Windows |
| Foundation | `FoundationEssentials` where it exists; the system `Foundation` on Apple SDKs (only `JSONValue` and `FileSystemBackend` import it) |
| Dependencies | [swift-async-stream](https://github.com/o-nnerb/swift-async-stream) for `Lock` and `AsyncSemaphore` (internal import); `I18nextHTTP` also pulls [request-dl-nio](https://github.com/request-dl/request-dl-nio); `I18nextFormatters` and `I18nextICU` use Foundation (the full one on Linux) |

## Loading from a server

```swift
options.backend = try HTTPBackend(
    baseURL: "https://cdn.example.com/app",
    loadPath: "locales/{{lng}}/{{ns}}.json"
)
```

`HTTPBackend` is in the `I18nextHTTP` product. The core ships `InMemoryBackend` and `FileSystemBackend`, and any other
source is a `Backend`, which only has to implement `read(language:namespace:)`. See
[Loading resources](https://swiftpackageindex.com/o-nnerb/i18next-swift/documentation/i18next/loading-resources).

## Formatting

```swift
// import I18nextFormatters
options.formats = BuiltInFormats.all
// "Total: {{amount, currency(EUR)}}"  →  "Total: €1,234.50"
```

The output was checked against i18next on 13,043 values on Apple platforms. What differs, and what each platform can
format, is listed in [Differences from Intl](https://swiftpackageindex.com/o-nnerb/i18next-swift/documentation/i18nextformatters/differences-from-intl).

## ICU MessageFormat

```swift
// import I18nextICU
options.messageFormat = ICUMessageFormat()
// "{count, plural, =0 {No files} one {# file} other {# files}}"  →  "1,500 files"
```

## Conformance

The behaviour is compared with i18next 27.2.2 itself: 2,226 scenarios, 4 known differences. ICU MessageFormat has
4,772 scenarios of its own against `i18next-icu`. Plural rules are CLDR 49 (cardinal for 227 locales, ordinal for 110).

## Contributing

[CONTRIBUTING.md](CONTRIBUTING.md) explains how to run the tests and regenerate the fixtures and the CLDR tables.

## License

MIT, see [LICENSE](LICENSE). The generated CLDR data is under the Unicode License v3, see
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
