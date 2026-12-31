// Scenarios for the built-in formatters, taken from the i18next documentation and test suite
// (test/runtime/i18next.translation.formatting.test.js, MIT, Copyright (c) 2011-present i18next).
// Inputs only: the harness records what i18next 27.2.2 answers, using this machine's ICU (Intl).

function formatSuite(name, locales, templates, variables) {
    locales.forEach(function (lng) {
        var resources = {};
        resources[lng] = { translation: {} };
        var tests = [];
        templates.forEach(function (template, index) {
            resources[lng].translation['k' + index] = template;
            variables.forEach(function (vars) { tests.push(['k' + index, vars]); });
        });
        suite(name + '[' + lng + ']', 'i18next.translation.formatting.test.js', { lng: lng, fallbackLng: false, resources: resources }, tests);
    });
}

// Every scenario of a suite carries the suite's whole resource set, so long template lists are cut into suites of six.
function formatSuiteChunked(name, locales, templates, variables) {
    for (var start = 0, part = 1; start < templates.length; start += 6, part += 1) {
        formatSuite(name + '/' + part, locales, templates.slice(start, start + 6), variables);
    }
}

var __someLocales = ['en-US', 'pt-BR', 'de-DE', 'fr-FR', 'ja-JP', 'es-ES', 'ar-EG', 'hi-IN', 'ru-RU'];

// MARK: number

formatSuite('format/number', __someLocales, [
    '{{v, number}}',
    '{{v, number(minimumFractionDigits: 2)}}',
    '{{v, number(maximumFractionDigits: 0)}}',
    '{{v, number(minimumFractionDigits: 1; maximumFractionDigits: 1)}}',
    '{{v, number(minimumIntegerDigits: 6)}}',
    '{{v, number(maximumSignificantDigits: 3)}}',
    '{{v, number(minimumSignificantDigits: 8)}}',
    '{{v, number(useGrouping: false)}}',
    '{{v, number(signDisplay: always)}}',
    '{{v, number(signDisplay: never)}}',
    '{{v, number(signDisplay: exceptZero)}}'
], [{ v: 1234567.891 }, { v: -42.5 }, { v: 0 }, { v: 0.000123 }, { v: 1000 }]);

formatSuite('format/number[percent]', __someLocales, [
    '{{v, number(style: percent)}}',
    '{{v, number(style: percent; minimumFractionDigits: 1)}}',
    '{{v, number(style: percent; maximumFractionDigits: 2)}}'
], [{ v: 0.256 }, { v: 1 }, { v: -0.5 }, { v: 12.3456 }]);

formatSuite('format/number[strings and bad input]', ['en-US', 'de-DE'], [
    '{{v, number}}', '{{v, number(minimumFractionDigits: 200)}}', '{{v, number(style: weird)}}'
], [{ v: '1234.5' }, { v: 'abc' }, { v: true }, { v: 12 }]);

formatSuite('format/number[compact]', ['en-US', 'de-DE', 'ja-JP'], [
    '{{v, number(notation: compact)}}'
], [{ v: 1234 }, { v: 1234567 }, { v: 12 }]);

