import Cabinet
import Foundation
import Testing

@Suite("Sandboxed file management")
struct CabinetTests {
    @Test func `paths do not create items`() throws {
        try withSandbox { root in
            let directory = try root.subdirectory(named: "nested")
            let file = try directory.file(named: "settings.json")
            #expect(!directory.exists)
            #expect(!file.exists)
            #expect(file.parent == directory)
            #expect(directory.parent == root)
            #expect(file.name == "settings.json")
            #expect(directory.name == "nested")
            #expect(try root.isEmpty())
        }
    }

    @Test func `rejects non file URLs and invalid child names`() throws {
        try withSandbox { root in
            let remote = try #require(URL(string: "https://example.com/document"))
            #expect(throws: Cabinet.Error.self) { try Cabinet.File(remote) }
            #expect(throws: Cabinet.Error.self) { try Cabinet.Directory(remote) }
            for name in ["", ".", "..", "nested/file", "nested\\file", "invalid\0name"] {
                #expect(throws: Cabinet.Error.self) { try root.file(named: name) }
                #expect(throws: Cabinet.Error.self) { try root.subdirectory(named: name) }
            }
            #expect(try root.isEmpty())
        }
    }

    @Test func `encoded nul cannot overwrite prefix path`() throws {
        try withSandbox { root in
            let prefix = try root.file(named: "target")
            try prefix.write(Data("preserve".utf8))
            let encoded = try #require(URL(string: root.url.absoluteString + "/target%00suffix"))
            do {
                let file = try Cabinet.File(encoded)
                // Foundation may preserve an encoded NUL as literal percent characters.
                // That is safe only if it addresses a distinct file, not the prefix.
                try file.write(Data("new".utf8), policy: .replace)
                #expect(file.path != prefix.path)
            } catch Cabinet.Error.invalidFileURL {
                // A URL whose filesystem path contains a real NUL must be rejected.
            }
            #expect(try prefix.read() == Data("preserve".utf8))
        }
    }

    @Test func `hard linked file cannot replace itself through alias`() throws {
        try withSandbox { root in
            var source = try root.file(named: "source")
            let alias = try root.file(named: "alias")
            try source.write(Data([1, 2]))
            try FileManager.default.linkItem(at: source.url, to: alias.url)
            let original = source
            #expect(throws: Cabinet.Error.self) { try source.copy(to: alias, policy: .replace) }
            #expect(throws: Cabinet.Error.self) { try source.move(to: alias, policy: .replace) }
            #expect(source == original)
            #expect(try source.read() == Data([1, 2]))
            #expect(try alias.read() == Data([1, 2]))
        }
    }

    @Test func `writes reads replaces and removes file`() throws {
        try withSandbox { root in
            let file = try root.file(named: "sample.bin")
            let original = Data([0, 1, 2, 255])
            try file.write(original)
            #expect(file.exists)
            #expect(try file.read() == original)
            #expect(try file.metadata().size == UInt64(original.count))
            #expect(try file.metadata().modificationDate != nil)
            #expect(throws: (any Error).self) { try file.write(Data([9])) }
            #expect(try file.read() == original)
            try file.write(Data([7, 8]), policy: .replace)
            #expect(try file.read() == Data([7, 8]))
            try file.remove()
            #expect(!file.exists)
            #expect(try root.isEmpty())
        }
    }

