import Cabinet
import Foundation
import ZIPFoundation

/// Errors specific to Cabinet's conservative ZIP path and file-type rules.
public enum CabinetZipError: Error, Equatable, Sendable {
    /// An archive path is absolute, ambiguous, or contains traversal components.
    case unsafeEntryPath(String)
    /// Symbolic links cannot be archived or extracted.
    case symbolicLink(String)
    /// Only regular files and directories can be archived.
    case unsupportedFile(String)
    /// An archive destination cannot be inside the directory being archived.
    case destinationInsideSource
    /// Multiple input files have the same filename in the archive.
    case duplicateEntry(String)
}

/// A staging directory could not be removed after an operation.
public struct CabinetZipCleanupError: Error {
    /// The staging directory that was left on disk.
    public let stagingURL: URL
    /// The earlier failure of the operation, or `nil` when the operation succeeded. In that case its
    /// result is in place.
    public let operationError: (any Error)?
    /// Why the staging directory could not be removed.
    public let cleanupError: any Error
}

public extension Cabinet.File {
    /// Compresses this file into an archive containing its filename.
    ///
    /// The archive is completed in temporary storage before publication. Existing
    /// destinations are preserved unless `policy` is `.replace`.
    func zip(to destination: Cabinet.File, policy: Cabinet.WritePolicy = .failIfExists) throws {
        _ = try metadata()
        guard url.resolvingSymlinksInPath() != destination.url.resolvingSymlinksInPath() else {
            throw Cabinet.Error.sameLocation(url)
        }
        try ZipStorage.publish(to: destination, policy: policy) { archive in
            try ZipStorage.add(url, path: name, to: archive)
        }
    }

    /// Extracts an archive into a new directory.
    ///
    /// The destination must not exist. Extraction is staged beside the destination;
    /// a failed operation leaves no partially extracted destination. Absolute paths,
    /// traversal components, backslashes, and symbolic links are rejected. CRC checks
    /// are verified before the completed directory is moved into place.
    ///
    /// This operation has no decompressed-size limit. Use trusted archives when an
    /// application's available disk space cannot be independently constrained.
    func unzip(
        to destination: Cabinet.Directory,
        progress: Progress? = nil,
        pendingUnitCount: Int64 = 1
    ) throws {
        _ = try metadata()
        let manager = FileManager.default
        if manager.fileExists(atPath: destination.url.path) {
            throw CocoaError(.fileWriteFileExists, userInfo: [NSFilePathErrorKey: destination.url.path])
        }
        var extractionProgress: Progress?
        try ZipStorage.withStaging(in: destination.url.deletingLastPathComponent()) { staging in
            let payload = staging.appendingPathComponent("contents", isDirectory: true)
            try manager.createDirectory(at: payload, withIntermediateDirectories: false)
            let archive = try Archive(url: url, accessMode: .read)
            let entryCount = archive.reduce(0) { count, _ in count + 1 }
            let archiveProgress = Progress(totalUnitCount: Int64(entryCount) + 1)
            #if canImport(Darwin)
                archiveProgress.fileTotalCount = entryCount
                archiveProgress.fileOperationKind = .decompressingAfterDownloading
            #endif
            progress?.addChild(archiveProgress, withPendingUnitCount: pendingUnitCount)
            extractionProgress = archiveProgress
            var completedFiles = 0
            for entry in archive {
                try ZipStorage.validate(path: entry.path)
                guard entry.type != .symlink else {
                    throw CabinetZipError.symbolicLink(entry.path)
                }
                let output = payload.appendingPathComponent(entry.path).standardizedFileURL
                guard output.path.hasPrefix(payload.path + "/") else {
                    throw CabinetZipError.unsafeEntryPath(entry.path)
                }
                let entryProgress = Progress(totalUnitCount: archive.totalUnitCountForReading(entry))
                archiveProgress.addChild(entryProgress, withPendingUnitCount: 1)
                let checksum = try archive.extract(entry, to: output, progress: entryProgress)
                guard checksum == entry.checksum else {
                    throw Archive.ArchiveError.invalidCRC32
                }
                completedFiles += 1
                #if canImport(Darwin)
                    archiveProgress.fileCompletedCount = completedFiles
                #endif
            }
            var completed = try Cabinet.Directory(payload)
            try completed.move(to: destination)
        }
        if let extractionProgress {
            extractionProgress.completedUnitCount = extractionProgress.totalUnitCount
        }
    }
}

