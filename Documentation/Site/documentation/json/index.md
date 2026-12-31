---
title: "Save Codable values as JSON"
description: "Write a Codable value to a file and read it back, with your own encoder and decoder."
group: Guides
order: 2
---

# Save Codable values as JSON

Use `writeJSON` and `readJSON` to keep a `Codable` value, such as settings or a document, in one file. The samples on this page use these declarations:

```swift
import Cabinet
import Foundation

struct Note: Codable {
    var text: String
    var changed: Date
}

let file = try Cabinet.Directory.temporary.file(named: "note.json")
let note = Note(text: "Buy milk", changed: Date())
```

## Write and read a value

```swift
try file.writeJSON(note, policy: .replace)
let saved = try file.readJSON(Note.self)
```

`writeJSON` follows the same [write policy](/docs/cabinet-swift/documentation/overwriting-and-failures/) as `write`: it fails if the file exists, unless you pass `.replace`. An [encoding error](/docs/cabinet-swift/documentation/overwriting-and-failures/#failed-operations) leaves the file as it was.

## Use your own encoder and decoder

A plain `JSONEncoder` and `JSONDecoder` are the defaults. Pass your own to choose the format of dates and keys, or to format the output:

```swift
let encoder = JSONEncoder()
encoder.dateEncodingStrategy = .iso8601
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

let decoder = JSONDecoder()
decoder.dateDecodingStrategy = .iso8601

try file.writeJSON(note, encoder: encoder, policy: .replace)
let restored = try file.readJSON(Note.self, decoder: decoder)
```

Use a decoder that matches the encoder. Otherwise `readJSON` can throw a `DecodingError`, or return a wrong value without an error: two number formats for dates look the same.

## Handle a missing or damaged file

```swift
do {
    let current = try file.readJSON(Note.self, decoder: decoder)
    print(current.text)
} catch let error as CocoaError where error.code == .fileReadNoSuchFile {
    print("Nothing saved yet")
} catch is DecodingError {
    print("The file is not a note")
}
```

## See also

- [Overwriting and failures](/docs/cabinet-swift/documentation/overwriting-and-failures/)
- [Errors](/docs/cabinet-swift/documentation/errors/)
