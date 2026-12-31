---
title: "Errors"
description: "The errors that Cabinet and CabinetZip throw, and when each one happens."
group: Reference
order: 1
---

# Errors

Cabinet throws its own errors for its rules, and passes on the errors of Foundation and ZIPFoundation.

## Foundation errors

| `CocoaError` code | When |
| --- | --- |
| `.fileReadNoSuchFile` | The item that you read, list, copy, move, clear, remove, or archive is missing |
| `.fileNoSuchFile` | A write or an archive operation whose parent directory is missing |
| `.fileWriteFileExists` | The destination exists, and there is no policy to replace it |

Other errors of the system, such as missing permission, come through unchanged. If the last step of a replacement fails, such as a move to another volume, the error is an `NSError` in `NSPOSIXErrorDomain`.

`readJSON` and `writeJSON` also throw `DecodingError` and `EncodingError`.

## Cabinet.Error

| Case | When |
| --- | --- |
| `invalidFileURL` | The URL is not a file URL, or its path has a null character |
| `invalidName` | A child name is not a single path component |
| `expectedFile` | The item is not a regular file |
| `expectedDirectory` | The item is not a directory |
| `protectedDirectory` | `remove`, `clear`, or `move` of a [protected directory](/docs/cabinet-swift/documentation/directories/#clear-or-remove-a-directory) |
| `sameLocation` | The source and destination are the same item |
| `cleanupFailed` | A [temporary directory](/docs/cabinet-swift/documentation/overwriting-and-failures/#leftover-temporary-directories) could not be removed |

## CabinetZip

| Error | When |
| --- | --- |
| `CabinetZipError.unsafeEntryPath` | A path in the archive is not allowed |
| `CabinetZipError.symbolicLink` | A symbolic link in the source or the archive |
| `CabinetZipError.unsupportedFile` | The source holds something other than a file or a directory |
| `CabinetZipError.destinationInsideSource` | The archive would be inside the directory that you compress |
| `CabinetZipError.duplicateEntry` | Two files have the same name |
| `CabinetZipCleanupError` | A temporary directory could not be removed |
| `Archive.ArchiveError` of ZIPFoundation | The file is not a ZIP archive, or it is damaged |

The reference describes each case of [`Cabinet.Error`](/docs/cabinet-swift/api/cabinet/documentation/cabinet/cabinet/error/) and [`CabinetZipError`](/docs/cabinet-swift/api/cabinet-zip/documentation/cabinetzip/cabinetziperror/).

## Catch an error

```swift
import Cabinet
import Foundation

do {
    let file = try Cabinet.Directory.temporary.file(named: "missing.txt")
    let data = try file.read()
    print(data.count)
} catch Cabinet.Error.expectedFile(let url) {
    print("Not a file: \(url.path)")
} catch let error as CocoaError where error.code == .fileReadNoSuchFile {
    print("Missing")
}
```