// style: unit. `unit` is one of ECMA-402's sanctioned units (or `<unit>-per-<unit>`); `unitDisplay` is long, short or narrow.
formatSuiteChunked('format/number[unit]', __someLocales, [
    '{{v, number(style: unit; unit: kilometer)}}',
    '{{v, number(style: unit; unit: kilometer; unitDisplay: long)}}',
    '{{v, number(style: unit; unit: kilometer; unitDisplay: narrow)}}',
    '{{v, number(style: unit; unit: kilometer-per-hour)}}',
    '{{v, number(style: unit; unit: kilometer-per-hour; unitDisplay: long)}}',
    '{{v, number(style: unit; unit: meter-per-second; unitDisplay: narrow)}}',
    '{{v, number(style: unit; unit: celsius; unitDisplay: long)}}',
    '{{v, number(style: unit; unit: fahrenheit)}}',
    '{{v, number(style: unit; unit: liter; unitDisplay: long)}}',
    '{{v, number(style: unit; unit: megabyte)}}',
    '{{v, number(style: unit; unit: gigabyte; unitDisplay: long)}}',
    '{{v, number(style: unit; unit: byte; unitDisplay: narrow)}}',
    '{{v, number(style: unit; unit: kilogram; unitDisplay: long)}}',
    '{{v, number(style: unit; unit: mile)}}',
    '{{v, number(style: unit; unit: foot; unitDisplay: narrow)}}',
    '{{v, number(style: unit; unit: degree)}}',
    '{{v, number(style: unit; unit: hour; unitDisplay: long)}}',
    '{{v, number(style: unit; unit: minute)}}',
    '{{v, number(style: unit; unit: second; unitDisplay: narrow)}}',
    '{{v, number(style: unit; unit: kilometer; minimumFractionDigits: 2)}}',
    '{{v, number(style: unit; unit: kilometer; maximumFractionDigits: 0; unitDisplay: long)}}',
    '{{v, number(style: unit; unit: kilometer; signDisplay: always)}}',
    '{{v, number(style: unit; unit: kilometer; useGrouping: false)}}'
], [{ v: 1 }, { v: 2.5 }, { v: -16 }, { v: 1234.5 }, { v: 0 }]);

formatSuiteChunked('format/number[unit, other units]', __someLocales, [
    'acre', 'hectare', 'gram', 'mile-per-hour', 'gallon', 'yard', 'inch', 'terabit',
    'petabyte', 'ounce', 'pound', 'milliliter', 'centimeter', 'kilobit', 'meter', 'millimeter', 'kilobyte', 'megabit',
    'gigabit', 'terabyte', 'fluid-ounce', 'stone', 'bit'
].map(function (unit) { return '{{v, number(style: unit; unit: ' + unit + '; unitDisplay: long)}} {{v, number(style: unit; unit: ' + unit + ')}}'; }), [{ v: 1 }, { v: 2.5 }]);

// What Foundation can't format (documented in the tests): a sample is enough to keep the difference visible.
formatSuiteChunked('format/number[unit, unsupported]', ['en-US', 'de-DE'], [
    'day', 'week', 'month', 'year', 'percent', 'mile-per-gallon', 'kilometer-per-day', 'mile-scandinavian', 'millisecond',
    'microsecond', 'nanosecond'
].map(function (unit) { return '{{v, number(style: unit; unit: ' + unit + '; unitDisplay: long)}}'; }), [{ v: 2.5 }]);

formatSuiteChunked('format/number[unit, bad input]', ['en-US', 'de-DE'], [
    '{{v, number(style: unit)}}',
    '{{v, number(style: unit; unit: parsec)}}',
    '{{v, number(style: unit; unit: kilometer; unitDisplay: huge)}}',
    '{{v, number(style: unit; unit: kilometer-per-)}}',
    '{{v, number(unit: kilometer)}}',
    '{{v, number(style: unit; unit: Kilometer)}}'
], [{ v: 3 }, { v: 'abc' }]);

// MARK: currency

formatSuite('format/currency', __someLocales, [
    '{{v, currency(USD)}}',
    '{{v, currency(EUR)}}',
    '{{v, currency(JPY)}}',
    '{{v, currency(currency: BRL)}}',
    '{{v, currency(currency: EUR; currencyDisplay: code)}}',
    '{{v, currency(currency: EUR; currencyDisplay: name)}}',
    '{{v, currency(currency: USD; currencyDisplay: narrowSymbol)}}',
    '{{v, currency(currency: USD; minimumFractionDigits: 0; maximumFractionDigits: 0)}}',
    '{{v, currency(currency: USD; signDisplay: always)}}',
    '{{v, currency}}'
], [{ v: 1234567.891 }, { v: -42.5 }, { v: 0 }, { v: 5 }]);

formatSuite('format/currency[formatParams]', ['en-US'], [
    '{{amount, currency}}', '{{amount, currency}} / {{other, currency(USD)}}'
], [{ amount: 1234.5, other: 2, formatParams: { amount: { currency: 'EUR', locale: 'de-DE' }, other: { locale: 'fr-FR' } } },
    { amount: 1234.5, formatParams: { amount: { currency: 'JPY' } } },
    { amount: 1234.5, currency: 'GBP' }]);

