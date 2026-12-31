---
title: "Create and extract ZIP archives"
description: "Compress a directory or files into a ZIP archive, and extract an archive into a new directory."
group: Guides
order: 5
---

# Create and extract ZIP archives

Use `CabinetZip` to pack files for export or backup, and to unpack an archive. It is a separate product: [add it to your target](/docs/cabinet-swift/documentation/getting-started/#add-the-package) and import it. The samples on this page use these values:

```swift
import Cabinet
import CabinetZip
import Foundation

let root = Cabinet.Directory.temporary
let project = try root.subdirectory(named: "Project")
try project.create()
let readme = try project.file(named: "readme.txt")
try readme.write(Data("Hello".utf8), policy: .replace)
let archive = try root.file(named: "project.zip")
```

## Compress a directory

```swift
try project.zip(to: archive, policy: .replace)
```

The archive holds the contents of the directory, not a folder with its name. It includes subdirectories, empty ones too, and hidden files.

The archive must be outside the directory that you compress. Otherwise the call throws `CabinetZipError.destinationInsideSource`.

Pass `mode: .shallow` to include only the files directly in the directory:

```swift
try project.zip(to: archive, mode: .shallow, policy: .replace)
```

## Compress files

Compress one file, or a collection of files:

```swift
try readme.zip(to: root.file(named: "readme.zip"), policy: .replace)

let license = try project.file(named: "license.txt")
try license.write(Data("MIT".utf8), policy: .replace)
try [readme, license].zip(to: root.file(named: "texts.zip"), policy: .replace)
```

Each file is stored under its name, without directories. Two files with the same name throw `CabinetZipError.duplicateEntry`.

## Extract an archive

```swift
let restored = try root.subdirectory(named: "Restored-\(UUID().uuidString)")
try archive.unzip(to: restored)
```

The destination must not exist, and its parent must exist. Cabinet extracts into a temporary directory, checks each entry, and then moves the result into place. If one of these steps fails, no destination appears.

## Show progress

Pass a Foundation `Progress` to add the extraction to it as a child:

```swift
let progress = Progress(totalUnitCount: 1)
try archive.unzip(
    to: root.subdirectory(named: "Imported-\(UUID().uuidString)"),
    progress: progress,
    pendingUnitCount: 1
)
```

## What is refused

- Symbolic links, when you compress and when you extract.
- Items that are not a regular file or a directory, when you compress.
- Names with `\` or `:`, when you compress and when you extract. A file such as `10:30.txt` can't be archived.
- Entries with an absolute path, or with `.`, `..`, or empty path components, when you extract.

## Limits

- There is no limit on the extracted size or the number of entries. For archives that you don't trust, enforce your own limits.
- Creating an archive loads the finished ZIP data into memory before it writes the destination.
- Other changes to the source files or to the destination folders during an operation are not detected.

The [CabinetZip reference](/docs/cabinet-swift/api/cabinet-zip/documentation/cabinetzip/) describes progress and cleanup in detail. [Errors](/docs/cabinet-swift/documentation/errors/) lists what these calls throw.
