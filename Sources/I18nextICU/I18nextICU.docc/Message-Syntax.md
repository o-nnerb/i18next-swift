# Message syntax

The ICU MessageFormat arguments and number skeletons that are understood.

## Arguments

| Argument | Shows |
|---|---|
| `{name}` | The variable |
| `{n, number}`, `{n, number, integer}`, `{n, number, percent}` | A number |
| `{n, number, ::currency/EUR}` | A number skeleton (see below) |
| `{d, date}`, `{d, date, long}`, `{d, date, ::yMMMd}` | A date, from milliseconds since 1970 or ISO 8601 text |
| `{d, time}`, `{d, time, short}` | A time |
| `{n, plural, offset:1 =0 {…} one {…} other {…}}` | A form by CLDR plural category; `#` is the number less the offset |
| `{n, selectordinal, …}` | The same, by ordinal category |
| `{g, select, female {…} other {…}}` | A form by value |

An apostrophe before `{`, `}`, `<`, `>` (or `#` in a plural) starts literal text, ended by the next one; `''` is an
apostrophe. Rich-text tags are not supported and stay as text.

A number skeleton takes `percent`, `%x100`, `currency/XXX`, `measure-unit/TYPE-UNIT`, `unit-width-*`,
`compact-short`, `compact-long`, `scientific`, `engineering`, `notation-simple`, `E0` and `EE0`, `group-off`, `scale/N`, the `sign-*`
words (accounting ones included), `rounding-mode-*`, `integer-width/*000`, `precision-integer`, `.00##`, `.00*`,
`@@#`, `@@+` and their short forms. They are read as `intl-messageformat` reads them, so `unit-width-short` shows a
currency's code and `unit-width-iso-code` its symbol.

A unit the `number` formatter of `I18nextFormatters` can't write is an error: it covers `duration-day`, `-week`,
`-month`, `-year` and `concentr-percent` everywhere, and the units Foundation has on Apple platforms. Other words are
ignored, as `intl-messageformat` does.

## Errors

A message that can't be parsed, or lacks a variable, is shown as written. Pass `errorHandler` to show something else:

```swift
options.messageFormat = ICUMessageFormat { error, message, context in
    print("\(context.key): \(error)")
    return message
}
```