// MARK: datetime (1_700_000_000_000 ms is 2023-11-14T22:13:20Z; fixed zone so the result doesn't depend on this machine)

var __when = 1700000000000;
var __zone = 'timeZone: UTC';

formatSuite('format/datetime', ['en-US', 'pt-BR', 'de-DE', 'fr-FR', 'ja-JP', 'es-ES'], [
    '{{d, datetime(' + __zone + ')}}',
    '{{d, datetime(dateStyle: full; ' + __zone + ')}}',
    '{{d, datetime(dateStyle: long; ' + __zone + ')}}',
    '{{d, datetime(dateStyle: medium; ' + __zone + ')}}',
    '{{d, datetime(dateStyle: short; ' + __zone + ')}}',
    '{{d, datetime(timeStyle: short; ' + __zone + ')}}',
    '{{d, datetime(timeStyle: medium; ' + __zone + ')}}',
    '{{d, datetime(dateStyle: medium; timeStyle: short; ' + __zone + ')}}',
    '{{d, datetime(year: numeric; month: long; day: numeric; ' + __zone + ')}}',
    '{{d, datetime(year: 2-digit; month: 2-digit; day: 2-digit; ' + __zone + ')}}',
    '{{d, datetime(weekday: long; ' + __zone + ')}}',
    '{{d, datetime(weekday: short; month: short; day: numeric; ' + __zone + ')}}',
    '{{d, datetime(month: long; year: numeric; ' + __zone + ')}}',
    '{{d, datetime(hour: numeric; minute: numeric; ' + __zone + ')}}',
    '{{d, datetime(hour: 2-digit; minute: 2-digit; second: 2-digit; hour12: false; ' + __zone + ')}}',
    '{{d, datetime(hour: numeric; minute: numeric; hour12: true; ' + __zone + ')}}',
    '{{d, datetime(hour: numeric; minute: numeric; timeZoneName: short; ' + __zone + ')}}',
    '{{d, datetime(dateStyle: full; timeZone: America/Sao_Paulo)}}',
    '{{d, datetime(dateStyle: short; timeStyle: short; timeZone: Asia/Tokyo)}}'
], [{ d: __when }]);

// Every datetime template pins `timeZone`, so the expected values don't depend on the machine that generated them.
formatSuite('format/datetime[bad input]', ['en-US'], [
    '{{d, datetime(' + __zone + ')}}', '{{d, datetime(dateStyle: long; year: numeric; ' + __zone + ')}}',
    '{{d, datetime(dateStyle: nope; ' + __zone + ')}}'
], [{ d: __when }, { d: 'not a date' }, { d: true }, { d: false }, { d: '1700000000000' }]);

// Time zone names: 1_689_000_000_000 ms is 2023-07-10T14:00:00Z, so the zones with daylight saving are in summer time.
var __summer = 1689000000000;
var __zoneNames = ['short', 'long', 'shortOffset', 'longOffset', 'shortGeneric', 'longGeneric'];
var __zones = ['UTC', 'America/Sao_Paulo', 'America/New_York', 'Asia/Tokyo', 'Europe/Berlin', 'Asia/Kolkata', 'Australia/Sydney'];
var __zoneTemplates = [];
__zoneNames.forEach(function (name) {
    __zones.forEach(function (zone) {
        __zoneTemplates.push('{{d, datetime(hour: numeric; minute: numeric; timeZoneName: ' + name + '; timeZone: ' + zone + ')}}');
    });
});
formatSuiteChunked('format/datetime[timeZoneName]', ['en-US', 'pt-BR', 'de-DE', 'fr-FR', 'ja-JP', 'es-ES'], __zoneTemplates, [{ d: __when }, { d: __summer }]);

