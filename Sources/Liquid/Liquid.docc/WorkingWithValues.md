# Working with values

Build the data templates read, from Swift literals, from JSON, or from your own objects.

## Overview

A template reads ``LiquidValue``s. A value is one of:

| Case | Liquid | Notes |
|---|---|---|
| ``LiquidValue/null`` | `nil` | what a missing key reads as |
| ``LiquidValue/bool(_:)`` | `true`, `false` | |
| ``LiquidValue/int(_:)`` | `42` | arithmetic on it is checked |
| ``LiquidValue/double(_:)`` | `1.5` | |
| ``LiquidValue/string(_:)`` | `"text"` | escaped on output when the environment escapes HTML |
| ``LiquidValue/safe(_:)`` | `"<b>html</b>"` | HTML you have sanitized; never escaped again |
| ``LiquidValue/array(_:)`` | `[1, 2]` | |
| ``LiquidValue/object(_:)`` | a hash | a ``LiquidObject``, keys in insertion order |
| ``LiquidValue/range(_:)`` | `(1..5)` | a ``LiquidRange``, never materialized |
| ``LiquidValue/drop(_:)`` | an object | your own type, read key by key; see ``LiquidDrop`` |

Values are immutable and `Sendable`, so one set of data can be shared by any number of tasks.

### Build values with literals

``LiquidValue`` conforms to the string, integer, float, boolean, array and dictionary literal protocols, so nested data reads like JSON:

```swift
let globals: [String: LiquidValue] = [
    "page": [
        "title": "Installation",
        "sections": [
            ["heading": "Requirements", "slug": "requirements"],
            ["heading": "Adding the package", "slug": "adding-the-package"],
        ],
        "word_count": 640,
        "rating": 4.5,
        "published": true,
    ]
]
```

### Objects keep their order

A ``LiquidObject`` keeps keys in the order they were first inserted, which is the order a `for` loop over it sees. Equality ignores that order, as Liquid's does.

```swift
var author: LiquidObject = ["name": "Ada", "role": "editor"]
author["joined"] = 2021
author["role"] = "author"

// author.keys is ["name", "role", "joined"]
let reordered: LiquidObject = ["joined": 2021, "role": "author", "name": "Ada"]
// author == reordered
```

Assigning `nil` through the subscript removes a key.

### Ranges may be empty

A ``LiquidRange`` is what `(first..last)` evaluates to. Unlike `ClosedRange`, a range whose upper bound is below its lower bound is valid: it holds nothing.

```swift
let pages = LiquidRange(1, 10)
// pages.count is 10
let backwards = LiquidRange(5, 1)
// backwards.isEmpty is true, backwards.count is 0
```

``LiquidRange/count`` is `nil` when the number of integers does not fit an `Int`, for a range such as `(-9223372036854775808..9223372036854775807)`.

### Truthiness

In a condition, only `nil` and `false` are false. `0`, the empty string and empty collections are true, as in Shopify Liquid. ``LiquidValue/isTruthy`` gives the same answer from Swift:

```swift
let zero: LiquidValue = 0
let empty: LiquidValue = ""
// zero.isTruthy and empty.isTruthy are both true
// LiquidValue.null.isTruthy is false
```

### Read your own objects with drops

A ``LiquidDrop`` is a class a template reads key by key, so you do not convert a whole object graph up front. Drops are synchronous: a render does not wait, so a drop returns what it already holds or computes without I/O.

```swift
final class AuthorDrop: LiquidDrop {
    let name: String
    let postCount: Int

    init(name: String, postCount: Int) {
        self.name = name
        self.postCount = postCount
    }

    func value(for key: String) -> LiquidValue? {
        switch key {
        case "name": .string(name)
        case "post_count": .int(postCount)
        default: nil
        }
    }
}
```

Pass a drop wherever a value goes:

```swift
let author = LiquidValue.drop(AnyLiquidDrop(AuthorDrop(name: "Ada", postCount: 12)))
```

``AnyLiquidDrop`` boxes the drop so that ``LiquidValue`` stays `Hashable`. Two boxes are equal when they hold the same instance. A drop may also report a size, the elements a `for` loop iterates, and a plain value that stands for it; each has a default.

### Read JSON in document order

``LiquidValue/init(json:maxDepth:)-(Collection<UInt8>,_)`` reads a JSON document from its UTF-8 bytes, or from a `String`, and keeps every object's keys in the order the document writes them. Ruby's hashes keep that order, so with it a `for` loop over an object, `first`, and an object's printed form match Shopify's output:

```swift
let product = try LiquidValue(json: #"{"title": "Shirt", "price": 1999, "sizes": ["S", "M"]}"#)
let template = try Environment().parse("{% for pair in product %}{{ pair[0] }} {% endfor %}")
let keys = try template.render(["product": product])
// keys == "title price sizes "
```

