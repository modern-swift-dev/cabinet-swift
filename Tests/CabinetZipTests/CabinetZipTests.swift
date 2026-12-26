import Cabinet
import CabinetZip
import Foundation
import Testing
import ZIPFoundation

@Suite("ZIP storage")
struct CabinetZipTests {
    @Test func `recursive round trip preserves data and empty directories`() throws {
        try withDirectory { root in
            let source = try root.subdirectory(named: "source")
            try source.create()
            let nested = try source.subdirectory(named: "nested")
            try nested.create()
            try nested.subdirectory(named: "empty").create()
            try source.file(named: ".hidden").write(Data("hidden".utf8))
            let data = Data((0 ..< 4096).map { UInt8($0 % 256) })
            try nested.file(named: "data.bin").write(data)
            let archive = try root.file(named: "archive.zip")
            try source.zip(to: archive)
            let output = try root.subdirectory(named: "restored")
            try archive.unzip(to: output)
            #expect(try output.subdirectory(named: "nested").file(named: "data.bin").read() == data)
            #expect(try output.subdirectory(named: "nested").subdirectory(named: "empty").exists)
            #expect(try output.file(named: ".hidden").read() == Data("hidden".utf8))
            #expect(try !output.subdirectory(named: "source").exists)
        }
    }

    @Test func `file round trip and explicit replacement`() throws {
        try withDirectory { root in
            let source = try root.file(named: "hello.txt")
            try source.write(Data("first".utf8))
            let archive = try root.file(named: "archive.zip")
            try source.zip(to: archive)
            let original = try archive.read()
            try source.write(Data("second".utf8), policy: .replace)
            #expect(throws: (any Error).self) { try source.zip(to: archive) }
            #expect(try archive.read() == original)
            try source.zip(to: archive, policy: .replace)
            let output = try root.subdirectory(named: "output")
            try archive.unzip(to: output)
            #expect(try output.file(named: "hello.txt").read() == Data("second".utf8))
        }
    }

    @Test func `empty directory round trip`() throws {
        try withDirectory { root in
            let source = try root.subdirectory(named: "empty")
            try source.create()
            let archive = try root.file(named: "empty.zip")
            try source.zip(to: archive)
            let output = try root.subdirectory(named: "output")
            try archive.unzip(to: output)
            #expect(output.exists)
            #expect(try output.files().isEmpty)
        }
    }