formatSuiteChunked('format/datetime[timeStyle with zone]', ['en-US', 'pt-BR', 'de-DE', 'ja-JP'], [
    '{{d, datetime(timeStyle: long; timeZone: UTC)}}',
    '{{d, datetime(timeStyle: full; timeZone: UTC)}}',
    '{{d, datetime(dateStyle: full; timeStyle: full; timeZone: UTC)}}',
    '{{d, datetime(timeStyle: long; timeZone: America/Sao_Paulo)}}',
    '{{d, datetime(timeStyle: full; timeZone: America/New_York)}}',
    '{{d, datetime(dateStyle: long; timeStyle: long; timeZone: Europe/Berlin)}}',
    '{{d, datetime(dateStyle: medium; timeStyle: full; timeZone: Asia/Tokyo)}}',
    '{{d, datetime(year: numeric; month: short; day: numeric; hour: numeric; minute: numeric; timeZoneName: short; timeZone: America/New_York)}}',
    '{{d, datetime(weekday: long; hour: numeric; timeZoneName: long; timeZone: Asia/Kolkata)}}',
    '{{d, datetime(timeZoneName: short; timeZone: UTC)}}',
    '{{d, datetime(timeZoneName: long; timeZone: Europe/Berlin)}}',
    '{{d, datetime(timeZoneName: nope; timeZone: UTC)}}'
], [{ d: __when }, { d: __summer }]);

// MARK: relativetime

formatSuite('format/relativetime', ['en-US', 'pt-BR', 'de-DE', 'fr-FR', 'ja-JP', 'es-ES'], [
    '{{n, relativetime}}',
    '{{n, relativetime(hour)}}',
    '{{n, relativetime(minute)}}',
    '{{n, relativetime(second)}}',
    '{{n, relativetime(week)}}',
    '{{n, relativetime(month)}}',
    '{{n, relativetime(year)}}',
    '{{n, relativetime(quarter)}}',
    '{{n, relativetime(range: day; numeric: auto)}}',
    '{{n, relativetime(range: year; numeric: auto)}}',
    '{{n, relativetime(range: day; style: short)}}',
    '{{n, relativetime(range: day; style: narrow)}}',
    '{{n, relativetime(range: weeks)}}'
], [{ n: -1 }, { n: 1 }, { n: 0 }, { n: -3 }, { n: 3 }, { n: 2.5 }]);

// The locales relativetime has data for (CLDRRelativeTimeData), with the plural categories and numbers that exercise them.
formatSuiteChunked('format/relativetime[locales]', [
    'ar-EG', 'bg-BG', 'bn-BD', 'ca-ES', 'cs-CZ', 'da-DK', 'el-GR', 'en-AU', 'en-GB', 'en-IN', 'es-MX', 'es-US', 'fa-IR', 'fi-FI', 'fr-CA', 'he-IL',
    'hi-IN', 'hr-HR', 'hu-HU', 'id-ID', 'it-IT', 'ko-KR', 'ms-MY', 'nb-NO', 'nl-NL', 'no-NO', 'pl-PL', 'pt-PT', 'ro-RO',
    'ru-RU', 'sk-SK', 'sl-SI', 'sr-RS', 'sv-SE', 'th-TH', 'tr-TR', 'uk-UA', 'vi-VN', 'zh-CN', 'zh-TW', 'zh-Hant-HK', 'ja-JP', 'en-US'
], [
    '{{n, relativetime(second)}}',
    '{{n, relativetime(range: minute; style: short)}}',
    '{{n, relativetime(range: hour; style: narrow)}}',
    '{{n, relativetime(range: day; numeric: auto)}}',
    '{{n, relativetime(range: week; numeric: auto; style: short)}}',
    '{{n, relativetime(range: quarter)}}',
    '{{n, relativetime(range: quarter; numeric: auto; style: narrow)}}',
    '{{n, relativetime(range: year; numeric: auto)}}'
], [{ n: -2 }, { n: 2 }, { n: 21 }, { n: 1.5 }, { n: -0.5 }]);

// Locales without data: Apple's RelativeDateTimeFormatter answers whole numbers, other platforms leave the value.
formatSuiteChunked('format/relativetime[other locales]', ['sw-KE', 'af-ZA', 'is-IS'], [
    '{{n, relativetime(day)}}', '{{n, relativetime(range: week; numeric: auto)}}'
], [{ n: -3 }, { n: 1 }]);

// MARK: list

