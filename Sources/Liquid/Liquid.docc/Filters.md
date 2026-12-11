# Filters

The standard filters every environment starts with: what each one does with its input and arguments, the errors it raises, and how filters stay within the limits.

## Overview

Every ``Environment`` defines the 61 standard filters of Shopify Liquid 5, from `abs` to `where`. A filter you pass to the environment with the same name replaces the standard one. Filters are resolved when a template is parsed, so in ``SyntaxMode/strict`` a name that is neither standard nor yours fails with ``LiquidError/Kind/undefinedFilter`` before the template is ever used.

A filter receives the value on its left, its arguments, and a ``FilterContext`` with the render's limits, its moment, its UTC offset and its output escaping. A render passes the ones it was given in ``RenderOptions``:

```swift
let template = try Environment().parse("{{ article.title | upcase }}, {{ 'now' | date: '%b %-d' }}")
let line = try template.render(
    ["article": ["title": "Spring"]], options: RenderOptions(now: 1_700_000_000, utcOffset: 3600))
// "SPRING, Nov 14"
```

You can also call a filter directly, which is how its behaviour is easiest to see:

```swift
let environment = Environment()
let date = environment.filters["date"]
let published = try date?.function(
    "2016-03-14T10:15:00+01:00", FilterArguments(positional: ["%b %-d, %H:%M"]), FilterContext())
// "Mar 14, 10:15"
```

Each filter follows Shopify's Ruby implementation: the same results for the inputs Shopify's tests and the Golden Liquid suite exercise, the same defaults for missing arguments, and the same errors, with Shopify's wording where Shopify has one. The places that differ, and the limits Ruby does not have, are listed at the end of this article.

### Arguments

Arguments are written after a colon and separated by commas: `{{ product.title | truncate: 20, "…" }}`. Keyword arguments, such as `allow_false: true`, reach the filter as one object after the positional arguments, as Shopify passes them, so they count as one more argument.

A filter called with too few or too many arguments throws ``LiquidError/Kind/argument`` with Ruby's message, which counts the input as the first argument:

```liquid
{{ product.title | append }}
```

fails with `wrong number of arguments (given 1, expected 2)`.

A missing value is `nil` as an argument. Most filters read `nil` as an empty string or as 0, as Shopify does; the tables below say where it differs.

### How filters read values

- **Text.** A filter that works on text reads any value as text the way Shopify's `Utils.to_s` does: strings and ``LiquidValue/safe(_:)`` strings as they are, `nil` as an empty string, `true` and `false` as words, integers in decimal, floats as Ruby prints them (`1.0`, `0.0001`, `1.0e-05`, `1.0e+16`), ranges as `1..5`, and arrays and objects as Ruby inspects them (`["a", 1, nil]`, `{"title"=>"Hat"}`). A drop reads as the value its ``LiquidDrop/toLiquid()`` returns, and as an empty string when it has none.
- **Lengths** count Unicode scalars, as Ruby counts characters: `"日本" | size` is 2. Searches and comparisons of text are by UTF-8 bytes.
- **Numbers.** Integers and floats are used as they are. A string like `-1.5` is a float; any other string is read by its leading integer, so `"12px"` is 12 and `"px"` is 0. Every other value is 0.
- **Integer arguments** (`slice`, `truncate`, `truncatewords`) are read as Ruby's `Integer()` reads text, with `0x`, `0b`, `0o` and `0` prefixes and underscores between digits. Anything else, including `nil` and `2.5`, fails with `invalid integer`.
- **Collections.** Array filters iterate an array with nested arrays flattened, a range by its integers, a drop by its ``LiquidDrop/liquidElements``, an object as one element, `nil` as nothing and any other value as one element.
- **Properties.** `where`, `map`, `sort` and the others that take a property read it as Ruby's `element[property]`: an object by key, a drop through ``LiquidDrop/value(for:)``, a string by substring (`"zoo"["oo"]` is `"oo"`) or index, an integer by bit and an array by index. An element that cannot be read at all (`nil`, a boolean, a float) makes the filter return `nil`, except `map`, which puts `nil` in its place, and `sum`, which counts it as `0`; one read with the wrong kind of property, such as an integer read by a string, fails with `cannot select the property 'title'`. A `nil` property, such as an undefined variable, reads nothing from a string, an integer or an array, and the filter returns `nil`, as Shopify renders it. Unlike a path such as `product.size`, which counts a hash's keys, `map: "size"` reads only a `size` key.

