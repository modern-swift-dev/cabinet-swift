---
title: "What differs on Linux"
description: "The APIs and behaviors of Cabinet that are not the same on Linux and on Apple platforms."
group: Reference
order: 2
---

# What differs on Linux

`Cabinet` and `CabinetZip` work on Linux. Check these points when your code runs there and on Apple platforms.

| | Apple platforms | Linux |
| --- | --- | --- |
| `excludedFromBackup`, `setExcludedFromBackup(_:)` | Available | Not declared |
| `fileProtection`, `setFileProtection(_:)` | Available | Not declared |
| `metadata().metadataChangeDate` | The date | `nil` |
| File count and operation kind of the `unzip` progress | Set | Not set |
| `parent` of `/` | `/` on macOS | `nil` |
| `Directory.applicationSupport` | `Library/Application Support` | `~/.local/share` by default |
| `Directory.caches` | `Library/Caches` | `~/.cache` by default |
| `Directory.temporary` | A directory of the user or app | `/tmp` by default |

Put calls to the Apple-only methods in `#if canImport(Darwin)`:

```swift
import Cabinet
import Foundation

let file = try Cabinet.Directory.temporary.file(named: "cache.db")
try file.write(Data(), policy: .replace)

#if canImport(Darwin)
    try file.setExcludedFromBackup(true)
#endif
```

Whether two names that differ only in case are the same file depends on the volume. On a default macOS volume they are. On a typical Linux volume they are not.

When you walk up a directory tree, stop at `/` and at `nil`, so that the loop ends on both.
