# Formatting values

The five formats, and where their options come from.

## The formats

A format is named in the template, after the variable:

| Template | Value |
|---|---|
| `{{value, number(minimumFractionDigits: 2)}}` | A number |
| `{{price, currency(EUR)}}` | A number |
| `{{when, datetime(dateStyle: long)}}` | Milliseconds since the epoch, or ISO 8601 text |
| `{{n, relativetime(day)}}` | A number of units, negative for the past |
| `{{names, list}}` | An array |

A value a formatter can't handle is left as it was, as in i18next.

## Options

A format takes its options, last one winning, from the template (`number(minimumFractionDigits: 2; style: percent)`),
from the variables of the call, and from a per-variable `formatParams` entry, which can also set the `locale`:

```swift
i18n.t("price", .init(variables: [
    "amount": 1234.5,
    "formatParams": ["amount": ["currency": "EUR", "locale": "de-DE"]],
]))
```

The options are `Intl`'s: `minimumFractionDigits`, `maximumFractionDigits`, `minimumIntegerDigits`,
`minimumSignificantDigits`, `maximumSignificantDigits`, `useGrouping`, `signDisplay`, `notation`, `compactDisplay`, `roundingMode`, `style`,
`currency`, `currencySign`, `currencyDisplay`, `unit` and `unitDisplay` for numbers; `dateStyle`, `timeStyle`, `timeZone`,
`timeZoneName`, `hour12`, `hourCycle` and the component options (`dayPeriod` included) for dates; `numeric`, `style` and
`range` for relative times; `type` and `style` for lists.
