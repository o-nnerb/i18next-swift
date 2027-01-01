# Differences from Intl

Where the output is not what i18next prints in a browser, and what each platform can format.

## Overview

The behavior was checked against i18next 27.2.2 on thousands of values (13,043 scenarios, on Apple platforms), and these
are the known gaps:

- Numbers: `day`, `week`, `month`, `year`, `percent`, `mile-scandinavian`, `millisecond`, `microsecond` and
  `nanosecond`, and the names of `compactDisplay: long`, come from tables read out of the ICU on macOS
  (`CLDRUnitData`, `CLDRCompactData`), so they work on every platform. The other units go through Foundation's
  `Measurement`, which has none for `mile-per-gallon` or compounds such as `kilometer-per-day`; those are left as
  written. The rest (length, mass, volume, temperature, speed, information storage, `second` to `hour`, …) match
  `Intl`, and need Apple platforms: elsewhere Foundation has no `Measurement.FormatStyle`, and they too are left as
  written.
- A negative compact amount in Hebrew has its invisible direction marks in another order.
- Dates: a JavaScript number is milliseconds since the epoch, as in i18next. Text is also read as an ISO 8601 date,
  which JSON has no type for. `UTC`, `GMT` and `Etc/UTC` are one zone named "UTC", as in `Intl`; other zone names
  (`timeZoneName`, `timeStyle: full`) are Foundation's, and matched `Intl` in every fixture on this macOS.
- A 24-hour `timeStyle: medium` asked for in Korean (`hour12: false` or `hourCycle: h23`) pads a one-digit hour, which
  `Intl` doesn't.
- Relative times are phrased from a table (`CLDRRelativeTimeData`) of what `Intl.RelativeTimeFormat` prints, so
  fractions ("in 2.5 days"), quarters and `numeric: auto` work on every platform. It covers 48 locales: Arabic,
  Bengali, Bulgarian, Catalan, Chinese (Simplified, Traditional, Hong Kong), Croatian, Czech, Danish, Dutch, English
  (AU, GB, IN), Finnish, French (CA), German, Greek, Hebrew, Hindi, Hungarian, Indonesian, Italian, Japanese, Korean,
  Malay, Norwegian (`nb`, `no`), Persian, Polish, Portuguese (PT), Romanian, Russian, Serbian, Slovak, Slovenian,
  Spanish (419, MX, US), Swedish, Thai, Turkish, Ukrainian and Vietnamese. Another region of those languages reads its
  language's phrases (Argentine Spanish reads `es-419`'s), which `Intl` words slightly differently for some regions.
  For any other locale, Apple platforms use `RelativeDateTimeFormatter`, which takes whole numbers only and has no
  `quarter` unit; elsewhere (swift-corelibs-foundation has no such formatter) the value is left as it is.
- Lists: `unit` lists come from a table of patterns (`CLDRListPatternData`, all locales) read out of the ICU on macOS, so
  they work on every platform; their items must be strings.

Results can differ between platforms and OS
releases wherever their ICU data does.