    @Test(arguments: ["../escaped", "nested/../../escaped", "C:/escaped", "nested\\escaped", "a/./b", "a//b"])
    func `rejects unsafe entries and cleans staging`(path: String) throws {
        try withDirectory { root in
            let archive = try root.file(named: "bad.zip")
            try makeArchive(at: archive, path: path)
            let before = try childNames(root)
            let output = try root.subdirectory(named: "output")
            #expect(throws: CabinetZipError.unsafeEntryPath(path)) {
                try archive.unzip(to: output)
            }
            #expect(!output.exists)
            #expect(try childNames(root) == before)
        }
    }

    @Test func `rejects absolute entry inside test sandbox`() throws {
        try withDirectory { root in
            let archive = try root.file(named: "bad.zip")
            let path = root.url.appendingPathComponent("escaped").path
            try makeArchive(at: archive, path: path)
            let before = try childNames(root)
            let output = try root.subdirectory(named: "output")
            #expect(throws: CabinetZipError.unsafeEntryPath(path)) { try archive.unzip(to: output) }
            #expect(try childNames(root) == before)
        }
    }

    @Test func `rejects symlink entry without publishing earlier files`() throws {
        try withDirectory { root in
            let archive = try root.file(named: "bad.zip")
            try makeArchive(at: archive, path: "link", type: .symlink)
            let before = try childNames(root)
            let output = try root.subdirectory(named: "output")
            #expect(throws: CabinetZipError.symbolicLink("link")) { try archive.unzip(to: output) }
            #expect(try childNames(root) == before)
        }
    }

    @Test func `existing extraction destination remains untouched`() throws {
        try withDirectory { root in
            let archive = try root.file(named: "archive.zip")
            try makeArchive(at: archive, path: "new.txt")
            let output = try root.subdirectory(named: "output")
            try output.create()
            let marker = try output.file(named: "existing.txt")
            try marker.write(Data("retain".utf8))
            #expect(throws: (any Error).self) { try archive.unzip(to: output) }
            #expect(try marker.read() == Data("retain".utf8))
            #expect(try childNames(output) == ["existing.txt"])
        }
    }

    @Test func `failed creation preserves previous archive`() throws {
        try withDirectory { root in
            let source = try root.subdirectory(named: "source")
            try source.create()
            try source.file(named: "first.txt").write(Data("first".utf8))
            try FileManager.default.createSymbolicLink(
                atPath: source.url.appendingPathComponent("link").path,
                withDestinationPath: "first.txt"
            )
            let archive = try root.file(named: "archive.zip")
            let original = Data("original".utf8)
            try archive.write(original)
            #expect(throws: (any Error).self) { try source.zip(to: archive, policy: .replace) }
            #expect(try archive.read() == original)
            #expect(try childNames(root) == ["archive.zip", "source"])
        }
    }

    @Test func `archive cannot be created inside source`() throws {
        try withDirectory { root in
            let archive = try root.file(named: "archive.zip")
            #expect(throws: CabinetZipError.destinationInsideSource) { try root.zip(to: archive) }
            #expect(!archive.exists)
        }
    }

    @Test func `archive cannot be created inside source through symbolic link`() throws {
        try withDirectory { root in
            let parent = try root.subdirectory(named: "parent")
            try parent.create()
            let alias = try root.subdirectory(named: "alias")
            try FileManager.default.createSymbolicLink(at: alias.url, withDestinationURL: parent.url)
            let source = try parent.subdirectory(named: "source")
            try source.create()
            let aliasedSource = try alias.subdirectory(named: "source")
            for (directory, destination) in [(source, aliasedSource), (aliasedSource, source)] {
                let archive = try destination.file(named: "archive.zip")
                #expect(throws: CabinetZipError.destinationInsideSource) { try directory.zip(to: archive) }
                #expect(!archive.exists)
            }
        }
    }

    @Test func `file cannot replace itself with archive`() throws {
        try withDirectory { root in
            let file = try root.file(named: "source.txt")
            let original = Data("retain".utf8)
            try file.write(original)
            #expect(throws: (any Error).self) { try file.zip(to: file, policy: .replace) }
            #expect(try file.read() == original)
        }
    }

    @Test func `shallow archive includes only immediate files`() throws {
        try withDirectory { root in
            let source = try root.subdirectory(named: "source")
            try source.create()
            try source.file(named: "included.txt").write(Data("yes".utf8))
            let nested = try source.subdirectory(named: "nested")
            try nested.create()
            try nested.file(named: "excluded.txt").write(Data("no".utf8))
            let archive = try root.file(named: "archive.zip")
            try source.zip(to: archive, mode: .shallow)
            let output = try root.subdirectory(named: "output")
            try archive.unzip(to: output)
            #expect(try childNames(output) == ["included.txt"])
        }
    }

    @Test func `collection round trip and duplicate rejection preserve archive`() throws {
        try withDirectory { root in
            let first = try root.file(named: "first.txt")
            let second = try root.file(named: "second.txt")
            try first.write(Data("first".utf8))
            try second.write(Data("second".utf8))
            let archive = try root.file(named: "archive.zip")
            try [first, second].zip(to: archive)
            let original = try archive.read()
            let output = try root.subdirectory(named: "output")
            try archive.unzip(to: output)
            #expect(try childNames(output) == ["first.txt", "second.txt"])
            #expect(throws: CabinetZipError.duplicateEntry("first.txt")) {
                try [first, first].zip(to: archive, policy: .replace)
            }
            #expect(try archive.read() == original)
        }
    }

    @Test func `corrupt checksum does not publish and cleans staging`() throws {
        try withDirectory { root in
            let archive = try root.file(named: "bad.zip")
            try makeArchive(at: archive, path: "file.txt")
            var bytes = try archive.read()
            let signature = Data([0x50, 0x4B, 0x01, 0x02])
            let centralHeader = try #require(bytes.range(of: signature))
            bytes[centralHeader.lowerBound + 16] ^= 0xFF
            try archive.write(bytes, policy: .replace)
            let before = try childNames(root)
            let output = try root.subdirectory(named: "output")
            #expect(throws: (any Error).self) { try archive.unzip(to: output) }
            #expect(try childNames(root) == before)
        }
    }

    @Test func `extraction progress completes only after success`() throws {
        try withDirectory { root in
            let archive = try root.file(named: "good.zip")
            try makeArchive(at: archive, path: "file.txt")
            let progress = Progress(totalUnitCount: 3)
            try archive.unzip(to: root.subdirectory(named: "output"), progress: progress, pendingUnitCount: 3)
            #expect(progress.isFinished)
            #expect(progress.fractionCompleted == 1)

            let badArchive = try root.file(named: "bad.zip")
            try makeArchive(at: badArchive, path: "../escaped")
            let failedProgress = Progress(totalUnitCount: 1)
            #expect(throws: (any Error).self) {
                try badArchive.unzip(to: root.subdirectory(named: "failed"), progress: failedProgress)
            }
            #expect(!failedProgress.isFinished)
            #expect(failedProgress.fractionCompleted < 1)
        }
    }

    private func withDirectory(_ body: (Cabinet.Directory) throws -> Void) throws {
        let temporaryRoot = ProcessInfo.processInfo.environment["CABINET_TEST_ROOT"]
            .map { URL(fileURLWithPath: $0, isDirectory: true) } ?? FileManager.default.temporaryDirectory
        let url = temporaryRoot.appendingPathComponent("CabinetZipTests-\(UUID().uuidString)")
        let directory = try Cabinet.Directory(url)
        try directory.create()
        defer {
            do {
                try FileManager.default.removeItem(at: url)
            } catch {
                Issue.record(error, "Unable to remove owned test sandbox: \(url.path)")
            }
        }
        try body(directory)
    }

    private func childNames(_ directory: Cabinet.Directory) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
    }

    private func makeArchive(at file: Cabinet.File, path: String, type: Entry.EntryType = .file) throws {
        let archive = try Archive(url: file.url, accessMode: .create)
        let data = Data("payload".utf8)
        // A successful first entry verifies that later failures discard partial extraction.
        try archive.addEntry(with: "first.txt", type: .file, uncompressedSize: Int64(data.count)) { position, size in
            data.subdata(in: Int(position) ..< Int(position) + size)
        }
        try archive.addEntry(with: path, type: type, uncompressedSize: Int64(data.count)) { position, size in
            data.subdata(in: Int(position) ..< Int(position) + size)
        }
    }
}
