# Contributing

## Building and testing

```sh
swift build
swift test
```

The sources are formatted with the `.swift-format` file in the root, and CI checks it together with the license header
of each file. `main` takes pull requests only, squash-merged, with signed commits.

The documentation is in the `Documentation.docc` folder of each target, and its module list in `.spi.yml`.

## Conformance

`Tests/I18nextTests/ConformanceFixtures.swift` holds 2,226 scenarios, most taken from the i18next test suite (lookup, plurals,
context, namespaces, separators, interpolation, nesting, language hierarchy, store lookup, post-processors; also written for
this port: store writes, `hydrate`, `cloneInstance` and BCP 47 aliases), each with the answer
**i18next 27.2.2 itself gives**. `Scripts/conformance/generate.swift` computes them by running the real i18next inside
JavaScriptCore, so no Node is needed (macOS only):

```sh
swift Scripts/conformance/generate.swift path/to/i18next.js 27.2.2 Tests/I18nextTests/ConformanceFixtures.swift
```

`cases.js` holds only inputs; add a scenario there and regenerate. A known difference is listed, with its reason, in
`ConformanceTests.swift`, and the run fails if one of them starts matching.

ICU MessageFormat has its own scenarios, `cases-icu.js`, run with
[`i18nextICU.min.js`](https://github.com/i18next/i18next-icu) as a plugin:

```sh
swift Scripts/conformance/generate.swift path/to/i18next.js 27.2.2 Tests/I18nextICUTests/ICUFixtures.swift \
    cases-icu.js ICUFixtures path/to/i18nextICU.min.js
```

The formatter scenarios work the same way, with `cases-formatters.js`:

```sh
swift Scripts/conformance/generate.swift path/to/i18next.js 27.2.2 \
    Tests/I18nextFormattersTests/FormatterFixtures.swift cases-formatters.js FormatterFixtures
```

## Formatter data

The tables of `I18nextFormatters` (units, compact names, list patterns, relative times) are read out of the ICU of
macOS:

```sh
swift Scripts/generate-formatter-data.swift
```

## Plural rules

`Sources/I18next/CLDRPluralData.swift` is generated from CLDR's `plurals.xml` and `ordinals.xml` (Unicode License v3):

```sh
Scripts/generate-plurals.py --tag release-49
```

The script also writes `Tests/I18nextTests/CLDRPluralSamples.swift`, CLDR's own published samples (~12k), and the
conformance tests run every rule against them. To update, pass a newer tag and run `swift test`.
Compact-notation operands (`c`, `e`) are always 0, as for any plain number.

## Automatic updates

`.github/workflows/update-data.yaml` runs monthly and opens a pull request when a new CLDR release changes the plural
rules or their samples, or when the ICU of the `xcode-27` runner gives different formatter or alias data. The ICU job does
nothing while the runner's macOS is older than the one recorded in the generated files.

## BCP 47 aliases

`Sources/I18next/BCP47AliasData.swift` holds the language, region, script and sign-language aliases that
`Intl.getCanonicalLocales` applies (`iw` → `he`, `UK` → `GB`, `840` → `US`, `sgn-US` → `ase`). It is read from the
system's ICU through JavaScriptCore, the same engine the conformance scenarios run i18next in, so the two agree; it
needs macOS to regenerate:

```sh
swift Scripts/generate-bcp47-aliases.swift Sources/I18next/BCP47AliasData.swift
```

Not covered: the values of `-u-` keywords (`-u-ca-islamicc` → `-u-ca-islamic-civil`) and the old grandfathered tags
(`i-klingon`, `en-gb-oed`), which JavaScriptCore rejects anyway. `sgn-BE-FR`, `sgn-BE-NL` and `sgn-CH-DE` become
`sfb`, `vgt` and `sgg` as the CLDR defines; JavaScriptCore's ICU rejects them, so that one scenario is a known
difference.
