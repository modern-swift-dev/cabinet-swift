---
title: "Read, write, copy, and move files"
description: "Write and read the contents of a file, copy it, rename or move it, and delete it."
group: Guides
order: 1
---

<a id="handle-file-changes-explicitly"></a>

# Read, write, copy, and move files

Use `Cabinet.File` for the contents of one regular file. The samples on this page use these values:

```swift
import Cabinet
import Foundation

let folder = try Cabinet.Directory.temporary.subdirectory(named: "Drafts")
try folder.create()

var draft = try folder.file(named: "draft.txt")
let backup = try folder.file(named: "draft.backup.txt")
let final = try folder.file(named: "final.txt")
```

<a id="choose-a-write-policy"></a>

## Write and read

```swift
try draft.write(Data("First version".utf8), policy: .replace)
let contents = try draft.read()
```

The parent directory must exist. `write` does not create it.

A write fails if the file exists, unless you pass `.replace`. [Overwriting and failures](/docs/cabinet-swift/documentation/overwriting-and-failures/) says what a replacement keeps.

## Copy a file

```swift
try draft.copy(to: backup, policy: .replace)
```

`copy` copies the contents only, not the permissions or extended attributes. It reads the whole file into memory.

## Move or rename a file

`move(to:)` takes the whole destination: a `Cabinet.File`, not a directory. It changes the value, so declare it with `var`:

```swift
try draft.move(to: final, policy: .replace)
print(draft.name) // final.txt
```

To move a file into another directory, keep its name: `try draft.move(to: otherFolder.file(named: draft.name))`.

On a volume that ignores letter case, which is the default on macOS, you can't change only the case of a name. `move(to:)` throws `Cabinet.Error.sameLocation`.

## Delete a file

```swift
if backup.exists {
    try backup.remove()
}
```

`remove()` deletes only a regular file. It throws when the file is missing.

<a id="propagate-failures"></a>

## Failures

Each method throws. A missing file is an error, not an empty result. See [Errors](/docs/cabinet-swift/documentation/errors/). All I/O is synchronous, so run large or slow operations away from the main thread.

## Related

- <a id="enumerate-and-move"></a>[List, measure, and delete directories](/docs/cabinet-swift/documentation/directories/)
- [Save Codable values as JSON](/docs/cabinet-swift/documentation/json/)
- [Read metadata and protect files](/docs/cabinet-swift/documentation/metadata/)
- <a id="create-and-extract-an-archive"></a>[Create and extract ZIP archives](/docs/cabinet-swift/documentation/archives/)
- <a id="migrate-from-swiftlibs"></a>[Migrate from SwiftLibs](/docs/cabinet-swift/documentation/migrating-from-swiftlibs/)
