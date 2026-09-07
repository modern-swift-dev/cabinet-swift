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
        case shallow
        case recursive
    }

    /// Errors specific to Cabinet. Foundation errors retain their underlying details.
    public enum Error: Swift.Error, Sendable {
        case invalidFileURL(URL)
        case invalidName(String)
        case expectedFile(URL)
        case expectedDirectory(URL)
        case protectedDirectory(URL)
        case sameLocation(URL)
        /// Staged data could not be removed; includes an earlier operation failure, if any.
        case cleanupFailed(URL, operation: (any Swift.Error)?, cleanup: any Swift.Error)
    }

    /// A snapshot of filesystem metadata. Missing attributes remain unavailable.
    public struct Metadata: Sendable {
        public let size: UInt64?
        public let creationDate: Date?
        public let modificationDate: Date?
        public let accessDate: Date?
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

    static func metadata(at url: URL) throws -> Metadata {
        let values = try attributes(url)
        let resources = try url.resourceValues(forKeys: [.contentAccessDateKey, .attributeModificationDateKey])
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
