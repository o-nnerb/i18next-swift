# Interpolation and formatting

Put values into a translation, nest one translation in another, and transform the result.

## Variables

Variables are HTML-escaped by default (`& < > " '`). Use `{{- name}}` in the template, or
``TranslationOptions/escapeValue``, to insert a value as is.

Values you substitute are never scanned again: a variable containing `{{x}}` or `$t(y)` is inserted literally.

Nest other translations with `$t(key)`, optionally with options:

```json
{ "ref": "See $t(hello) and $t(greeting, {\"name\": \"Ann\"})" }
```

## Variables you didn't pass

A variable without a value stays as `{{name}}` (``InterpolationOptions/skipOnVariables``). To decide what goes there,
give ``I18next/Options/missingInterpolationHandler`` (or ``TranslationOptions/missingInterpolationHandler`` for one
call). It receives an ``I18next/MissingInterpolation`` and returns the text, which is escaped like any value; `nil`
means empty.

```swift
options.missingInterpolationHandler = { missing in "[\(missing.expression)]" }
// "Hello {{name}}" → "Hello [name]"
```

``InterpolationOptions/useRawValueToEscape`` limits escaping to string values: an array or object is inserted as its
text, untouched.

## Custom formats

`{{value, name(arg: x)}}` calls a formatter you register. It gets the value and a context with the language and every
option that applies (the template's arguments, the call's variables, and `formatParams`):

```swift
i18n.addFormat("uppercase") { value, _ in .string(value.interpolationString.uppercased()) }
```

The `I18nextFormatters` product provides the ones i18next ships: `number`, `currency`, `datetime`, `relativetime` and
`list`.

## Post-processing

A post-processor transforms a finished translation: after interpolation and nesting, once per `t` call. Register it by
name and list the names to apply, on the instance or per call (a call's list replaces the instance's; `[]` applies
none). Returning `nil` keeps the text, and a name that isn't registered is skipped.

```swift
let i18n = I18next { options in
    options.lng = "en"
    options.resources = ["en": ["translation": ["hello": "Hello"]]]
    options.postProcessors["uppercase"] = { value, _ in value.uppercased() }
    options.postProcessors["tag"] = { value, context in "\(value) (\(context.language ?? "?"))" }
}
i18n.t("hello", .init(postProcess: ["uppercase", "tag"]))   // "HELLO (en)"
i18n.addPostProcessor("bang") { value, _ in value + "!" }   // also possible after creation
```

The processor receives an ``I18next/PostProcessContext``: the keys, the language, the call's options (your variables
are in ``TranslationOptions/variables``) and where the text was found. A text with nested `$t(...)` is processed as a
whole, and an object returned by ``I18next/object(_:_:)`` is processed leaf by leaf. Unlike i18next, `usedKey`, `usedLng`
and `usedNS` are always provided, so there is no `postProcessPassResolved` switch.

## Another message syntax

``I18next/Options/messageFormat`` replaces interpolation and nesting with a ``MessageFormat``, as i18next's
`i18nFormat` plugins do. The `I18nextICU` product is one, for ICU MessageFormat.