public extension Cabinet.Directory {
    /// Compresses this directory's contents recursively, including empty directories.
    ///
    /// Entries are relative to this directory; its own name is not a wrapper folder.
    /// Pass `.shallow` to include only immediate regular files.
    /// Symbolic links and special files are rejected. The destination must be outside
    /// the source directory, including when replacing an existing archive.
    func zip(
        to destination: Cabinet.File,
        mode: Cabinet.Traversal = .recursive,
        policy: Cabinet.WritePolicy = .failIfExists
    ) throws {
        _ = try metadata()
        let sourcePath = url.resolvingSymlinksInPath().standardizedFileURL.path
        // Symbolic links resolve only in a path that exists, and the archive usually does not yet.
        let destinationPath = destination.url.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL
            .appendingPathComponent(destination.name).path
        guard destinationPath != sourcePath, !destinationPath.hasPrefix(sourcePath == "/" ? "/" : sourcePath + "/") else {
            throw CabinetZipError.destinationInsideSource
        }
        try ZipStorage.publish(to: destination, policy: policy) { archive in
            try ZipStorage.requireSupportedType(at: url)
            if mode == .shallow {
                let children = try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
                for child in children.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) where try ZipStorage.requireSupportedType(at: child) == .typeRegular {
                    try ZipStorage.add(child, path: child.lastPathComponent, to: archive)
                }
            } else {
                try ZipStorage.addContents(of: url, prefix: "", to: archive)
            }
        }
    }
}

public extension Collection<Cabinet.File> {
    /// Compresses files at the archive root. Duplicate filenames are rejected.
    func zip(to destination: Cabinet.File, policy: Cabinet.WritePolicy = .failIfExists) throws {
        try ZipStorage.publish(to: destination, policy: policy) { archive in
            var names = Set<String>()
            for file in self {
                _ = try file.metadata()
                guard file.url.resolvingSymlinksInPath() != destination.url.resolvingSymlinksInPath() else {
                    throw Cabinet.Error.sameLocation(file.url)
                }
                guard names.insert(file.name).inserted else {
                    throw CabinetZipError.duplicateEntry(file.name)
                }
                try ZipStorage.add(file.url, path: file.name, to: archive)
            }
        }
    }
}

private enum ZipStorage {
    static func withStaging(in parent: URL, operation: (URL) throws -> Void) throws {
        let staging = try stagingDirectory(in: parent)
        let result = Result { try operation(staging) }
        do {
            try FileManager.default.removeItem(at: staging)
        } catch {
            let operationError: (any Error)? = switch result {
                case .success: nil
                case let .failure(error): error
            }
            throw CabinetZipCleanupError(stagingURL: staging, operationError: operationError, cleanupError: error)
        }
        try result.get()
    }

    static func stagingDirectory(in parent: URL) throws -> URL {
        let directory = parent.appendingPathComponent(".cabinet-zip-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: false,
            attributes: [.posixPermissions: 0o700]
        )
        return directory
    }

    static func publish(
        to destination: Cabinet.File,
        policy: Cabinet.WritePolicy,
        populate: (Archive) throws -> Void
    ) throws {
        try withStaging(in: destination.url.deletingLastPathComponent()) { staging in
            let archiveURL = staging.appendingPathComponent("archive.zip")
            // Return from this helper to close the archive before copying it.
            try createArchive(at: archiveURL, populate: populate)
            try Cabinet.File(archiveURL).copy(to: destination, policy: policy)
        }
    }

    static func createArchive(at url: URL, populate: (Archive) throws -> Void) throws {
        let archive = try Archive(url: url, accessMode: .create)
        try populate(archive)
    }

    static func validate(path: String) throws {
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        let effective = path.hasSuffix("/") ? components.dropLast() : components[...]
        guard !effective.isEmpty,
              !path.contains("\\"), !path.contains(":"), !path.contains("\0"),
              effective.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else {
            throw CabinetZipError.unsafeEntryPath(path)
        }
    }

    @discardableResult
    static func requireSupportedType(at url: URL) throws -> FileAttributeType {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard let type = attributes[.type] as? FileAttributeType else {
            throw CabinetZipError.unsupportedFile(url.path)
        }
        switch type {
            case .typeSymbolicLink: throw CabinetZipError.symbolicLink(url.path)
            case .typeRegular,
                 .typeDirectory: return type
            default: throw CabinetZipError.unsupportedFile(url.path)
        }
    }

    static func add(_ url: URL, path: String, to archive: Archive) throws {
        try validate(path: path)
        let type = try requireSupportedType(at: url)
        try archive.addEntry(with: path, fileURL: url, compressionMethod: .deflate)
        if type == .typeDirectory {
            try addContents(of: url, prefix: path + "/", to: archive)
        }
    }

    static func addContents(of directory: URL, prefix: String, to archive: Archive) throws {
        let children = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        for child in children.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            try add(child, path: prefix + child.lastPathComponent, to: archive)
        }
    }
}