### Errors

| Kind | Message | Raised by |
|---|---|---|
| ``LiquidError/Kind/argument`` | `wrong number of arguments (given 3, expected 2)` | any filter given too few or too many arguments |
| ``LiquidError/Kind/argument`` | `invalid integer` | `slice`, `truncate`, `truncatewords` given an argument that is not an integer |
| ``LiquidError/Kind/argument`` | `cannot select the property 'title'` | `where`, `reject`, `has`, `find`, `find_index`, `map`, `sort`, `sort_natural`, `uniq`, `compact`, `sum` |
| ``LiquidError/Kind/argument`` | `cannot sort values of incompatible types` | `sort` given values that do not compare, such as a string and a number |
| ``LiquidError/Kind/argument`` | `concat filter requires an array argument` | `concat` |
| ``LiquidError/Kind/argument`` | `invalid base64 provided to base64_decode` | `base64_decode`, `base64_url_safe_decode` |
| ``LiquidError/Kind/argument`` | `invalid byte sequence in UTF-8` | `url_decode` of bytes that are not text |
| ``LiquidError/Kind/render`` | `divided by 0` | `divided_by` of two integers, `modulo` |
| ``LiquidError/Kind/render`` | `integer overflow` | integer arithmetic whose result does not fit 64 bits |
| ``LiquidError/Kind/render`` | `Computation results in 'NaN' (Not a Number)`, `Computation results in 'Infinity'` or `Computation results in '-Infinity'` | `round`, `ceil`, `floor` of NaN or an infinity |
| ``LiquidError/Kind/limitExceeded(_:)`` | `The value built by 'append' is larger than the limit of 8388608 bytes` | any filter whose result would be over ``LiquidLimits/maxAssignBytes`` |

### Limits

A filter that builds a string or an array checks its size against ``LiquidLimits/maxAssignBytes`` *before* it allocates it, and throws ``LiquidError/Kind/limitExceeded(_:)`` with ``LimitKind/assignBytes`` instead. A string counts its UTF-8 bytes; an array counts each element as the memory of one value, as ``LiquidLimits/maxAssignBytes`` counts an assigned array, plus the bytes of the strings the filter creates for it. Strings are built piece by piece and checked before each piece, so `replace`, `join`, `escape` or a wide `date` field fail as soon as they would pass the limit, whatever their input.

A range is never turned into an array past the limit: `(1..1000000000) | join` fails at once rather than building a billion integers.

Every search is linear in the length of the text, with no regular expressions: `replace` with a pattern of thousands of characters, `strip_html` on text full of unclosed `<script` tags and `escape_once` on runs of `&` take time proportional to their input. Every byte a standard filter reads, as text or in comparing, hashing and searching the elements of an array, is charged to the render score at the rate for text, one point per 32 bytes, so a loop that applies `uniq` or `sort` to a large array over and over stops at ``LiquidLimits/maxRenderScore``. The work one call does on elements is also limited to ``LiquidLimits/maxAssignBytes``, since an array can hold many references to one large value: past it the call fails with `'sort' read more than the limit of … bytes from its values`.

### Escaping

With ``OutputEscaping/html``, the default, every `{{ }}` output is escaped unless its value is ``LiquidValue/safe(_:)``. Safe values come from your application, from `capture` (whose text was escaped as it was rendered), and from the escaping filters. The filters keep one rule: **no plain text comes out unescaped, and safe HTML is not escaped again**.

- `escape`, its alias `h`, and `escape_once` return safe HTML whatever their input, as in Shopify: `escape` of safe HTML escapes it again.
- `append`, `prepend` and `join` keep the safety of their pieces. When every piece is safe, so is the result. When some are safe and some plain, the plain pieces are escaped as they are joined and the result is safe, so `{{ captured | append: user.name }}` writes the captured markup as it is and the name escaped. When no piece is safe, the result is plain text and output escapes it whole. `join`'s default separator, a space, is plain text, so joining plain elements gives the same text whatever the escaping.
- `newline_to_br` escapes plain input around the `<br />` tags it adds and returns safe HTML, so `{{ article.content | newline_to_br }}` shows line breaks and nothing else. Safe input stays safe.
- `strip`, `lstrip` and `rstrip` keep safe input safe: removing whitespace at the ends cannot add markup or end an escape.
- `upcase`, `downcase` and `capitalize` keep safe input safe when it is all ASCII. Unicode case mapping turns some other characters into ASCII letters (`ſ` into `S`, the Kelvin sign into `k`), which could turn `<ſcript>` into `<SCRIPT>`, so safe input with other characters comes back as plain text.
- `strip_newlines` and `squish` return plain text even from safe input, because joining lines can join the pieces of a tag or an attribute name.
- `default` returns its input or its fallback, each with its own safety.
- Every other filter returns plain text, even from safe input, because it can cut or rewrite markup: `{{ captured | truncate: 20 }}` and `{{ captured | replace: "x", "y" }}` are escaped whole. To combine such a result with markup, escape the plain part on its own first: `{% assign name = user.name | escape %}{{ captured | append: name }}`.

