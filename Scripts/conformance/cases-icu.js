// Scenarios for the `I18nextICU` product, run against i18next with the i18next-icu plugin (which carries
// intl-messageformat). Inputs only: the harness records what they answer, using this machine's ICU (Intl).
//
// `plugin` is the plugin's options, as JSON; `parseErrorHandler` is named (see `__icuHandlers`).

function icuSuite(name, lng, messages, calls, plugin, init) {
    messages.forEach(function (message, index) {
        var resources = {};
        resources[lng] = { translation: { k: message } };
        var options = Object.assign({ lng: lng, fallbackLng: false, resources: resources }, init || {});
        var tests = calls.map(function (call) { return ['k', call]; });
        suite(name + '/' + (index + 1) + '[' + lng + ']', 'i18next-icu', options, tests, { plugin: plugin || {} });
    });
}

function each(name, values) {
    return values.map(function (value) {
        var call = {};
        call[name] = value;
        return call;
    });
}

var __locales = ['en', 'pt-BR', 'de-DE', 'fr-FR', 'ru-RU', 'pl-PL', 'ar-EG', 'cy', 'hi-IN', 'ja-JP'];

// MARK: arguments

icuSuite('argument', 'en', [
    '{v}', 'Value: {v}.', '{ v }|{v}',
], each('v', ['text', '', 0, 1, -2.5, 1234567.891, 0.1, true, false, null, '<a href="x">&\'</a>']));

icuSuite('argument/literal', 'en', [
    'Hello', '', 'a } b', 'a # b', '<b>bold</b> <br/> a<b', '{{name}}', '$t(k)', 'line\nbreak {v}', '{v}{v}', '{\n v \t}',
    '{_a1}', '{0}', '{é}', '{v}}',
], [{ v: 'x', name: 'n', _a1: 'u', 0: 'zero', é: 'e' }, {}]);

// MARK: apostrophes

icuSuite('apostrophe', 'en', [
    "It's {v}", "It''s {v}", "''", "'", "'{v}'", "'{'v'}'", "'{'{v}'}'", "a '{ b", "'}' {v}", "'<b>' {v}", "'#' {v}",
    "'{it''s}' {v}", "l'{v}", "{v}'", "'' '{' ''", "' {v} '", "|'|'{v}",
], [{ v: 'x' }]);

icuSuite('apostrophe/plural', 'en', [
    "{n, plural, other {'#' is #}}", "{n, plural, other {''#''}}", "{n, plural, other {it's #}}",
    "{n, plural, other {'{#}' #}}", "{n, plural, other {{g, select, other {'#' #}}}}",
], [{ n: 4, g: 'a' }]);

// MARK: plural

var __counts = [0, 1, 2, 3, 4, 5, 6, 10, 11, 12, 14, 21, 22, 25, 100, 101, 102, 111, 1000, 1000000, 1500000,
    0.5, 1.5, 2.5, 1.0004, 1.001, -1, -2, -1.5];

__locales.forEach(function (lng) {
    icuSuite('plural', lng, [
        '{n, plural, zero {zero #} one {one #} two {two #} few {few #} many {many #} other {other #}}',
    ], each('n', __counts));
    icuSuite('selectordinal', lng, [
        '{n, selectordinal, zero {zero #} one {one #} two {two #} few {few #} many {many #} other {other #}}',
    ], each('n', [0, 1, 2, 3, 4, 5, 8, 11, 12, 13, 21, 22, 23, 80, 101, 111, 800]));
});

icuSuite('plural/values', 'en', [
    '{n, plural, =0 {none} =1 {single} one {one #} other {# items}}',
    '{n, plural, one {# item} other {# items}}',
    '{n, plural, =-1 {minus} =2 {pair} other {#}}',
    '{n, plural, offset:1 =0 {nobody} =1 {only you} one {you and # other} other {you and # others}}',
    '{n, plural, offset: -2 one {one #} other {#}}',
    '{n,plural,offset:2 =2{two}other{#}}',
    '{n, plural, other {#{n}#}}',
], each('n', [0, 1, 2, 3, 5, -1, -2, -3, 1.5, 2000, '0', '1', '2', '1.0', ' 3 ', '', 'abc', null, true, false]));

