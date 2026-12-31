---
title: "Overwriting and failures"
description: "When Cabinet replaces a file, what a replacement guarantees, and what a failed operation leaves behind."
group: Learn
order: 2
---

# Overwriting and failures

Cabinet does not replace anything unless you ask for it, and it reports failures by throwing. This page says what you can rely on when a file exists, and when an operation fails.

## Choose a write policy

`Cabinet.WritePolicy` has two cases. `.failIfExists` is the default:

```swift
import Cabinet
import Foundation

let file = try Cabinet.Directory.temporary.file(named: "report.txt")

do {
    try file.write(Data("first".utf8))
} catch let error as CocoaError where error.code == .fileWriteFileExists {
    print("The file is already there. It did not change.")
}

try file.write(Data("second".utf8), policy: .replace)
```

## What each operation does with an existing destination

| Operation | By default | With `.replace` |
| --- | --- | --- |
| `write`, `writeJSON`, `copy(to:)` | Throws | Replaces the file |
| `move(to:)` of a file | Throws | Replaces the file |
| `move(to:)` of a directory | Throws | No policy. A directory is never replaced |
| `zip(to:)` | Throws | Replaces the archive, after the new one is complete |
| `unzip(to:)` | Throws | No policy. The destination must not exist |

A policy applies only to a regular file. When the destination is a directory or a symbolic link, `write`, `copy`, and `move` of a file throw.

`copy` and `move` also throw `Cabinet.Error.sameLocation` when the source and destination are the same item, through a symbolic link or a hard link too. A `move` that [changes only the letter case](/docs/cabinet-swift/documentation/file-operations/#move-or-rename-a-file) of a file name is allowed.

## What a replacement guarantees

A write with `.replace` puts the new contents in a private directory next to the file, then renames them over the file. A move with `.replace` renames the source over the destination.

- Another reader sees the old file or the new file, never a part of one.
- It does not promise that the data survives a crash or a power loss.
- It does not coordinate writers. When two write at the same time, one result stays.
- The permissions, extended attributes, [backup exclusion, and file protection](/docs/cabinet-swift/documentation/metadata/) of the old file are lost. A write gives the file new ones, and a move brings those of the source.
- A move with `.replace` to another volume throws. It does not delete the destination.

A write with `.failIfExists` goes directly to the destination. It is not atomic: another reader can see a part of the file.

## Failed operations

Each operation is separate. Cabinet has no transaction over several of them.

| Operation | After a failure |
| --- | --- |
| `write` with `.replace` | The old file is unchanged |
| `writeJSON` when encoding fails | The destination is unchanged |
| `File.move(to:)` | The value keeps its old path |
| `clear()` | The items that it already removed stay removed |
| `zip(to:)` | An archive that was there is unchanged |
| `unzip(to:)` | No destination directory appears |

A [failed cleanup](#leftover-temporary-directories) is different: the operation itself can have succeeded.

Do not use `exists` to guarantee that the next call will succeed. Another process can change the file system between the two calls. Make the call, and handle its error.

## Leftover temporary directories

Replacements and archives work in a hidden temporary directory, which Cabinet removes on success and on failure. If it can't remove it, you get an error that holds its path, the earlier error of the operation, and the reason:

- `Cabinet.Error.cleanupFailed` from a write with `.replace`, also when `zip(to:)` replaces an archive.
- `CabinetZipCleanupError` from an archive operation.

The earlier error is `nil` when the operation succeeded. Its result is then in place, and only the temporary directory is left.

See [Errors](/docs/cabinet-swift/documentation/errors/) for the other errors.