A template's globals are a `[String: LiquidValue]`, so when one document holds all of them, unwrap its top-level object:

```swift
let document = try LiquidValue(json: #"{"post": {"title": "Hello", "tags": ["swift", "liquid"]}}"#)
var globals: [String: LiquidValue] = [:]
if case .object(let variables) = document {
    for (name, value) in variables {
        globals[name] = value
    }
}
let html = try Environment().parse("{{ post.title }}: {{ post.tags | join: ', ' }}").render(globals)
// html == "Hello: swift, liquid"
```

Numbers and repeated keys are read as Ruby's `JSON.parse` reads them, which is how Shopify reads the same data:

- A number written without a fraction or an exponent is an ``LiquidValue/int(_:)`` when it fits an `Int`; every other number is a ``LiquidValue/double(_:)``. So `1.0` and `1e2` are doubles, `-0` is the integer `0`, and `-0.0` keeps its sign.
- When an object repeats a key, the last value wins and the key keeps the place where it first appeared, as in a Ruby `Hash`.

The grammar is RFC 8259's, read strictly, which makes the reader stricter than Ruby's `json` gem:

- Trailing commas, comments, leading zeros, a byte order mark, unescaped control characters in strings, unknown escapes, a `\u` escape of a lone surrogate, bytes that are not UTF-8, and anything after the value are errors. A document may be a single scalar, such as `42`.
- An integer too large for an `Int` becomes the nearest `Double`: it loses precision and prints in exponent form, where Ruby keeps a `Bignum`.
- A number too large for a `Double`, such as `1e400`, is an error, where Ruby gives `Infinity`. Numbers too small for one become `0.0`.
- Arrays and objects may nest up to 128 levels, where Ruby's `max_nesting` stops at 100 by default.

A document that does not read throws ``LiquidJSONError``, with its ``LiquidJSONError/kind``, a message, and the byte offset, line and column of the problem. The initializers throw only that type:

```swift
do throws(LiquidJSONError) {
    _ = try LiquidValue(json: #"{"title": "Shirt",}"#)
} catch {
    print(error)
    // JSON syntax error at line 1, column 19 (byte 18): Expected a string key, found '}'
    print(error.offset)
    // 18
}
```

Reading never recurses and takes time linear in the document's length. It stops at the first array or object nested deeper than `maxDepth`, which is ``LiquidValue/maxSafeDecodingDepth`` (128) unless you pass a lower one; a higher one is lowered to it, because freeing, comparing, hashing and rendering a value recurse once per level. The value built takes memory proportional to the document: about 25 times its size, and up to 40 while arrays grow, for an array of one-digit numbers, the worst case, and about 5 times for typical data. Cap the size of a document you did not produce before you read it.

### Decode JSON with Codable

``LiquidValue`` is also `Decodable`. Numbers that fit an `Int` decode as ``LiquidValue/int(_:)``, other numbers as ``LiquidValue/double(_:)``.

```swift
let json = Data(#"{"page": {"title": "Installation", "word_count": 640, "rating": 4.5}}"#.utf8)
let data = try JSONDecoder().decode([String: LiquidValue].self, from: json)
```

`JSONDecoder` does not promise to list an object's keys in the order the document has them, so a decoded ``LiquidObject`` may not keep the document's order, and it reads a number such as `1.0` as an integer. It also reads numbers with Foundation's parser, which on some systems stops the process at certain numbers of 58 or more digits, where ``LiquidValue/init(json:maxDepth:)-(Collection<UInt8>,_)`` reads every number with the library's own arithmetic. Read the document with that initializer when any of these matters, and always when you did not produce the document.

### Cap the nesting of decoded data

Decoding takes one nested call per level of the document, so a hostile document nested thousands of levels deep could exhaust the stack of the thread decoding it. Decoding fails instead once arrays and objects nest deeper than ``LiquidValue/defaultMaxDecodingDepth`` (128 levels, which fits a 512 KiB stack in debug builds). Set a lower cap on the decoder's `userInfo`; a higher one is lowered to ``LiquidValue/maxSafeDecodingDepth``:

```swift
let decoder = JSONDecoder()
decoder.userInfo.liquidMaxDecodingDepth = 16

let deep = Data((String(repeating: "[", count: 20) + String(repeating: "]", count: 20)).utf8)
do {
    _ = try decoder.decode(LiquidValue.self, from: deep)
} catch DecodingError.dataCorrupted(let context) {
    print(context.debugDescription)
    // Arrays and objects are nested deeper than the limit of 16 levels
}
```

The key is `CodingUserInfoKey(rawValue: "swift-liquid.maxDecodingDepth")` holding an `Int`, for decoders configured without this module's `liquidMaxDecodingDepth` accessor.
