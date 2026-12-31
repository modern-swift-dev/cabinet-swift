import Foundation

/// Typed, synchronous file and directory operations.
///
/// Values describe paths, not open handles. Sending a value between tasks does
/// not synchronize operations on its underlying file. Callers coordinate access.
public enum Cabinet {
    /// What to do when writing to an existing file.
    public enum WritePolicy: Sendable {
        /// Fail without changing the existing item.
        case failIfExists
        /// Atomically publish the new file contents, replacing an existing regular file.
        case replace
    }

    /// Whether directory queries descend into child directories.
    public enum Traversal: Sendable {
        /// Only the immediate children of the directory.
        case shallow
        /// All descendants. Symbolic links are not followed.
        case recursive
    }

    /// Errors specific to Cabinet. Foundation errors retain their underlying details.
    public enum Error: Swift.Error, Sendable {
        /// The URL is not a file URL, or its path contains a null character.
        case invalidFileURL(URL)
        /// A child name is empty, `.` or `..`, or contains `/`, `\` or a null character.
        case invalidName(String)
        /// The item at the URL is not a regular file, for example a directory or a symbolic link.
        /// A missing item throws a Foundation error instead.
        case expectedFile(URL)
        /// The item at the URL is not a directory. A symbolic link to a directory counts as not one.
        /// A missing item throws a Foundation error instead.
        case expectedDirectory(URL)
        /// The directory is one that Cabinet does not remove, clear or move, such as `/`, the home
        /// directory, the temporary directory, Documents or Caches.
        case protectedDirectory(URL)
        /// The source and destination of an operation are the same item: the same path after resolving
        /// symbolic links or, for files, two hard links to one file. Moving a file to a name that
        /// differs only in letter case is allowed.
        case sameLocation(URL)
        /// Staged data could not be removed; includes an earlier operation failure, if any.
        case cleanupFailed(URL, operation: any Swift.Error?, cleanup: any Swift.Error)
    }

    /// A snapshot of filesystem metadata. Missing attributes remain unavailable.
    public struct Metadata: Sendable {
        /// The size in bytes that the filesystem reports. For a directory this does not include its
        /// contents; use ``Cabinet/Directory/totalSize(_:)``.
        public let size: UInt64?
        /// When the item was created, or `nil` when unavailable.
        public let creationDate: Date?
        /// When the contents last changed, or `nil` when unavailable.
        public let modificationDate: Date?
        /// When the contents were last accessed, or `nil` when unavailable. Filesystems do not have to
        /// update it on every read.
        public let accessDate: Date?
        /// When the metadata, such as permissions, last changed, or `nil` when unavailable.
        public let metadataChangeDate: Date?
    }
}

extension Cabinet {
    static func checkedURL(_ url: URL) throws -> URL {
        guard url.isFileURL, !url.path.contains("\0") else {
            throw Error.invalidFileURL(url)
        }
        return url.standardizedFileURL
    }

    static func childURL(_ name: String, in directory: Directory) throws -> URL {
        guard !name.isEmpty, name != ".", name != "..",
              !name.contains("/"), !name.contains("\\"), !name.contains("\0") else {
            throw Error.invalidName(name)
        }
        return directory.url.appendingPathComponent(name)
    }

    static func attributes(_ url: URL) throws -> [FileAttributeKey: Any] {
        try FileManager.default.attributesOfItem(atPath: url.path)
    }

    static func require(_ type: FileAttributeType, at url: URL) throws {
        let values = try attributes(url)
        guard values[.type] as? FileAttributeType == type else {
            if type == .typeDirectory {
                throw Error.expectedDirectory(url)
            }
            throw Error.expectedFile(url)
        }
    }

    /// Reads the current values. A URL caches the values it has read, so this reads them from a new one.
    static func resourceValues(at url: URL, forKeys keys: Set<URLResourceKey>) throws -> URLResourceValues {
        try URL(fileURLWithPath: url.path).resourceValues(forKeys: keys)
    }

    static func metadata(at url: URL) throws -> Metadata {
        let values = try attributes(url)
        let resources = try resourceValues(at: url, forKeys: [.contentAccessDateKey, .attributeModificationDateKey])
        return Metadata(
            size: (values[.size] as? NSNumber)?.uint64Value,
            creationDate: values[.creationDate] as? Date,
            modificationDate: values[.modificationDate] as? Date,
            accessDate: resources.contentAccessDate,
            metadataChangeDate: resources.attributeModificationDate
        )
    }

    static func parent(of url: URL) -> Directory? {
        let parentURL = url.deletingLastPathComponent()
        guard parentURL.path != url.path else {
            return nil
        }
        return Directory(unchecked: parentURL)
    }

    static func verifyDestination(_ url: URL) throws {
        do {
            try require(.typeRegular, at: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            // A new file is an allowed destination. Other failures propagate.
        }
    }
}
