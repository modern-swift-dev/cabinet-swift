---
title: "Migrate from SwiftLibs"
description: "Replace the SLFileSystem product of SwiftLibs with Cabinet."
group: Guides
order: 6
---

# Migrate from SwiftLibs

Cabinet is the file management code of SwiftLibs as a package of its own. It does not depend on SwiftLibs. Read this if your code imports `SLFileSystem`.

## Change the dependency and the import

[Add Cabinet](/docs/cabinet-swift/documentation/getting-started/#add-the-package) instead of the `SLFileSystem` product, and import `Cabinet`. Where you use archives, also add and import `CabinetZip`.

## Rename the types and members

| SwiftLibs | Cabinet |
| --- | --- |
| `FileSystem.File`, `FileSystem.Directory` | `Cabinet.File`, `Cabinet.Directory` |
| `FileSystemEntry` | No common protocol |
| `init?(_:)` with a URL | `init(_:)`, which throws |
| `tempDirectory`, `cacheDirectory` | `temporary`, `caches` |
| `documentDirectory`, `applicationSupportDirectory` | `documents`, `applicationSupport` |
| `create(subdir:)`, `create(file:)` | `subdirectory(named:)` or `file(named:)`, then `create()` or `write` |
| `exist` | `exists` |
| `data` | `read()` and `write(_:policy:)` |
| `create()` of a file, which created its parent | `parent?.create()` |
| `delete()`, which returned a `Bool` | `remove()`, which throws |
| `renameTo`, `moveTo` | `move(to:)` |
| `subdirs` | `subdirectories` |
| `.deep` | `.recursive` |
| `size` | `metadata().size` of a file, `totalSize()` of a directory |
| `shallowSize` | `totalSize(.shallow)` |
| `creation`, `lastModified`, `lastAccess`, `lastMetadataUpdate` | The dates of `metadata()` |
| `isEmpty` | `isEmpty()`, which throws |
| `excludedFromBackup` setter | `setExcludedFromBackup(_:)` |
| `fileProtection` setter | `setFileProtection(_:)` |
| `zip(mode:)`, `zip()`, `zip(url:)` | `zip(to:)` |
| `unzip(destination:progress:pendingUnitCount:)` | `unzip(to:progress:pendingUnitCount:)` |

## Check the changes in behavior

The compiler points out the names that changed. It does not tell you that these work differently.

| SwiftLibs | Cabinet |
| --- | --- |
| `files()` and `subdirs()` were deep by default | Shallow by default. Pass `.recursive` |
| Many failures were logged, or returned `false`, `nil`, an empty list, or `.distantPast` | They throw. A missing metadata attribute is `nil` |
| `File(parent, name)` accepted a path such as `"a/b.txt"` | A name is one path component. A path throws `Cabinet.Error.invalidName` |
| `exist` of a file was `true` for a directory or a link | `exists` is `true` only for a regular file |
| Setting `data` replaced the file | `write` fails if the file exists. Pass `.replace` |
| `moveTo` took the new parent directory | `move(to:)` takes the whole destination |
| Moving a missing item did not move anything, and did not report it | It throws |
| `renameTo` deleted an existing destination | A file needs `policy: .replace`. A directory is never replaced |
| `zip()` and `zip(mode:)` chose the archive name, and replaced it | You choose the destination, and pass `.replace` to replace it |
| `unzip` replaced the destination directory | The destination must not exist |
| `unzip` read `\` in a path as `/` | The entry is rejected |

## Before and after

```swift
import Cabinet
import Foundation

let settings = try Cabinet.Directory.applicationSupport
    .subdirectory(named: "MyApplication")
try settings.create() // SwiftLibs: settings.create()

var current = try settings.file(named: "settings.json") // SwiftLibs: FileSystem.File(settings, "settings.json")
try current.write(Data("{}".utf8), policy: .replace) // SwiftLibs: current.data = ...

let old = try settings.file(named: "settings.old.json")
try current.move(to: old, policy: .replace) // SwiftLibs: try current.renameTo(old)

let all = try settings.files(.recursive) // SwiftLibs: settings.files()
```
