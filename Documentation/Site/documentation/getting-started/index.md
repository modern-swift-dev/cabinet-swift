---
title: "Getting started"
description: "Add Cabinet to a package and save a Codable value to a file."
group: Start
---

<a id="your-first-file"></a>

# Getting started

Add the package, create a directory, and save a value in a file.

## Add the package

Add the package to your dependencies, or enter the repository URL in Xcode's package dependency dialog:

```swift title="Package.swift"
.package(url: "https://github.com/modern-swift-dev/cabinet-swift.git", from: "{{version}}")
```

Add the `Cabinet` product to your target:

```swift title="Package.swift"
.product(name: "Cabinet", package: "cabinet-swift")
```

For [ZIP archives](/docs/cabinet-swift/documentation/archives/), also add the `CabinetZip` product.

<a id="create-a-directory-and-save-json"></a>

## Save a value

```swift
import Cabinet
import Foundation

struct Preferences: Codable {
    var showsHiddenFiles: Bool
}

let directory = try Cabinet.Directory.applicationSupport
    .subdirectory(named: "MyApplication")
try directory.create()

let file = try directory.file(named: "preferences.json")
try file.writeJSON(Preferences(showsHiddenFiles: false), policy: .replace)

let preferences = try file.readJSON(Preferences.self)
```

`subdirectory(named:)` and `file(named:)` only describe a location. Call `create()` before you write into a new directory.

This write passes `.replace`, because saved preferences must update the previous file. Without it, the second save throws.

## Work with existing URLs

Make a `Cabinet.File` or a `Cabinet.Directory` from a file URL:

```swift
let existing = try Cabinet.File(URL(fileURLWithPath: "/path/to/preferences.json"))
if existing.exists {
    let saved = try existing.readJSON(Preferences.self)
    print(saved.showsHiddenFiles)
}
```

<a id="choose-the-next-guide"></a>

## Next steps

- [Files and directories as values](/docs/cabinet-swift/documentation/typed-locations/)
- [Overwriting and failures](/docs/cabinet-swift/documentation/overwriting-and-failures/)
- [Save Codable values as JSON](/docs/cabinet-swift/documentation/json/)
