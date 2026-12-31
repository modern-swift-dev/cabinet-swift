---
title: "Files and directories as values"
description: "What a Cabinet file or directory value is, how to make one, and what it does not do."
group: Learn
order: 1
---

# Files and directories as values

`Cabinet.File` and `Cabinet.Directory` describe a path. They are not open handles. Read this before the guides, because every task starts with one of these values.

## Describe a location

Making a value does not create anything on disk:

```swift
import Cabinet
import Foundation

let project = try Cabinet.Directory(URL(fileURLWithPath: "/data/project"))
let notes = try project.subdirectory(named: "notes")
let draft = try notes.file(named: "draft.txt")

print(draft.path)          // /data/project/notes/draft.txt
print(draft.name)          // draft.txt
print(draft.parent?.name ?? "")  // notes
print(draft.exists)        // false, unless something created it
```

`exists` is `true` only when the item is there and has the right kind. It is `false` for a directory that you describe as a file, for a symbolic link, and when the attributes can't be read.

## Build paths from single names

`file(named:)` and `subdirectory(named:)` accept one path component. They throw `Cabinet.Error.invalidName` for an empty name, for `.` and `..`, and for a name that contains `/`, `\` or a null character. To go two levels down, call them twice.

The initializers throw `Cabinet.Error.invalidFileURL` for a URL that is not a file URL.

## Start from a system directory

| Property | Directory |
| --- | --- |
| `Cabinet.Directory.documents` | The user's Documents directory |
| `Cabinet.Directory.caches` | Caches. The system can delete its contents |
| `Cabinet.Directory.applicationSupport` | Files that the app manages for the user |
| `Cabinet.Directory.temporary` | The temporary directory of the process |

The first three are throwing properties. None of them creates the directory. In a macOS app without a sandbox, `documents` is the user's own Documents folder.

```swift
let support = try Cabinet.Directory.applicationSupport.subdirectory(named: "MyApplication")
try support.create()
let scratch = try Cabinet.Directory.temporary.subdirectory(named: "MyApplication")
```

## Compare and share values

Two values are equal when their `path` is the same text. Symbolic links are not resolved for this.

A value changes only when you [move](/docs/cabinet-swift/documentation/file-operations/#move-or-rename-a-file) the item through it. Other copies keep the old path.

The values are `Sendable`, so you can pass them between tasks. They do not lock anything. Your code must coordinate tasks and processes that change the same files.

## Paths are not a security boundary

A typed location is a convenience. It does not restrict what your process can reach. A symbolic link in the middle of a path is followed. Your app remains responsible for permissions and for access to locations that a user selects.
