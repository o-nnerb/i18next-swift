# Getting started

Add the package, create an instance, and translate.

## Add the package

Add the dependency and the products you use to your `Package.swift`. The package needs Swift 6.4.

```swift
dependencies: [
    .package(url: "https://github.com/o-nnerb/i18next-swift.git", from: "27.0.0")
],
targets: [
    .target(
        name: "YourTarget",
        dependencies: [
            .product(name: "I18next", package: "i18next-swift"),
        ]
    )
]
```

`I18next` is the core. `I18nextHTTP`, `I18nextFormatters` and `I18nextICU` are separate products, so you only build
what you use.

## Create an instance

Configure ``I18next`` through its ``I18next/Options``. Resources are nested JSON, keyed by language and namespace:

```swift
let i18n = I18next { options in
    options.lng = "pt-BR"
    options.fallbackLng = ["en"]
    options.resources = [
        "en": ["translation": [
            "hello": "Hello",
            "greeting": "Hi {{name}}!",
            "item_one": "{{count}} item",
            "item_other": "{{count}} items",
        ]],
        "pt": ["translation": ["hello": "Olá"]],
    ]
}
```

## Translate

```swift
i18n.t("hello")                                              // "Olá"
i18n.t("greeting", .init(variables: ["name": "Ana"]))        // "Hi Ana!" (from `en`)
i18n.t("item", .init(count: 3))                              // "3 items"
```

`t` is synchronous and can be called from any thread.

## Next steps

- <doc:Keys-and-Lookup>: fallbacks, namespaces, context, arrays.
- <doc:Plurals>: one key per CLDR category.
- <doc:Interpolation>: variables, nesting, formats.
- <doc:Loading-Resources>: read translations from files or a server.
