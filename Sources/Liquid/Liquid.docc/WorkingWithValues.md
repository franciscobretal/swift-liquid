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

### Decode JSON

``LiquidValue`` is `Decodable`. Numbers that fit an `Int` decode as ``LiquidValue/int(_:)``, other numbers as ``LiquidValue/double(_:)``.

```swift
let json = Data(#"{"page": {"title": "Installation", "word_count": 640, "rating": 4.5}}"#.utf8)
let data = try JSONDecoder().decode([String: LiquidValue].self, from: json)
```

`JSONDecoder` does not promise to list an object's keys in the order the document has them, so a decoded ``LiquidObject`` may not keep the document's order.

### Cap the nesting of decoded data

Decoding takes one nested call per level of the document, so a hostile document nested thousands of levels deep could exhaust the stack of the thread decoding it. Decoding fails instead once arrays and objects nest deeper than ``LiquidValue/defaultMaxDecodingDepth`` (128 levels, which fits a 512 KiB stack in debug builds). Set another cap on the decoder's `userInfo`:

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
