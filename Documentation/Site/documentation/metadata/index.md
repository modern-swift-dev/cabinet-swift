---
title: "Read metadata and protect files"
description: "Read the size and dates of an item, exclude a file from backups, and set its file protection."
group: Guides
order: 4
---

# Read metadata and protect files

Read the size and dates of a file or directory. On Apple platforms, you can also control the backup and protection of a file. The samples on this page use these values:

```swift
import Cabinet
import Foundation

let file = try Cabinet.Directory.temporary.file(named: "data.bin")
try file.write(Data([1, 2, 3]), policy: .replace)
```

## Read size and dates

```swift
let metadata = try file.metadata()
if let size = metadata.size {
    print("\(size) bytes")
}
if let changed = metadata.modificationDate {
    print("Changed \(changed)")
}
```

Every property of `Cabinet.Metadata` is optional, because a file system may not have it:

| Property | Value |
| --- | --- |
| `size` | The size in bytes. For a directory, it does not include the contents |
| `creationDate` | When the item was created |
| `modificationDate` | When the contents last changed |
| `accessDate` | When the contents were last read. File systems do not have to update it |
| `metadataChangeDate` | When the metadata, such as permissions, last changed. `nil` on [Linux](/docs/cabinet-swift/documentation/linux/) |

Directories have `metadata()` too. To measure their contents, use [`totalSize()`](/docs/cabinet-swift/documentation/directories/#measure-the-size).

## Exclude a file from backups

Exclude data that your app can download or create again. These methods exist only on Apple platforms:

```swift
#if canImport(Darwin)
    try file.setExcludedFromBackup(true)
    let excluded = try file.excludedFromBackup
#endif
```

## Set file protection

File protection limits when a file can be read, for example while the device is locked. Cabinet passes a `URLFileProtection` value to the system:

```swift
#if canImport(Darwin)
    try file.setFileProtection(.completeUnlessOpen)
    let protection = try file.fileProtection
#endif
```

Whether a level has an effect depends on the file system and the operating system. The system can also refuse a level, and then the call throws.

## Set them again after a replacement

A write or a copy with `.replace` creates a new file, without the backup exclusion and protection of the old one. Set them again after each replacement. A [move](/docs/cabinet-swift/documentation/file-operations/#move-or-rename-a-file) keeps the values of the file that you move.

## Read current values

A `Cabinet.File` value can keep the backup, protection, access date, and metadata change date that it read before. After a replacement, or a change by other code, make a new value to read them:

```swift
let current = try Cabinet.File(URL(fileURLWithPath: file.path))
```