Only `append`, `prepend`, `join` and `newline_to_br` change their text with the escaping mode, and only when they escape plain pieces. With ``OutputEscaping/none``, nothing is escaped and every filter behaves exactly as in Shopify.

## Text filters

| Filter | Arguments | Result |
|---|---|---|
| `append` | text | the input followed by the text |
| `prepend` | text | the text followed by the input |
| `capitalize` | — | the first character in title case, the rest in lower case |
| `downcase`, `upcase` | — | the text in lower or upper case, with Unicode case mapping (`ß` upcases to `SS`) |
| `strip`, `lstrip`, `rstrip` | — | the text without leading and trailing, leading, or trailing whitespace and NUL |
| `strip_newlines` | — | the text without `\n` and `\r\n` |
| `squish` | — | the text stripped, with each run of whitespace replaced by one space; `nil` stays `nil` |
| `replace` | pattern, replacement = `""` | every occurrence of the pattern replaced; an empty pattern matches between every character. In the replacement, as in Ruby's `gsub`, `\0` and `\&` are the match, a backslash before a backtick and `\'` the text before and after it, and `\\` a backslash; `\1`–`\9` are empty, and `\k<name>` fails with `undefined group name reference`, as the pattern has no groups |
| `replace_first` | pattern, replacement = `""` | the first occurrence replaced, reading the replacement as `replace` does |
| `replace_last` | pattern, replacement | the last occurrence replaced, the replacement taken as it is; both arguments are required |
| `remove`, `remove_first`, `remove_last` | pattern | every, the first or the last occurrence removed |
| `truncate` | length = 50, ending = `"..."` | the text cut so that with the ending it is at most `length` characters; `nil` stays `nil` |
| `truncatewords` | words = 15, ending = `"..."` | the first words joined by single spaces, with the ending, when there are more; at least one word |
| `slice` | offset, length = 1 | the characters from `offset` (negative counts from the end), or the elements of an array |
| `split` | separator | an array of the pieces; `" "` splits on runs of whitespace, `""` into characters, and trailing empty pieces are dropped |
| `size` | — | the characters of text, the elements of an array, object, range or drop, 8 for an integer as in Ruby, 0 otherwise |

```liquid
{{ product.title | upcase | truncate: 12 }}
{{ article.content | strip_html | truncatewords: 30, "…" }}
{% assign tags = article.tags_list | split: ", " %}
```

## HTML and URL filters

| Filter | Arguments | Result |
|---|---|---|
| `escape`, `h` | — | the text with `&`, `<`, `>`, `"` and `'` escaped, as safe HTML; `nil` stays `nil` |
| `escape_once` | — | the same, leaving existing entities such as `&amp;` and `&#39;` alone |
| `strip_html` | — | the text without `<script>`, `<style>` and comment blocks, then without any `<…>` tag |
| `newline_to_br` | — | `<br />` inserted before each line break |
| `url_encode` | — | the text percent-encoded as in a form: letters, digits and `_.-~` kept, a space as `+`; `nil` stays `nil` |
| `url_decode` | — | `+` as a space and `%XX` as its byte; `nil` stays `nil` |
| `base64_encode`, `base64_url_safe_encode` | — | the UTF-8 bytes in Base64, standard or URL-safe alphabet, padded |
| `base64_decode`, `base64_url_safe_decode` | — | the decoded text; invalid Base64 is an error |

```liquid
<a href="/search?q={{ page.title | url_encode }}">{{ page.title | escape }}</a>
```

## Array filters

