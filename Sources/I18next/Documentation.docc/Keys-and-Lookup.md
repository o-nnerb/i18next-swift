# Keys and lookup

How a key is found: languages, namespaces, context, and what `t` can return besides a string.

## Languages

`t` looks the key up in the active language, then in its language part (`pt-BR`, then `pt`), then in
the fallbacks. ``I18next/Options/fallbackLng`` is off until you set it, as in i18next 27. It takes a list, or one list
per language through ``FallbackLanguages/perLanguage(_:)``:

```swift
options.fallbackLng = .perLanguage(["pt": ["es", "en"], "default": ["en"]])
```

``I18next/Options/load`` narrows the variants that are searched and loaded, and ``I18next/Options/supportedLngs``
restricts which languages are resolved at all.

## Missing keys

A key that can't be found comes back as written, or as ``TranslationOptions/defaultValue`` if you give one. An empty
string counts as missing (``I18next/Options/returnEmptyString``). Pass several keys to use the first one that
resolves, and ``I18next/exists(_:_:)`` to ask without translating:

```swift
i18n.t("missing", .init(defaultValue: "Not found"))     // "Not found"
i18n.t(["error.404", "error.generic"])
i18n.exists("error.404")
```

To be told about the keys that are missing, see <doc:Events-and-Missing-Keys>.

## Namespaces

Use `ns:key`, or pass ``TranslationOptions/ns``:

```swift
i18n.t("common:ok")
i18n.t("ok", .init(ns: ["common"]))
```

``I18next/setDefaultNamespace(_:)-(String)`` changes the namespaces `t` searches without a `ns:` prefix.
``I18next/hasLoadedNamespace(_:lng:)`` says whether a namespace is ready: always for an instance without a backend,
and for one with a backend once ``I18next/initialize()`` has run and the namespace's load has finished, successfully or
not. A namespace that was never requested is not ready. `saveMissing` skips keys of namespaces that aren't ready,
since they may exist.

## Context

``TranslationOptions/context`` selects a `key_context` variant and falls back to the plain key:

```swift
// "friend": "A friend", "friend_male": "A boyfriend"
i18n.t("friend", .init(context: "male"))      // "A boyfriend"
i18n.t("friend", .init(context: "other"))     // "A friend"
```

## Arrays and objects

`t` returns text. Use ``I18next/object(_:_:)`` for a resource that holds an array or an object: it returns the
structure with every leaf translated. ``TranslationOptions/joinArrays`` makes `t` join an array into one string, and
``I18next/details(_:_:)`` reports which key, language and namespace a result came from.

```swift
// "steps": ["Open {{app}}", "Sign in"]
i18n.object("steps", .init(variables: ["app": "Mail"]))   // ["Open Mail", "Sign in"]
i18n.t("steps", .init(variables: ["app": "Mail"], joinArrays: " → "))
```

A name inside an object that holds the namespace separator is split there together with the path before it: `a:obj`
inside `x` is looked up as `obj` in the namespace `x.a`, as in i18next. When it leads back to an object being translated, where i18next overflows its stack, the name keeps its text.

``I18next/Options/returnedObjectHandler`` takes over when `t` reaches an object or array and `returnObjects` is off:
it gets the key, the value and the call's options, and whatever it returns is the result. By default `null` in the
resources counts as missing; ``I18next/Options/returnNull`` keeps it (`t` then gives an empty string and
``I18next/object(_:_:)`` gives `null`).

## Scoping a translate function

``I18next/getFixedT(lng:ns:keyPrefix:lngs:)`` binds a language, namespaces and a key prefix, so a screen can write
short keys. A call can still override each of them; `keyPrefix: ""` switches the prefix off for one call.

```swift
// "settings": { "title": "Settings", "language": "Language" }
let t = i18n.getFixedT(keyPrefix: "settings")
t("title")                          // "Settings"
t(["missing", "language"])          // "Language"
```
