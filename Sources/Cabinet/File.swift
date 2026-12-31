import Foundation
#if canImport(Darwin)
    import Darwin
#elseif canImport(Glibc)
    import Glibc
#endif

public extension Cabinet {
    /// A path to a regular file. Construction does not create or open the file.
    struct File: Hashable, Sendable {
        /// The standardized file URL. It changes when ``move(to:policy:)`` succeeds.
        public private(set) var url: URL
        /// The file system path of ``url``.
        public var path: String {
            url.path
        }

        /// The last path component, including any extension.
        public var name: String {
            url.lastPathComponent
        }

        /// The directory that contains the file, derived from the path.
        public var parent: Directory? {
            Cabinet.parent(of: url)
        }

        /// Compares ``path`` as text. Symbolic links are not resolved.
        public static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.path == rhs.path
        }

        /// Hashes ``path``.
        public func hash(into hasher: inout Hasher) {
            hasher.combine(path)
        }

        /// Whether a regular file currently exists at this path. Symlinks return false.
        public var exists: Bool {
            do {
                try Cabinet.require(.typeRegular, at: url)
                return true
            } catch { return false }
        }

        /// Creates a file location from a file URL, which is standardized. Nothing is created on disk.
        ///
        /// - throws: ``Cabinet/Error/invalidFileURL(_:)``.
        public init(_ url: URL) throws {
            self.url = try Cabinet.checkedURL(url)
        }

        /// Creates the location of a file in a directory. Nothing is created on disk.
        ///
        /// - parameter parent: The containing directory
        /// - parameter name: A single path component
        /// - throws: ``Cabinet/Error/invalidName(_:)``.
        public init(_ parent: Directory, _ name: String) throws {
            url = try Cabinet.childURL(name, in: parent)
        }

        /// Reads the current attributes of the file.
        ///
        /// - throws: ``Cabinet/Error/expectedFile(_:)``, or a Foundation error when the file is missing or
        ///   cannot be read.
        public func metadata() throws -> Metadata {
            try Cabinet.require(.typeRegular, at: url)
            return try Cabinet.metadata(at: url)
        }

        /// Reads an existing regular file. Missing files and read failures throw.
        public func read() throws -> Data {
            try Cabinet.require(.typeRegular, at: url)
            return try Data(contentsOf: url)
        }

        /// Writes data; the parent directory must already exist.
        ///
        /// Replacement stages data in a private sibling directory, then renames it. This
        /// is atomic visibility of a single file, not a durability or locking guarantee.
        public func write(_ data: Data, policy: WritePolicy = .failIfExists) throws {
            try Cabinet.verifyDestination(url)
            switch policy {
                case .failIfExists:
                    try data.write(to: url, options: .withoutOverwriting)
                case .replace:
                    try writeReplacement(data)
            }
        }

        /// Reads the whole file and decodes it as JSON.
        ///
        /// - parameter type: The type to decode
        /// - parameter decoder: The decoder. A plain `JSONDecoder` by default.
        /// - throws: The errors of ``read()``, or the decoding error.
        public func readJSON<Value: Decodable>(
            _ type: Value.Type,
            decoder: JSONDecoder = JSONDecoder()
        ) throws -> Value {
            try decoder.decode(type, from: read())
        }

        /// Encodes a value as JSON and writes it, as ``write(_:policy:)`` does.
        ///
        /// The value is encoded first, so an encoding failure leaves the file unchanged. The parent
        /// directory must already exist.
        ///
        /// - parameter value: The value to encode
        /// - parameter encoder: The encoder. A plain `JSONEncoder` by default.
        /// - parameter policy: What to do when the file exists
        /// - throws: The encoding error, or the errors of ``write(_:policy:)``.
        public func writeJSON(
            _ value: some Encodable,
            encoder: JSONEncoder = JSONEncoder(),
            policy: WritePolicy = .failIfExists
        ) throws {
            // Encode before touching the destination, including on failure.
            try write(encoder.encode(value), policy: policy)
        }