    @Test func `missing items and wrong kinds throw`() throws {
        try withSandbox { root in
            let file = try root.file(named: "missing")
            #expect(throws: (any Error).self) { try file.read() }
            #expect(throws: (any Error).self) { try file.metadata() }
            #expect(throws: (any Error).self) { try file.remove() }
            let directory = try root.subdirectory(named: "absent")
            #expect(throws: (any Error).self) { try directory.files() }
            #expect(throws: (any Error).self) { try directory.subdirectories() }
            #expect(throws: (any Error).self) { try directory.metadata() }
            #expect(throws: (any Error).self) { try directory.isEmpty() }
            #expect(throws: (any Error).self) { try directory.clear() }
            #expect(throws: (any Error).self) { try directory.remove() }
            let noParentFile = try directory.file(named: "child")
            #expect(throws: (any Error).self) { try noParentFile.write(Data([1])) }
            #expect(!directory.exists)
            let directoryAsFile = try Cabinet.File(root.url)
            #expect(!directoryAsFile.exists)
            #expect(throws: Cabinet.Error.self) { try directoryAsFile.read() }
            #expect(throws: Cabinet.Error.self) { try directoryAsFile.write(Data(), policy: .replace) }
            try file.write(Data([1]))
            let fileAsDirectory = try Cabinet.Directory(file.url)
            #expect(!fileAsDirectory.exists)
            #expect(throws: Cabinet.Error.self) { try fileAsDirectory.files() }
            #expect(try file.read() == Data([1]))
        }
    }

