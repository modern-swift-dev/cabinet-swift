import Foundation
#if canImport(Darwin)
    import Darwin
#elseif canImport(Glibc)
    import Glibc
#endif

public extension Cabinet {
    /// A path to a regular file. Construction does not create or open the file.
    struct File: Hashable, Sendable {
        public private(set) var url: URL
        public var path: String {
            url.path
        }

        public var name: String {
            url.lastPathComponent
        }

        public var parent: Directory? {
            Cabinet.parent(of: url)
        }

        public static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.path == rhs.path
        }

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

        public init(_ url: URL) throws {
            self.url = try Cabinet.checkedURL(url)
        }

        public init(_ parent: Directory, _ name: String) throws {
            url = try Cabinet.childURL(name, in: parent)
        }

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

        public func readJSON<Value: Decodable>(
            _ type: Value.Type,
            decoder: JSONDecoder = JSONDecoder()
        ) throws -> Value {
            try decoder.decode(type, from: read())
        }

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
        public mutating func move(to destination: File, policy: WritePolicy = .failIfExists) throws {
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
                let operationError: (any Swift.Error)? = switch result {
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
