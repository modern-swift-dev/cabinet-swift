---
title: "Cabinet"
description: "Read and write local files and directories in Swift, with typed locations and no silent overwrites."
---

<a id="give-your-files"></a>
<a id="give-your-files-a-place-to-belong"></a>

Foundation describes files and directories with the same `URL` type, and `Data.write(to:)` replaces an existing file without a question. An app that stores documents or settings needs to know which of the two it has, and when a write destroys what was there.

Cabinet gives files and directories separate types. A write fails when the file exists, unless you ask to replace it. A failed operation throws.

```swift
import Cabinet
import Foundation

let directory = try Cabinet.Directory.applicationSupport
    .subdirectory(named: "MyApplication")
try directory.create()

let file = try directory.file(named: "greeting.txt")
try file.write(Data("Hello from Cabinet".utf8), policy: .replace)
let contents = try file.read()
```

The optional `CabinetZip` product creates and extracts ZIP archives.

## When not to use it

- **The files are large.** `read()` and `copy(to:)` hold the whole file in memory.
- **You read or write a part of a file.** Cabinet has no streaming and no append. Use `FileHandle`.
- **Several processes write the same files.** Cabinet does not lock or coordinate them. Use `NSFileCoordinator`, or a database.
- **You need asynchronous I/O.** Every operation blocks the calling thread.
- **You need to work with symbolic links.** Cabinet does not follow a link to a file or a directory.

## Compared with FileManager and Data

| | `FileManager` and `Data` | Cabinet |
| --- | --- | --- |
| Files and directories | Both are a `URL` or a path | [`Cabinet.File` and `Cabinet.Directory`](/docs/cabinet-swift/documentation/typed-locations/) |
| Write over an existing file | `Data.write(to:)` replaces it | Fails, unless you pass `.replace` |
| Replace a file atomically | Pass `.atomic` | Pass `.replace` |
| A child name such as `../secret` | Accepted | Rejected |
| List a directory | Files, directories, and links together | `files()` or `subdirectories()`, sorted by path |
| Delete | `removeItem` deletes what is there | A file method deletes only a file. Common system directories are protected |
| JSON | Encode, then write | `writeJSON` and `readJSON` |
| ZIP archives | Not part of `FileManager` | `CabinetZip` |

<a id="make-overwrite-behavior-explicit"></a>
<a id="keep-locations-typed"></a>
<a id="save-structured-values"></a>
<a id="add-archives-when-needed"></a>
<a id="know-how-operations-fail"></a>

## Next steps

- [Get started](/docs/cabinet-swift/documentation/getting-started/): add the package and save a first value.
- [Overwriting and failures](/docs/cabinet-swift/documentation/overwriting-and-failures/): what a write keeps, replaces, and throws.
- [Read, write, copy, and move files](/docs/cabinet-swift/documentation/file-operations/): the task you will do most.
- [Create and extract ZIP archives](/docs/cabinet-swift/documentation/archives/).