formatSuite('format/list', ['en-US', 'pt-BR', 'de-DE', 'fr-FR', 'ja-JP', 'es-ES'], [
    '{{l, list}}',
    '{{l, list(type: disjunction)}}',
    '{{l, list(style: short)}}',
    '{{l, list(style: narrow)}}',
    '{{l, list(type: disjunction; style: short)}}',
    '{{l, list(type: unit)}}'
], [{ l: ['a', 'b', 'c'] }, { l: ['a', 'b'] }, { l: ['a'] }, { l: [] }, { l: [1, 2, 3] }, { l: 'abc' }]);

var __moreLocales = ['en-GB', 'zh-CN', 'zh-Hant-TW', 'ko-KR', 'it-IT', 'pt-PT', 'es-MX', 'nl-NL', 'tr-TR', 'pl-PL', 'he-IL', 'id-ID', 'sv-SE', 'th-TH', 'vi-VN', 'uk-UA'];

formatSuiteChunked('format/list[unit]', __someLocales.concat(__moreLocales), [
    '{{l, list(type: unit)}}',
    '{{l, list(type: unit; style: long)}}',
    '{{l, list(type: unit; style: short)}}',
    '{{l, list(type: unit; style: narrow)}}',
    '{{l, list(type: conjunction; style: narrow)}}',
    '{{l, list(type: disjunction; style: narrow)}}'
], [{ l: ['a', 'b', 'c'] }, { l: ['a', 'b'] }, { l: ['a'] }, { l: [] }, { l: ['5 km', '3 m', '2 cm', '1 mm'] }]);

formatSuite('format/list[other locales]', ['ar-EG', 'hi-IN', 'ru-RU'], [
    '{{l, list}}', '{{l, list(type: disjunction)}}', '{{l, list(style: short)}}', '{{l, list(style: narrow)}}'
], [{ l: ['a', 'b', 'c'] }, { l: ['a', 'b'] }]);

// MARK: format chains and unknown formats

formatSuite('format/chain', ['en-US'], [
    '{{v, number, nosuchformat}}', '{{v, NUMBER}}', '{{ v , Number }}', '{{v, number(minimumFractionDigits: 1, maximumFractionDigits: 1)}}',
    '{{v, number(minimumFractionDigits: 1.9)}}'
], [{ v: 1234.5678 }]);

// MARK: notation on every style

var __notations = [];
['scientific', 'engineering', 'compact'].forEach(function (notation) {
    __notations.push('{{v, number(notation: ' + notation + ')}}');
    __notations.push('{{v, number(notation: ' + notation + '; style: currency; currency: USD)}}');
    __notations.push('{{v, number(notation: ' + notation + '; style: percent)}}');
});
formatSuiteChunked('format/number[notation]', ['en-US', 'de-DE', 'pt-BR', 'ja-JP', 'hi-IN', 'ar-EG'], __notations,
    [{ v: 1234567.891 }, { v: -45000 }, { v: 0.000123 }, { v: 0 }, { v: 999999 }]);

formatSuite('format/number[notation digits]', ['en-US', 'de-DE', 'fr-FR'], [
    '{{v, number(notation: engineering; maximumFractionDigits: 1)}}',
    '{{v, number(notation: engineering; minimumFractionDigits: 2)}}',
    '{{v, number(notation: engineering; maximumSignificantDigits: 2)}}',
    '{{v, number(notation: scientific; minimumFractionDigits: 2)}}',
    '{{v, number(notation: engineering; signDisplay: always)}}',
    '{{v, number(notation: compact; signDisplay: always)}}',
    '{{v, number(notation: compact; maximumFractionDigits: 2)}}',
    '{{v, number(notation: compact; style: currency; currency: EUR; currencyDisplay: code)}}'
], [{ v: 45678 }, { v: -999999 }, { v: 0.00045 }, { v: 1 }]);

// MARK: currency digits and malformed codes

