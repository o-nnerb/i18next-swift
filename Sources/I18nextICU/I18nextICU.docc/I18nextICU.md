# ``I18nextICU``

ICU MessageFormat in place of i18next's interpolation.

@Metadata {

    @PageColor(blue)

    @Available(macOS, introduced: "12.0")
    @Available(iOS, introduced: "15.0")
    @Available(tvOS, introduced: "15.0")
    @Available(watchOS, introduced: "9.0")
    @Available(visionOS, introduced: "1.0")
    @Available("Swift", introduced: "6.4")

    @SupportedLanguage(swift)
}

## Overview

Set ``ICUMessageFormat`` as the instance's message format, and write the resources in ICU syntax:

```swift
import I18next
import I18nextICU

var options = I18next.Options()
options.lng = "en"
options.messageFormat = ICUMessageFormat()
options.resources = [
    "en": [
        "translation": [
            "files": "{count, plural, =0 {No files} one {# file} other {# files}} in {folder}",
            "rank": "{place, selectordinal, one {#st} two {#nd} few {#rd} other {#th}}",
            "shared": "{gender, select, female {her file} male {his file} other {their file}}",
        ]
    ]
]

let i18n = I18next(options)
i18n.t("files", .init(count: 1500, variables: ["folder": "Home"]))  // "1,500 files in Home"
```

It follows the [i18next-icu](https://github.com/i18next/i18next-icu) plugin and the `intl-messageformat` library it
is built on, and is checked against both on Apple platforms. Two things differ: with a boolean argument the plugin
hands back a list of pieces and this module prints the text, and `date` also reads ISO 8601 text.

### What changes with a message format

- A key is looked up exactly as written: no `_one` or `_male` suffixes. The message chooses the form.
- `{{value}}`, `$t(…)` and `skipInterpolation` have no effect.
- Objects and arrays are returned as stored.
- `interpolation.escapeValue` doesn't apply. Use `ICUMessageFormat(escapeVariables: true)` to HTML-escape the strings in the variables, lists included. `i18next-icu` leaves lists as they are.
- Post-processors still run.

## Topics

### Essentials

- <doc:Message-Syntax>
- ``ICUMessageFormat``

### Errors

- ``ICUMessageError``
