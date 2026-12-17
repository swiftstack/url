# URL

A URL model with no dependencies beyond `ASCII` and `UniqueString`, and no
Stream layer: parsing and writing work on byte spans and owned buffers.

Everything is `~Copyable` and owns its text in `UniqueString`:

```swift
let url = try URL("/orders/42?status=open#top")

url.path                          // UniqueString("/orders/42")
url.query.value(for: nameBytes)    // UniqueString? for a query field
url.host                          // empty when there is none
url.scheme                        // .http / .https when present
```

A missing component is an empty value, not an `Optional`: pattern-matching a
`~Copyable` optional out of a borrowed URL is not supported, and an empty
component is not valid URL syntax anyway.

Writing goes the other way, into any buffer:

```swift
var output = UniqueArray<UInt8>()
url.write(to: &output)            // raw text, the inverse of parsing
let text = url.string()           // the same, as a UniqueString
url.query.write(to: &output)      // or just the percent-encoded query
```

## Package.swift

```swift
.package(url: "https://github.com/swiftstack/url.git", .branch("dev"))
```