var __currencies = [];
['HUF', 'COP', 'IDR', 'ALL', 'TWD', 'PKR', 'RSD', 'IRR', 'AFN', 'LBP', 'MMK', 'MGA', 'MRU', 'SOS', 'SYP', 'YER', 'KPW', 'SLE',
    'CLF', 'UYW', 'UGX', 'ISK', 'JPY', 'BHD', 'XAU', 'ZZZ'].forEach(function (code) {
    __currencies.push('{{v, currency(' + code + ')}}');
});
formatSuiteChunked('format/currency[digits]', ['en-US', 'hu-HU', 'es-CO', 'id-ID'], __currencies, [{ v: 1234.5 }, { v: -0.7 }]);

formatSuite('format/currency[digits given]', ['en-US', 'hu-HU'], [
    '{{v, currency(currency: HUF; maximumFractionDigits: 0)}}',
    '{{v, currency(currency: HUF; minimumFractionDigits: 1)}}',
    '{{v, currency(currency: HUF; maximumSignificantDigits: 3)}}',
    '{{v, currency(currency: COP; currencyDisplay: code)}}',
    '{{v, currency(currency: IDR; currencyDisplay: name)}}',
    '{{v, currency(currency: usd)}}',
    '{{v, currency(EURO)}}',
    '{{v, currency(E1)}}',
    '{{v, currency(currency: U5D)}}'
], [{ v: 1234.5 }]);

// MARK: hours with timeStyle, zones given as offsets, day periods, dates Intl refuses

var __cycles = [];
['hour12: true', 'hour12: false', 'hourCycle: h11', 'hourCycle: h12', 'hourCycle: h23', 'hourCycle: h24', 'hour12: true; hourCycle: h23'].forEach(function (cycle) {
    __cycles.push('{{d, datetime(timeStyle: short; ' + cycle + '; ' + __zone + ')}}');
    __cycles.push('{{d, datetime(timeStyle: medium; ' + cycle + '; ' + __zone + ')}}');
    __cycles.push('{{d, datetime(dateStyle: medium; timeStyle: long; ' + cycle + '; ' + __zone + ')}}');
    __cycles.push('{{d, datetime(hour: numeric; minute: numeric; ' + cycle + '; ' + __zone + ')}}');
});
formatSuiteChunked('format/datetime[hourCycle]', ['en-US', 'pt-BR', 'de-DE', 'ja-JP', 'ko-KR'], __cycles,
    [{ d: Date.UTC(2023, 10, 14, 0, 5, 9) }, { d: Date.UTC(2023, 10, 14, 12, 0, 0) }]);