icuSuite('plural/nested', 'en', [
    '{g, select, female {{n, plural, one {her file} other {her # files}}} other {{n, plural, one {their file} other {their # files}}}}',
    '{n, plural, other {{g, select, other {#}} = #}}',
    '{n, plural, other {{m, plural, one {# in #} other {# of #}}}}',
    '{n, selectordinal, one {#st} two {#nd} few {#rd} other {#th}} of {m}',
], [{ n: 1, m: 1, g: 'female' }, { n: 2, m: 3, g: 'male' }, { n: 23, m: 1000 }]);

// MARK: select

icuSuite('select', 'en', [
    '{g, select, female {her} male {his} other {their}}',
    '{g, select, true {yes} false {no} null {nil} 1 {uno} other {?}}',
    '{g, select, other {# {g}}}',
], each('g', ['female', 'male', 'x', '', 'other', 1, 2, true, false, null]).concat([{}]));

icuSuite('select/noOther', 'en', [
    '{g, select, female {her}}', '{g, plural, one {#}}',
], each('g', ['female', 'male', 1, 2]), { requiresOtherClause: false });

// MARK: count and context

icuSuite('call/count', 'en', [
    '{count, plural, =0 {No files} one {# file} other {# files}}',
], each('count', [0, 1, 2, 1500, 1.5]).concat([{}, { count: '2' }]));

icuSuite('call/context', 'pt-BR', [
    '{context, select, male {o} female {a} other {x}}',
], each('context', ['male', 'female', '']).concat([{}]));

icuSuite('call/defaults', 'en', [
    '{v} {app}',
], [{ v: 1 }, { v: 1, app: 'mine' }, { replace: { v: 2 } }, { v: 1, replace: { v: 2 } }, {}], {},
    { interpolation: { defaultVariables: { app: 'Mail' } } });

suite('call/missing', 'i18next-icu', { lng: 'en', fallbackLng: false, resources: { en: { translation: {
    k_one: 'suffixed', k: 'plain', friend: 'neutral', friend_male: 'suffixed', obj: { a: '{v}' }, list: ['{v}', 'b'],
} } } }, [
    ['k', { count: 1 }],
    ['friend', { context: 'male' }],
    ['absent', { defaultValue: 'default {v}', v: 1 }],
    ['absent {v}', { v: 2 }],
    ['obj', {}],
    ['obj', { returnObjects: true, v: 1 }],
    ['obj.a', { v: 1 }],
    ['list', { returnObjects: true, v: 1 }],
    ['list', { joinArrays: '+', v: 1 }],
    ['list.0', { v: 1 }],
], { plugin: {} });

// MARK: errors

icuSuite('error', 'en', [
    '{', '}{', '{}', '{ }', '{v', '{v,}', '{v, }', '{v w}', '{first-name}', '{user.name}', '{v, unknown}', '{v, plural}',
    '{v, plural, }', '{v, plural, other}', '{v, plural, other {x}', '{v, plural, one {x}}', '{v, select, other {x}',
    '{v, select, one {x}}', '{v, plural, other {x} other {y}}', '{v, select, a {1} a {2} other {3}}',
    '{v, plural, =x {a} other {b}}', '{v, plural, offset:x other {b}}', '{v, plural, =1.5 {a} other {b}}',
    '{v, number, }', '{v, number, ::}', '{v, date, }', "{v, number, '}", '{v, plural, other {{}}}',
    '{v, number, ::bogus-token}', '{v, choice, 0#x}', "'{v, number}'", '{v, plural, one {x} other {{missing}}}',
    '{missing}', 'a {v} b {missing}',
], [{ v: 1, first: 1, user: 'u' }, { v: 2 }]);

icuSuite('error/handler', 'en', [
    '{missing}', '{v', '{v}',
], [{ v: 1 }, {}], { parseErrorHandler: 'describe' });

// MARK: escaping

icuSuite('escape', 'en', [
    '{v} & <b> {n, number}', '{v, select, other {<i>{v}</i>}}',
], [{ v: '<a href="x">&\'</a>', n: 5 }, { v: 'plain', n: -1 }], { escapeVariables: true });

// MARK: number

var __numbers = [0, 1, -1, 0.5, 0.125, 2.5, 1234.5678, -1234567.891, 1e6, 1e21, 0.000001, '42.5', 'abc', '', null, true];

