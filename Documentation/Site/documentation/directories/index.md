---
title: "List, measure, and delete directories"
description: "Create a directory, list its files, measure its size, and clear, remove, or move it."
group: Guides
order: 3
---

# List, measure, and delete directories

Use `Cabinet.Directory` to work with a folder and what it holds. The samples on this page use these values:

```swift
import Cabinet
import Foundation

let library = try Cabinet.Directory.temporary.subdirectory(named: "Library")
```

## Create a directory

```swift
try library.create()
```

`create()` also makes the missing parent directories. It succeeds when the directory exists.

## List files and subdirectories

```swift
let files = try library.files()
let allFiles = try library.files(.recursive)
let folders = try library.subdirectories()
let isEmpty = try library.isEmpty()
```

- A list is `.shallow` by default: it holds the immediate children. `.recursive` also visits all the directories below.
- The results are sorted by path.
- Hidden files are included.
- Symbolic links are left out, and are not followed. `isEmpty()` does count them.

## Measure the size

```swift
let total = try library.totalSize()
let topLevel = try library.totalSize(.shallow)
```

`totalSize()` adds the sizes of the regular files, in bytes. Unlike the lists, it is `.recursive` by default.

## Clear or remove a directory

```swift
try library.clear()   // deletes the contents
try library.remove()  // deletes the directory too
```

Both delete symbolic links themselves, never what they point to.

`remove()`, `clear()`, and `move(to:)` throw `Cabinet.Error.protectedDirectory` for:

- `/`, `/System`, `/Library`, `/Users`, `/Applications`, and `/Volumes`
- the home directory
- the temporary, Documents, Caches, and Application Support directories

The protection covers these directories, not the directories inside them.

## Move or rename a directory

```swift
let source = try Cabinet.Directory.temporary.subdirectory(named: "Inbox")
try source.create()

var inbox = source
try inbox.move(to: Cabinet.Directory.temporary.subdirectory(named: "Archive-\(UUID().uuidString)"))
```

The destination must not exist, and its parent must exist. Cabinet never replaces or merges a directory.

## See also

- [Overwriting and failures](/docs/cabinet-swift/documentation/overwriting-and-failures/#failed-operations): what a failed `clear()` leaves behind.
- [Read metadata and protect files](/docs/cabinet-swift/documentation/metadata/)