var __offsets = [];
['+03:00', '-0330', '+05', '+00:00', '-00:00', '+14:00', '+5:00', '+24:00', '+03:00:00'].forEach(function (zone) {
    __offsets.push('{{d, datetime(hour: numeric; minute: numeric; timeZoneName: short; timeZone: "' + zone + '")}}');
});
formatSuiteChunked('format/datetime[offset zones]', ['en-US', 'de-DE'], __offsets.map(function (t) { return t.replace(/"/g, ''); }), [{ d: __when }]);

var __periods = [];
['narrow', 'short', 'long'].forEach(function (width) {
    __periods.push('{{d, datetime(dayPeriod: ' + width + '; ' + __zone + ')}}');
    __periods.push('{{d, datetime(dayPeriod: ' + width + '; hour: numeric; ' + __zone + ')}}');
    __periods.push('{{d, datetime(dayPeriod: ' + width + '; hour: numeric; minute: numeric; ' + __zone + ')}}');
    __periods.push('{{d, datetime(dayPeriod: ' + width + '; hour: numeric; hour12: false; ' + __zone + ')}}');
});
formatSuiteChunked('format/datetime[dayPeriod]', ['en-US', 'pt-BR', 'de-DE', 'ja-JP', 'es-ES', 'zh-CN'], __periods,
    [{ d: Date.UTC(2023, 10, 14, 0, 5) }, { d: Date.UTC(2023, 10, 14, 9, 0) }, { d: Date.UTC(2023, 10, 14, 12, 0) }, { d: Date.UTC(2023, 10, 14, 19, 30) }]);

formatSuite('format/datetime[out of range]', ['en-US'], [
    '{{d, datetime(' + __zone + ')}}'
], [{ d: 8.64e15 }, { d: 8640000000000001 }, { d: -8640000000000001 }, { d: 1e300 }, { d: 'abc' }, { d: {} }]);

// MARK: relativetime with a code in another case

formatSuite('format/relativetime[case]', ['PL', 'RU', 'AR', 'en-us', 'pt-br'], [
    '{{n, relativetime(day)}}',
    '{{n, relativetime(range: year; style: short)}}'
], [{ n: 2 }, { n: 5 }, { n: 21 }]);

// MARK: number: currencySign and roundingMode

var __accounting = [];
['', '; signDisplay: always', '; signDisplay: exceptZero', '; signDisplay: never', '; signDisplay: negative',
    '; currencyDisplay: code', '; currencyDisplay: name', '; notation: compact', '; maximumFractionDigits: 0'].forEach(function (extra) {
    __accounting.push('{{v, number(style: currency; currency: USD; currencySign: accounting' + extra + ')}}');
});
__accounting.push('{{v, number(currencySign: accounting)}}', '{{v, number(currencySign: other)}}');
formatSuiteChunked('format/number[currencySign]', __someLocales, __accounting,
    [{ v: -1234.5 }, { v: 0 }, { v: 7 }, { v: -0.001 }]);

var __rounding = [];
['ceil', 'floor', 'expand', 'trunc', 'halfCeil', 'halfFloor', 'halfExpand', 'halfTrunc', 'halfEven', 'other'].forEach(function (mode) {
    var m = 'roundingMode: ' + mode;
    __rounding.push('{{v, number(maximumFractionDigits: 0; ' + m + ')}}', '{{v, number(maximumFractionDigits: 2; ' + m + ')}}',
        '{{v, number(maximumSignificantDigits: 2; ' + m + ')}}', '{{v, currency(USD; ' + m + ')}}',
        '{{v, number(style: percent; notation: scientific; maximumFractionDigits: 1; ' + m + ')}}',
        '{{v, number(notation: engineering; ' + m + ')}}', '{{v, number(notation: compact; ' + m + ')}}');
});
formatSuiteChunked('format/number[roundingMode]', ['en-US', 'de-DE'], __rounding.map(function (t) { return t.replace('currency(USD; ', 'currency(currency: USD; '); }),
    [{ v: 2.5 }, { v: -2.5 }, { v: 1.005 }, { v: -1.005 }, { v: 1250 }, { v: -1250 }, { v: 0.07 }, { v: 999999.5 }, { v: -0.4 }]);

// MARK: number: notation on units, and signDisplay negative

var __unitNotation = [];
['scientific', 'engineering', 'compact'].forEach(function (notation) {
    ['meter', 'kilobyte', 'celsius'].forEach(function (unit) {
        __unitNotation.push('{{v, number(style: unit; unit: ' + unit + '; notation: ' + notation + ')}}');
        __unitNotation.push('{{v, number(style: unit; unit: ' + unit + '; unitDisplay: long; notation: ' + notation + ')}}');
    });
});
formatSuiteChunked('format/number[unit notation]', __someLocales, __unitNotation,
    [{ v: 1 }, { v: 2 }, { v: 5 }, { v: 12345 }, { v: -1234567.8 }, { v: 21000000 }]);

formatSuite('format/number[signDisplay negative]', ['en-US', 'de-DE'], [
    '{{v, number(signDisplay: negative)}}', '{{v, number(signDisplay: negative; style: percent)}}',
    '{{v, number(signDisplay: negative; notation: scientific)}}', '{{v, number(signDisplay: negative; style: unit; unit: meter)}}',
    '{{v, number(signDisplay: negative; style: currency; currency: USD)}}'
], [{ v: -1234.5 }, { v: -0.001 }, { v: 0 }, { v: 12 }]);

// MARK: number: long compact names

var __compactLocales = ['en-US', 'de-DE', 'pt-BR', 'fr-FR', 'it-IT', 'es-ES', 'ru-RU', 'pl-PL', 'ar-EG', 'he-IL', 'hi-IN', 'ja-JP'];
var __compactValues = [{ v: 0 }, { v: 12 }, { v: 999 }, { v: 999.6 }, { v: 1000 }, { v: -1000 }, { v: 1500 }, { v: 2000 },
    { v: 5000 }, { v: 21000 }, { v: 123456 }, { v: 999999 }, { v: 1000000 }, { v: -1234567.8 }, { v: 2000000 },
    { v: 3e9 }, { v: 1e12 }, { v: 1.5e15 }, { v: 2.5e16 }, { v: 0.000123 }];

formatSuite('format/number[compact long]', __compactLocales, [
    '{{v, number(notation: compact; compactDisplay: long)}}'
], __compactValues);

formatSuite('format/number[compact long options]', ['en-US', 'de-DE', 'fr-FR', 'it-IT', 'ar-EG', 'he-IL'], [
    '{{v, number(notation: compact; compactDisplay: long; signDisplay: always)}}',
    '{{v, number(notation: compact; compactDisplay: long; maximumFractionDigits: 2)}}',
    '{{v, number(notation: compact; compactDisplay: long; minimumFractionDigits: 2)}}',
    '{{v, number(notation: compact; compactDisplay: long; maximumSignificantDigits: 3)}}',
    '{{v, number(notation: compact; compactDisplay: long; useGrouping: false)}}',
    '{{v, number(notation: compact; compactDisplay: long; roundingMode: floor)}}'
], [{ v: 1000 }, { v: -1000 }, { v: 1250 }, { v: 1999999 }, { v: 25000000000000000 }]);

formatSuiteChunked('format/number[compact long styles]', ['en-US', 'de-DE', 'fr-FR', 'ja-JP', 'ar-EG', 'he-IL'], [
    '{{v, number(notation: compact; compactDisplay: long; style: percent)}}',
    '{{v, number(notation: compact; compactDisplay: long; style: currency; currency: EUR)}}',
    '{{v, number(notation: compact; compactDisplay: long; style: currency; currency: EUR; currencyDisplay: code)}}',
    '{{v, number(notation: compact; compactDisplay: long; style: currency; currency: EUR; currencyDisplay: name)}}',
    '{{v, number(notation: compact; compactDisplay: long; style: unit; unit: kilometer)}}',
    '{{v, number(notation: compact; compactDisplay: long; style: unit; unit: kilometer; unitDisplay: long)}}',
    '{{v, number(notation: compact; compactDisplay: long; style: unit; unit: day; unitDisplay: long)}}',
    '{{v, number(notation: compact; compactDisplay: short; style: unit; unit: day; unitDisplay: long)}}',
    '{{v, number(notation: standard; compactDisplay: long)}}',
    '{{v, number(notation: compact; compactDisplay: huge)}}'
], [{ v: 1 }, { v: 12.5 }, { v: 1000 }, { v: 1500000 }, { v: -21000 }]);

// MARK: number: units Foundation has no `Unit` for

var __patternUnits = [];
['day', 'week', 'month', 'year', 'percent'].forEach(function (unit) {
    ['long', 'short', 'narrow'].forEach(function (width) {
        __patternUnits.push('{{v, number(style: unit; unit: ' + unit + '; unitDisplay: ' + width + ')}}');
    });
});
formatSuiteChunked('format/number[unit patterns]', __someLocales.concat(['pl-PL', 'he-IL', 'it-IT']), __patternUnits,
    [{ v: 0 }, { v: 1 }, { v: -1 }, { v: 2 }, { v: 3 }, { v: 11 }, { v: 21 }, { v: 1.5 }, { v: 1234567 }]);

var __patternOptions = [];
['signDisplay: always', 'minimumFractionDigits: 1', 'maximumSignificantDigits: 2', 'useGrouping: false',
    'notation: compact', 'notation: scientific', 'notation: engineering', 'roundingMode: ceil'].forEach(function (option) {
    __patternOptions.push('{{v, number(style: unit; unit: day; unitDisplay: long; ' + option + ')}}');
    __patternOptions.push('{{v, number(style: unit; unit: percent; ' + option + ')}}');
});
formatSuiteChunked('format/number[unit pattern options]', ['en-US', 'de-DE', 'ru-RU', 'ar-EG', 'he-IL'], __patternOptions,
    [{ v: 1 }, { v: 0.96 }, { v: 2 }, { v: -1234.5 }, { v: 1000000 }]);