| Filter | Arguments | Result |
|---|---|---|
| `join` | separator = `" "` | the elements as text, separated |
| `first`, `last` | — | the first or last element, character of text or end of a range; `first` of an object is its first `[key, value]` pair |
| `concat` | array | the elements followed by the array's |
| `reverse` | — | the elements in reverse order |
| `compact` | property? | the elements that are not `nil`, or whose property is not `nil` |
| `uniq` | property? | the elements without repeats, or without repeated values of the property |
| `map` | property | the property of each element |
| `sum` | property? | the sum of the elements, or of their property, read as numbers |
| `sort` | property? | the elements in order; `nil` last; values that do not compare are an error |
| `sort_natural` | property? | the elements in order of their text, ignoring the case of ASCII letters |
| `where` | property, value? | the elements whose property is truthy, or equal to the value |
| `reject` | property, value? | the elements `where` would not keep |
| `has` | property, value? | whether any element matches, as `where` matches |
| `find` | property, value? | the first matching element, or `nil` |
| `find_index` | property, value? | the index of the first matching element, or `nil` |

Equality in `where` and the others follows Ruby's `==`: `1` equals `1.0`, a string never equals a number. Sorting is stable.

```liquid
{% assign available = collection.products | where: "available" %}
{% assign by_price = available | sort: "price" %}
{{ by_price | map: "title" | join: ", " }}
```

## Math filters

| Filter | Arguments | Result |
|---|---|---|
| `plus`, `minus`, `times` | number | the sum, difference or product |
| `divided_by` | number | the quotient, rounded down when both are integers, as in Ruby: -7 divided by 2 is -4; a float divided by zero, or a number divided by a float zero, is `Infinity`, `-Infinity` or `NaN` |
| `modulo` | number | the remainder with the sign of the divisor, as in Ruby |
| `abs` | — | the absolute value |
| `round` | places = 0 | rounded half away from zero; an integer for 0 or fewer places, a float otherwise |
| `ceil`, `floor` | — | rounded up or down, as an integer |
| `at_least`, `at_most` | number | the larger or the smaller of the two |

Integer arithmetic is checked: a result that does not fit 64 bits is an error, never a wrong number. Floats are computed as exact decimals where their digits fit, as Shopify computes them with `BigDecimal`, so `0.1 | plus: 0.2` is `0.3` and `10.1 | modulo: 7` is `3.1`.

```liquid
{{ product.price | times: 1.2 | round: 2 }}
{{ cart.item_count | at_least: 1 }}
```

## default

`default` takes a fallback (an empty string when it is omitted) and returns it in place of `nil`, `false`, and empty strings, arrays and objects. `0`, `0.0` and a string of spaces are kept. With `allow_false: true`, `false` is kept too:

```liquid
{{ product.vendor | default: "Unknown" }}
{{ user.subscribed | default: true, allow_false: true }}
```

## Dates

`date` formats a moment with Ruby's `strftime` directives:

```liquid
{{ article.published_at | date: "%B %-d, %Y" }}
{{ "now" | date: "%Y-%m-%d %H:%M" }}
```

Dates are computed in UTC, without Foundation and without a time zone database:

- **`"now"` and `"today"`** stand for the render's ``FilterContext/now``: the ``RenderOptions/now`` you pass, which makes a render reproducible, or else the moment the render started.
- **Integers and strings of digits** are seconds since 1970-01-01T00:00:00Z.
- **Other strings** are read as Ruby's `Time.parse` reads the common forms: `2016-03-14`, `2016-03-14T10:15:30Z`, `2016-03-14 10:15:30.25 +05:30`, `2016/03/14`, `03/14/2016`, `3/14`, `March 14, 2016`, `14 Mar 2016`, `Mon, 14 Mar 2016 10:15:30 +0000`, `Mon Mar 14 10:15:30 UTC 2016`, `10:15`, `3pm`. A date names its month by number or by name (`March`, `Mar`, `Sept`), with the day before or after it and a year of four digits, or two (1969–2068). A time is `hh:mm`, with seconds and a fraction, and `am` or `pm` (also written `a.m.` and `p.m.`), with which an hour is read modulo 12, as Ruby reads it (`0:30 am` is 00:30, `13 pm` is 13:00). A zone is `Z`, `UTC`, `GMT`, an offset (`+05:30`, `-0800`, `+05`, `UTC+2`), or a fixed abbreviation: `EST`, `EDT`, `CST`, `CDT`, `MST`, `MDT`, `PST`, `PDT`, `AKST`, `AKDT`, `HST`, `WET`, `WEST`, `BST`, `CET`, `CEST`, `EET`, `EEST`, `MSK`, `IST` (India), `JST`, `KST`, `AWST`, `ACST`, `AEST`, `NZST`, `NZDT`. Weekday names and other words are ignored. Missing fields are taken from `now` down to the first field given (a time alone is today; a month and day are this year), and the rest start at their lowest, as in Ruby.
- **Display.** A date is shown at the offset its string named, or else at ``FilterContext/utcOffset``, the offset your application passes for the render. Without a time zone database, `%Z` is `UTC` at offset zero and empty at any other offset.
- **Anything else** (a float, `nil`, text that is not a date, a moment more than about three million years from 1970) and an empty format return the input unchanged, as Shopify does.