    @Test func `json round trip and encoding failures preserve destination`() throws {
        try withSandbox { root in
            let file = try root.file(named: "settings.json")
            let settings = Settings(label: "Café", count: 42)
            try file.writeJSON(settings)
            #expect(try file.readJSON(Settings.self) == settings)
            let original = try file.read()
            #expect(throws: EncodingFailure.self) {
                try file.writeJSON(Unencodable(), policy: .replace)
            }
            #expect(try file.read() == original)
            let absent = try root.file(named: "absent.json")
            #expect(throws: EncodingFailure.self) { try absent.writeJSON(Unencodable()) }
            #expect(!absent.exists)
            try file.write(Data("invalid json".utf8), policy: .replace)
            #expect(throws: DecodingError.self) { try file.readJSON(Settings.self) }
        }
    }

    @Test func `copy preserves source and rejects collisions`() throws {
        try withSandbox { root in
            let source = try root.file(named: "source")
            let target = try root.file(named: "target")
            let copy = try root.file(named: "copy")
            try source.write(Data([1, 2]))
            try target.write(Data([9]))
            try source.copy(to: copy)
            #expect(try copy.read() == Data([1, 2]))
            #expect(try source.read() == Data([1, 2]))
            #expect(throws: (any Error).self) { try source.copy(to: target) }
            #expect(try target.read() == Data([9]))
            try source.copy(to: target, policy: .replace)
            #expect(try target.read() == Data([1, 2]))
            #expect(throws: Cabinet.Error.self) { try source.copy(to: source) }
            #expect(try source.read() == Data([1, 2]))
        }
    }

    @Test func `move updates value only after success`() throws {
        try withSandbox { root in
            var source = try root.file(named: "source")
            let original = source
            let target = try root.file(named: "target")
            try source.write(Data([1, 2]))
            try target.write(Data([9]))
            #expect(throws: (any Error).self) { try source.move(to: target) }
            #expect(source == original)
            #expect(try source.read() == Data([1, 2]))
            #expect(try target.read() == Data([9]))
            #expect(throws: Cabinet.Error.self) { try source.move(to: original, policy: .replace) }
            #expect(try source.read() == Data([1, 2]))
            try source.move(to: target, policy: .replace)
            #expect(source == target)
            #expect(!original.exists)
            #expect(try source.read() == Data([1, 2]))
            let final = try root.file(named: "final")
            try source.move(to: final)
            #expect(source == final)
            #expect(!target.exists)
            #expect(try final.read() == Data([1, 2]))
        }
    }

    @Test func `move changes only the letter case of a name`() throws {
        try withSandbox { root in
            for policy in [Cabinet.WritePolicy.failIfExists, .replace] {
                var file = try root.file(named: "notes.txt")
                try file.write(Data([1]))
                let destination = try root.file(named: "Notes.TXT")

                try file.move(to: destination, policy: policy)

                #expect(file.name == "Notes.TXT")
                #expect(try FileManager.default.contentsOfDirectory(atPath: root.path) == ["Notes.TXT"])
                #expect(try file.read() == Data([1]))
                try file.remove()
            }
        }
    }

    @Test func `move and copy to a case variant keep the only file`() throws {
        try withSandbox { root in
            var file = try root.file(named: "notes.txt")
            try file.write(Data([1]))
            let variant = try root.file(named: "NOTES.txt")
            // On a volume that distinguishes case, the variant is another file.
            guard variant.exists else {
                return
            }
            #expect(throws: Cabinet.Error.self) { try file.copy(to: variant, policy: .replace) }
            // The file already has the name of the destination.
            var renamed = variant
            #expect(throws: Cabinet.Error.self) { try renamed.move(to: file, policy: .replace) }
            #expect(try file.read() == Data([1]))
            try file.move(to: variant)
            #expect(try FileManager.default.contentsOfDirectory(atPath: root.path) == ["NOTES.txt"])
        }
    }

    #if canImport(Darwin)
        @Test @MainActor func `a file value reads the metadata of a replaced file`() throws {
            try withSandbox { root in
                let file = try root.file(named: "data")
                try file.write(Data([1]))
                try file.setExcludedFromBackup(true)
                #expect(try file.excludedFromBackup)
                let before = try #require(try file.metadata().metadataChangeDate)
                Thread.sleep(forTimeInterval: 0.02)

                try file.write(Data([1, 2]), policy: .replace)

                #expect(try file.excludedFromBackup == false)
                #expect(try #require(try file.metadata().metadataChangeDate) > before)
            }
        }
    #endif

    @Test func `failed move leaves source and existing directory intact`() throws {
        try withSandbox { root in
            var source = try root.file(named: "source")
            let original = source
            try source.write(Data([1, 2]))
            let absentParent = try root.subdirectory(named: "absent")
            let unreachable = try absentParent.file(named: "target")
            #expect(throws: (any Error).self) { try source.move(to: unreachable, policy: .replace) }
            #expect(source == original)
            #expect(try source.read() == Data([1, 2]))
            let directory = try root.subdirectory(named: "existing-directory")
            try directory.create()
            let sentinel = try directory.file(named: "sentinel")
            try sentinel.write(Data([9]))
            let target = try Cabinet.File(directory.url)
            #expect(throws: Cabinet.Error.self) { try source.move(to: target, policy: .replace) }
            #expect(source == original)
            #expect(try source.read() == Data([1, 2]))
            #expect(try sentinel.read() == Data([9]))
        }
    }

    @Test func `same file via directory alias cannot be copied or moved over itself`() throws {
        try withSandbox { root in
            let directory = try root.subdirectory(named: "directory")
            try directory.create()
            var source = try directory.file(named: "source")
            try source.write(Data([1, 2]))
            let alias = root.url.appendingPathComponent("alias", isDirectory: true)
            try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: directory.url)
            let aliasedFile = try Cabinet.File(alias.appendingPathComponent("source"))
            #expect(throws: Cabinet.Error.self) { try source.copy(to: aliasedFile, policy: .replace) }
            #expect(throws: Cabinet.Error.self) { try source.move(to: aliasedFile, policy: .replace) }
            #expect(try source.read() == Data([1, 2]))
        }
    }

    @Test func `directories create move and remove`() throws {
        try withSandbox { root in
            let parent = try root.subdirectory(named: "parent")
            var child = try parent.subdirectory(named: "child")
            try child.create()
            try child.create()
            #expect(parent.exists)
            #expect(try child.isEmpty())
            #expect(try child.metadata().modificationDate != nil)
            let original = child
            let moved = try root.subdirectory(named: "moved")
            let payload = try child.file(named: "payload")
            try payload.write(Data([3]))
            try child.move(to: moved)
            #expect(child == moved)
            #expect(!original.exists)
            #expect(try child.file(named: "payload").read() == Data([3]))
            try child.remove()
            #expect(!child.exists)
            #expect(try parent.isEmpty())
        }
    }

    @Test func `directory move never removes existing destination`() throws {
        try withSandbox { root in
            var source = try root.subdirectory(named: "source")
            let target = try root.subdirectory(named: "target")
            try source.create()
            try target.create()
            let original = source
            try source.file(named: "source-data").write(Data([1]))
            try target.file(named: "target-data").write(Data([2]))
            #expect(throws: (any Error).self) { try source.move(to: target) }
            #expect(source == original)
            #expect(try source.file(named: "source-data").read() == Data([1]))
            #expect(try target.file(named: "target-data").read() == Data([2]))
            #expect(throws: Cabinet.Error.self) { try source.move(to: original) }
            #expect(source.exists)
        }
    }

    @Test func `traversal and clear do not follow symbolic links`() throws {
        try withSandbox { root in
            let working = try root.subdirectory(named: "working")
            let sibling = try root.subdirectory(named: "sibling")
            let nested = try working.subdirectory(named: "nested")
            try nested.create()
            try sibling.create()
            let hidden = try working.file(named: ".hidden")
            let top = try working.file(named: "z.txt")
            let deep = try nested.file(named: "a.txt")
            let sentinel = try sibling.file(named: "sentinel")
            try hidden.write(Data([0]))
            try top.write(Data([1, 2]))
            try deep.write(Data([3, 4, 5]))
            try sentinel.write(Data([6, 7, 8, 9]))
            let directoryLink = working.url.appendingPathComponent("linked-directory")
            let fileLink = working.url.appendingPathComponent("linked-file")
            try FileManager.default.createSymbolicLink(at: directoryLink, withDestinationURL: sibling.url)
            try FileManager.default.createSymbolicLink(at: fileLink, withDestinationURL: sentinel.url)
            #expect(try working.files() == [hidden, top])
            #expect(try working.files(.recursive) == [hidden, deep, top])
            #expect(try working.subdirectories() == [nested])
            #expect(try working.subdirectories(.recursive) == [nested])
            #expect(try working.totalSize() == 6)
            #expect(try !working.isEmpty())
            let linkedDirectory = try Cabinet.Directory(directoryLink)
            let linkedFile = try Cabinet.File(fileLink)
            #expect(!linkedDirectory.exists)
            #expect(!linkedFile.exists)
            #expect(throws: Cabinet.Error.self) { try linkedFile.read() }
            #expect(throws: Cabinet.Error.self) { try linkedFile.write(Data(), policy: .replace) }
            #expect(throws: Cabinet.Error.self) { try linkedDirectory.clear() }
            try working.clear()
            #expect(working.exists)
            #expect(try working.isEmpty())
            #expect(try working.totalSize() == 0)
            #expect(try sentinel.read() == Data([6, 7, 8, 9]))
        }
    }
}

private struct Settings: Codable, Equatable {
    let label: String
    let count: Int
}

private enum EncodingFailure: Error {
    case intentional
}

private struct Unencodable: Encodable {
    func encode(to _: any Encoder) throws {
        throw EncodingFailure.intentional
    }
}

/// Each test owns one fresh directory. All fixtures, including symlink targets,
/// stay below that directory; cleanup also runs when a test body throws.
private func withSandbox(_ body: (Cabinet.Directory) throws -> Void) throws {
    let temporaryRoot = ProcessInfo.processInfo.environment["CABINET_TEST_ROOT"]
        .map { URL(fileURLWithPath: $0, isDirectory: true) } ?? FileManager.default.temporaryDirectory
    let sandboxURL = temporaryRoot
        .appendingPathComponent("CabinetTests-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: sandboxURL, withIntermediateDirectories: false)
    defer {
        do {
            try FileManager.default.removeItem(at: sandboxURL)
        } catch {
            Issue.record(error, "Unable to remove owned test sandbox: \(sandboxURL.path)")
        }
    }
    try body(Cabinet.Directory(sandboxURL))
}
