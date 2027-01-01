# ``I18nextFormatters``

The formatters i18next ships (`number`, `currency`, `datetime`, `relativetime`, `list`), backed by Foundation.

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

`I18next` keeps formatting out of its core so that it needs nothing beyond `FoundationEssentials`. This module adds the
formatters on top, using the system's `FormatStyle`, `Measurement`, `DateFormatter` and `RelativeDateTimeFormatter`. It links the full
Foundation on Linux, which the core does not.

```swift
import I18nextFormatters

let i18n = I18next { options in
    options.lng = "pt-BR"
    options.formats = BuiltInFormats.all
    options.resources = ["pt-BR": ["translation": [
        "price": "Total: {{amount, currency(BRL)}}",
        "when": "Em {{date, datetime(dateStyle: long)}}",
        "ago": "{{n, relativetime(day)}}",
        "team": "{{names, list}}",
    ]]]
}

i18n.t("price", .init(variables: ["amount": 1234.5]))        // "Total: R$ 1.234,50"
i18n.t("ago", .init(variables: ["n": -3]))                   // "há 3 dias"
```

Or add them to an instance you already have with ``I18next/I18next/addBuiltInFormats()``.

## Topics

### Essentials

- <doc:Formatting-Values>
- <doc:Differences-from-Intl>
- ``BuiltInFormats``
