# ``CabinetZip``

Create ZIP archives and extract them into new directories with throwing APIs.

## Overview

Add the `CabinetZip` product when your application needs ZIP support. It extends
Cabinet's file and directory values using ZIPFoundation.

```swift
import Cabinet
import CabinetZip
import Foundation

let documents = try Cabinet.Directory(URL(fileURLWithPath: "/data/documents"))
let archive = try Cabinet.File(URL(fileURLWithPath: "/data/documents.zip"))
try documents.zip(to: archive)

let restored = try Cabinet.Directory(URL(fileURLWithPath: "/data/restored"))
try archive.unzip(to: restored)
```

Directory archives contain their contents recursively, including empty directories,
without adding a wrapper directory. File archives contain a single filename.
Pass `mode: .shallow` to archive only immediate files. Collections of `Cabinet.File`
also provide `zip(to:policy:)`; duplicate filenames are rejected.
Creation refuses existing destination files by default; pass `policy: .replace`
to replace one after the new archive has been completed. Archive destinations
must be outside the source directory.

Pass an optional Foundation `Progress` to `unzip(to:progress:pendingUnitCount:)`
to receive per-entry progress. The child progress finishes after publication and
staging cleanup succeed; failed extraction leaves it incomplete.

Extraction requires an absent destination with an existing parent. Cabinet stages
the extracted contents beside the destination and publishes only after extraction
and checksum verification succeed. Temporary staging directories are removed on
success and failure. If removal fails, ``CabinetZipCleanupError`` reports the
staging path and both the cleanup error and any earlier operation error.
Archive paths containing absolute paths, traversal components,
backslashes, or colons are rejected. Symbolic links are rejected during both
creation and extraction.

These APIs do not impose decompressed-size or entry-count limits. Applications
handling untrusted archives should enforce resource limits outside this API.
Concurrent external changes to source files or destination ancestors are outside
the guarantees of these path-based operations.

## Topics

### Errors

- ``CabinetZipError``
- ``CabinetZipCleanupError``