        /// Removes an existing regular file. A missing file throws.
        public func remove() throws {
            try Cabinet.require(.typeRegular, at: url)
            try FileManager.default.removeItem(at: url)
        }

        /// Copies contents. Metadata and extended attributes are not copied.
        public func copy(to destination: File, policy: WritePolicy = .failIfExists) throws {
            try checkDifferentLocation(destination)
            try destination.write(read(), policy: policy)
        }

        /// Moves a regular file, updating this value only after success.
        ///
        /// Replacing uses a filesystem rename; cross-volume replacement throws
        /// instead of deleting the destination. Other copies of this value retain
        /// their original path.
        ///
        /// On a volume that ignores letter case, a move can change only the case of the name.
        public mutating func move(to destination: File, policy: WritePolicy = .failIfExists) throws {
            if try isCaseVariant(destination) {
                try Self.replace(source: url, destination: destination.url)
                url = destination.url
                return
            }
            try checkDifferentLocation(destination)
            try Cabinet.require(.typeRegular, at: url)
            try Cabinet.verifyDestination(destination.url)
            switch policy {
                case .failIfExists:
                    try FileManager.default.moveItem(at: url, to: destination.url)
                case .replace:
                    try Self.replace(source: url, destination: destination.url)
            }
            url = destination.url
        }

        private func writeReplacement(_ data: Data) throws {
            let manager = FileManager.default
            let staging = url.deletingLastPathComponent()
                .appendingPathComponent(".cabinet-write-\(UUID().uuidString)", isDirectory: true)
            try manager.createDirectory(at: staging, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            let result = Result {
                let payload = staging.appendingPathComponent("contents")
                try data.write(to: payload, options: .withoutOverwriting)
                try Self.replace(source: payload, destination: url)
            }
            do {
                try manager.removeItem(at: staging)
            } catch {
                let operationError: any Swift.Error? = switch result {
                    case .success: nil
                    case let .failure(error): error
                }
                throw Error.cleanupFailed(staging, operation: operationError, cleanup: error)
            }
            try result.get()
        }

        private static func replace(source: URL, destination: URL) throws {
            let result = source.path.withCString { sourcePath in
                destination.path.withCString { destinationPath in
                    rename(sourcePath, destinationPath)
                }
            }
            guard result == 0 else {
                throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
            }
        }

        /// Whether `other` is this file under a name that differs only in letter case, on a volume
        /// that ignores case. Hard links have a directory entry each, so they are not variants.
        private func isCaseVariant(_ other: File) throws -> Bool {
            guard name != other.name, name.caseInsensitiveCompare(other.name) == .orderedSame,
                  let parent, let otherParent = other.parent,
                  parent.url.resolvingSymlinksInPath().path == otherParent.url.resolvingSymlinksInPath().path,
                  exists, other.exists else {
                return false
            }
            return try !FileManager.default.contentsOfDirectory(atPath: parent.path).contains(other.name)
        }

        private func checkDifferentLocation(_ other: File) throws {
            guard url.resolvingSymlinksInPath().standardizedFileURL != other.url.resolvingSymlinksInPath().standardizedFileURL else {
                throw Error.sameLocation(url)
            }
            let source = try Cabinet.attributes(url)
            let destination: [FileAttributeKey: Any]
            do {
                destination = try Cabinet.attributes(other.url)
            } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
                return
            }
            // POSIX rename treats two names for one inode as a successful no-op.
            // Reject the alias so a successful move always removes its old name.
            if let sourceDevice = source[.systemNumber] as? NSNumber,
               let sourceInode = source[.systemFileNumber] as? NSNumber,
               let destinationDevice = destination[.systemNumber] as? NSNumber,
               let destinationInode = destination[.systemFileNumber] as? NSNumber,
               sourceDevice == destinationDevice, sourceInode == destinationInode {
                throw Error.sameLocation(url)
            }
        }
    }
}