```swift
let context = FilterContext(now: 1_700_000_000, utcOffset: 3600)
let today = try date?.function("now", FilterArguments(positional: ["%Y-%m-%d %H:%M"]), context)
// "2023-11-14 23:13"
```

Every directive of Ruby's `Time#strftime` is supported:

| Directives | Meaning |
|---|---|
| `%Y` `%C` `%y` | year, century, year of the century |
| `%m` `%B` `%b` `%h` | month as a number, its name, its abbreviation |
| `%d` `%e` `%j` | day of the month (zero- or space-padded), day of the year |
| `%H` `%k` `%I` `%l` `%P` `%p` | hour (24- and 12-hour, zero- or space-padded), `am`/`pm`, `AM`/`PM` |
| `%M` `%S` `%L` `%N` | minute, second, milliseconds, nanoseconds (`%3N` for three digits) |
| `%z` `%:z` `%::z` `%Z` | offset as `+hhmm`, `+hh:mm`, `+hh:mm:ss`; zone name |
| `%A` `%a` `%u` `%w` | weekday name, abbreviation, number from Monday = 1, from Sunday = 0 |
| `%G` `%g` `%V` `%U` `%W` | ISO 8601 year and week; week of the year from Sunday, from Monday |
| `%s` | seconds since 1970-01-01T00:00:00Z |
| `%c` `%D` `%x` `%F` `%T` `%X` `%R` `%r` `%v` `%+` | `%a %b %e %H:%M:%S %Y`, `%m/%d/%y`, `%Y-%m-%d`, `%H:%M:%S`, `%H:%M`, `%I:%M:%S %p`, `%e-%^b-%4Y`, `%a %b %e %H:%M:%S %Z %Y` |
| `%n` `%t` `%%` | newline, tab, percent sign |

A directive takes the flags `-` (no padding), `_` (spaces), `0` (zeros), `^` (upper case) and `#` (change case), and a width: `%-d`, `%_m`, `%^B`, `%10A`. An unknown directive is written as it is. A width counts against ``LiquidLimits/maxAssignBytes`` before it is padded.

## Differences from Shopify

These behaviours differ from Shopify's on purpose. None of them is exercised by a Golden Liquid case.

- **Integer overflow is an error.** Ruby grows integers without bound; here, a sum, product or parsed integer that does not fit 64 bits throws `integer overflow`, as all integer arithmetic in the library does.
- **Decimals.** Shopify computes floats with `BigDecimal`. Here they are exact decimals of up to 18 digits, which gives the same results for the numbers templates use; beyond that, they are 64-bit floats.
- **Values are bounded.** Every value a filter builds is checked against ``LiquidLimits/maxAssignBytes``, which Shopify does not have, and a filter that reads arrays and objects nested deeper than 64 levels, to print, compare or sort them, fails with `The value nests more than 64 levels`, where Ruby recurses further.
- **Dates.** There is no time zone database: local time is ``FilterContext/utcOffset``, `%Z` names only UTC, and date strings are read in the forms listed above rather than by everything Ruby's `Date._parse` accepts.
- **Decoded bytes are text.** `base64_decode` of bytes that are not UTF-8 replaces each invalid sequence with U+FFFD, since a value is text; Ruby returns the raw bytes.
- **HTML escaping.** With ``OutputEscaping/html``, which Shopify does not have, `append`, `prepend`, `join` and `newline_to_br` escape plain text they join to safe HTML, as described above. With ``OutputEscaping/none`` they behave exactly as in Shopify.
- **Drops.** A drop without ``LiquidDrop/toLiquid()`` reads as an empty string, where Ruby prints its class name.
