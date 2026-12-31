# Cabinet

Cabinet reads and writes local files and directories in Swift. Files and directories have separate types, a write does not replace a file unless you ask, and a failed operation throws. The optional `CabinetZip` product creates and extracts ZIP archives.

**[Read the documentation](https://modern-swift-dev.github.io/docs/cabinet-swift/)** for the guides and the API reference.

## Install

Add the package:

```swift title="Package.swift"
.package(url: "https://github.com/modern-swift-dev/cabinet-swift.git", from: "1.1.0")
```

Add `.product(name: "Cabinet", package: "cabinet-swift")` to your target. For ZIP archives, also add `.product(name: "CabinetZip", package: "cabinet-swift")`.

Cabinet requires Swift 6.4. It supports Linux, iOS 18, macOS 15, tvOS 18, watchOS 11, and visionOS 2 or newer.

## Use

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

Coming from SwiftLibs? See [Migrate from SwiftLibs](https://modern-swift-dev.github.io/docs/cabinet-swift/documentation/migrating-from-swiftlibs/).

## Contribute

See [CONTRIBUTING.md](CONTRIBUTING.md). Cabinet is available under the [MIT license](LICENSE).
