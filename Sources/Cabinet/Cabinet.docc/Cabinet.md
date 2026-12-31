# ``Cabinet``

Typed files and directories with explicit, throwing filesystem operations.

## Overview

Create a ``Cabinet/Directory`` or ``Cabinet/File`` from a file URL. Values describe
paths and can be sent between tasks, but do not lock the underlying filesystem.
All I/O is synchronous. Use ``Cabinet/WritePolicy`` to select whether a write
fails on collision or atomically replaces a regular file's contents.

```swift
import Cabinet
import Foundation

let folder = try Cabinet.Directory.applicationSupport.subdirectory(named: "MyApp")
try folder.create()
let file = try folder.file(named: "message.txt")
try file.write(Data("Hello".utf8), policy: .replace)
```

Constructing a path does not create it. Reads of missing files throw. Traversal
skips symbolic links; `clear()` removes links themselves rather than following
their targets. These checks are conveniences, not an operating-system sandbox:
callers must coordinate concurrent changes, including from other processes.

Replacement writes publish one complete file but do not promise crash durability.
Directory moves require an absent destination. Copying a file copies contents,
not metadata or extended attributes, and currently loads the contents in memory.

## Topics

### Locations

- ``Cabinet``
- ``Cabinet/File``
- ``Cabinet/Directory``

### Policies and metadata

- ``Cabinet/WritePolicy``
- ``Cabinet/Traversal``
- ``Cabinet/Metadata``
- ``Cabinet/Error``
