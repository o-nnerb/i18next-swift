# Third-party notices

## i18next

This package is a Swift port of [i18next](https://github.com/i18next/i18next), released under the MIT License
(see `LICENSE`, which keeps the original copyright notice).

## Unicode CLDR plural and alias data

`Sources/I18next/CLDRPluralData.swift` and `Tests/I18nextTests/CLDRPluralSamples.swift` are generated from the
Unicode CLDR files `common/supplemental/plurals.xml` and `ordinals.xml` (CLDR 49) by `Scripts/generate-plurals.py`.

`Sources/I18next/BCP47AliasData.swift` holds the CLDR language, region and script aliases
(`common/supplemental/supplementalMetadata.xml`) as the ICU of the machine running
`Scripts/generate-bcp47-aliases.swift` exposes them through `Intl.getCanonicalLocales`.

The `CLDR*Data.swift` files of `Sources/I18nextFormatters` (units, compact names, list patterns and relative times) hold
CLDR data read from the ICU of macOS by `Scripts/generate-formatter-data.swift`.

COPYRIGHT AND PERMISSION NOTICE

Copyright © 1991-2025 Unicode, Inc.

NOTICE TO USER: Carefully read the following legal agreement. BY
DOWNLOADING, INSTALLING, COPYING OR OTHERWISE USING DATA FILES, AND/OR
SOFTWARE, YOU UNEQUIVOCALLY ACCEPT, AND AGREE TO BE BOUND BY, ALL OF THE
TERMS AND CONDITIONS OF THIS AGREEMENT. IF YOU DO NOT AGREE, DO NOT
DOWNLOAD, INSTALL, COPY, DISTRIBUTE OR USE THE DATA FILES OR SOFTWARE.

Permission is hereby granted, free of charge, to any person obtaining a
copy of data files and any associated documentation (the "Data Files") or
software and any associated documentation (the "Software") to deal in the
Data Files or Software without restriction, including without limitation
the rights to use, copy, modify, merge, publish, distribute, and/or sell
copies of the Data Files or Software, and to permit persons to whom the
Data Files or Software are furnished to do so, provided that either (a)
this copyright and permission notice appear with all copies of the Data
Files or Software, or (b) this copyright and permission notice appear in
associated Documentation.

THE DATA FILES AND SOFTWARE ARE PROVIDED "AS IS", WITHOUT WARRANTY OF ANY
KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT OF
THIRD PARTY RIGHTS.

IN NO EVENT SHALL THE COPYRIGHT HOLDER OR HOLDERS INCLUDED IN THIS NOTICE
BE LIABLE FOR ANY CLAIM, OR ANY SPECIAL INDIRECT OR CONSEQUENTIAL DAMAGES,
OR ANY DAMAGES WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS,
WHETHER IN AN ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION,
ARISING OUT OF OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THE DATA
FILES OR SOFTWARE.

Except as contained in this notice, the name of a copyright holder shall
not be used in advertising or otherwise to promote the sale, use or other
dealings in these Data Files or Software without prior written
authorization of the copyright holder.

SPDX-License-Identifier: Unicode-3.0

## Unicode CLDR list and relative time patterns

`Sources/I18nextFormatters/CLDRListPatternData.swift` holds the patterns `Intl.ListFormat` joins `unit` lists with, and
`CLDRRelativeTimeData.swift` the phrases of `Intl.RelativeTimeFormat` for 48 locales. They
are Unicode CLDR data as shipped in the ICU of macOS, read out by `Scripts/generate-formatter-data.swift`, and are
under the same Unicode license and copyright notice as the plural data above (Copyright © 1991-2025 Unicode, Inc.).
