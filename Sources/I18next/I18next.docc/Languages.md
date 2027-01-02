# Languages

Detect the device's language, change it, and find out which one is in use.

## Detection

Set ``I18next/Options/languageDetector`` and leave ``I18next/Options/lng`` unset. ``I18next/initialize()`` asks the
detector for candidates, in priority order, and takes the first that ``I18next/Options/supportedLngs`` allows. If none
is, it narrows a candidate to its supported language part (`pt-BR` → `pt`), and finally uses the first fallback.

```swift
let i18n = I18next { options in
    options.fallbackLng = ["en"]
    options.supportedLngs = ["en", "pt", "fr"]
    options.languageDetector = SystemLanguageDetector()
    options.backend = FileSystemBackend(directory: localesPath)
}
await i18n.initialize()
```

``SystemLanguageDetector`` reads the user's preferred languages on Apple platforms, and `LANGUAGE`, `LC_ALL`,
`LC_MESSAGES` and `LANG` elsewhere. Write your own by conforming to ``LanguageDetector``; its
``LanguageDetector/cacheUserLanguage(_:)`` is called so you can remember the language: by
``I18next/initialize()``, and every time ``I18next/changeLanguage(_:)`` or ``I18next/setLanguage(_:)`` applies one,
also when it comes from ``I18next/Options/lng``. As in i18next, that includes `cimode`, so skip it if you persist
the value.

``I18next/changeLanguage(_:)`` with `nil` detects again. Without a detector it changes nothing, as in i18next. A
detector that finds nothing gives the first fallback, and without one the language stays as it is.

With ``I18next/Options/nonExplicitSupportedLngs``, a regional variant such as `de-AT` is accepted when `de` is
supported.

## Resolved language and direction

``I18next/resolvedLanguage`` is the first language in the hierarchy that has translations, which is the one to mark in a
language picker: with `pt-BR` active and only `pt` loaded it is `pt`. ``I18next/dir(_:)`` tells whether to lay out right
to left:

```swift
i18n.dir("ar-EG")   // .rtl
i18n.dir()          // the resolved language's direction
```

## Changing the language

``I18next/setLanguage(_:)`` switches immediately. When resources come from a backend, use
``I18next/changeLanguage(_:)`` instead, which loads first and applies afterwards. See <doc:Loading-Resources>.

``I18next/changeLanguage(_:)`` also keeps to ``I18next/Options/supportedLngs``. With `["en", "de"]` supported and
`["en"]` as fallback, asking for `de-AT` keeps the region, because its language is supported, while `fr` gives way to
`en`. A language that already has translations is kept either way, and ``I18next/setLanguage(_:)`` takes any language
as it is.