__locales.forEach(function (lng) {
    icuSuite('number', lng, [
        '{v, number}', '{v, number, integer}', '{v, number, percent}', '{v, number, ::currency/EUR}', '{v, number, ::compact-short}',
    ], each('v', [0, 1, -1, 0.5, 2.5, 1234.5678, -1234567.891, 1000000]));
});

icuSuite('number/values', 'en', [
    '{v, number}', '{v, number, integer}', '{v, number, percent}', '{v, number, unknown}',
], each('v', __numbers));

icuSuite('number/noCurrency', 'en', ['{v, number, currency}'], each('v', [1]));

icuSuite('number/skeleton', 'en-US', [
    '{v, number, ::percent}', '{v, number, ::%}', '{v, number, ::percent .00}', '{v, number, ::percent scale/100}',
    '{v, number, ::currency/USD}', '{v, number, ::currency/JPY}', '{v, number, ::currency/GBP .0}',
    '{v, number, ::group-off}', '{v, number, ::,_}', '{v, number, ::K}', '{v, number, ::compact-long}',
    '{v, number, ::sign-always}', '{v, number, ::+!}', '{v, number, ::sign-never}', '{v, number, ::sign-except-zero}',
    '{v, number, ::precision-integer}', '{v, number, ::.00}', '{v, number, ::.##}', '{v, number, ::.0##}',
    '{v, number, ::.00+}', '{v, number, ::@@@}', '{v, number, ::@@#}', '{v, number, ::scale/0.5}', '{v, number, ::scientific}',
    '{v, number, ::engineering}', '{v, number, ::currency/EUR sign-always group-off}',
], each('v', [0, 1, -1, 0.256, 1234.5678, -9876543.2]));

icuSuite('number/custom', 'de-DE', [
    '{v, number, eur}', '{v, number, two}', '{v, number, integer}', '{v, number, percent}',
], each('v', [0, 1234.5678]), { formats: { number: {
    eur: { style: 'currency', currency: 'EUR' },
    two: { minimumFractionDigits: 2 },
    integer: { useGrouping: false },
    percent: { maximumFractionDigits: 1 },
} } });

// MARK: date and time

// Noon UTC, so that the date is the same in any machine's time zone.
var __dates = [0 + 43200000, 1699963200000, 1709208000000, -2208945600000];
var __utc = { timeZone: 'UTC' };

__locales.forEach(function (lng) {
    icuSuite('date', lng, [
        '{d, date}', '{d, date, short}', '{d, date, medium}', '{d, date, long}', '{d, date, full}',
    ], each('d', __dates));
    icuSuite('date/skeleton', lng, [
        '{d, date, ::yMMMd}', '{d, date, ::yMd}', '{d, date, ::MMMMd}', '{d, date, ::yyyyMMdd}', '{d, date, ::yyMMM}',
        '{d, date, ::EEEE}', '{d, date, ::EEEdMMM}', '{d, date, ::yMMMMM}', '{d, date, ::GGGGy}', '{d, date, ::LLLL}',
    ], each('d', [1699963200000]));
    icuSuite('time', lng, [
        '{d, time}', '{d, time, short}', '{d, time, medium}', '{d, time, long}', '{d, time, full}',
    ], each('d', [1699963200000, 1700000130000]), { formats: { time: {
        short: __utc, medium: __utc, long: __utc, full: __utc,
    } } });
});

icuSuite('date/skeletonTime', 'en-US', [
    '{d, date, ::hm}', '{d, date, ::Hm}', '{d, date, ::jm}', '{d, date, ::hhmmss}', '{d, date, ::ahm}', '{d, date, ::yMdjm}',
    '{d, time, ::Hm}', '{d, date, ::Q}', '{d, date, ::w}',
], each('d', [1699963200000]));

icuSuite('date/values', 'en', [
    '{d, date, day}',
], each('d', [0, '1699963200000', '', null, true, 'abc', '2023-11-14']).concat([{}]), { formats: { date: {
    day: { year: 'numeric', month: 'long', day: 'numeric', timeZone: 'UTC' },
} } });

icuSuite('date/custom', 'pt-BR', [
    '{d, date, short}', '{d, date, weekdayOnly}', '{d, date, unknown}',
], each('d', [1699963200000]), { formats: { date: {
    short: { month: 'long', timeZone: 'UTC' },
    weekdayOnly: { weekday: 'long' },
} } });
