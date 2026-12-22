import Foundation

public extension Cabinet {
    /// A directory path. Construction does not create the directory.
    struct Directory: Hashable, Sendable {
        /// The standardized file URL. It changes when ``move(to:)`` succeeds.
        public private(set) var url: URL
        /// The file system path of ``url``.
        public var path: String {
            url.path
        }

        /// The last path component.
        public var name: String {
            url.lastPathComponent
        }

        /// The directory that contains this one, derived from the path.
        ///
        /// On macOS, the parent of `/` is `/` itself and not `nil`. Stop there when you walk up the tree.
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

        /// Whether a directory exists here. Symbolic links return false.
        public var exists: Bool {
            do {
                try Cabinet.require(.typeDirectory, at: url)
                return true
            } catch { return false }
        }

        /// Creates a directory location from a file URL, which is standardized. Nothing is created on disk.
        ///
        /// - throws: ``Cabinet/Error/invalidFileURL(_:)``.
        public init(_ url: URL) throws {
            self.url = try Cabinet.checkedURL(url)
        }

        /// Creates the location of a child directory. Nothing is created on disk.
        ///
        /// - parameter parent: The containing directory
        /// - parameter name: A single path component
        /// - throws: ``Cabinet/Error/invalidName(_:)``.
        public init(_ parent: Directory, _ name: String) throws {
            url = try Cabinet.childURL(name, in: parent)
        }

        init(unchecked url: URL) {
            self.url = url.standardizedFileURL
        }

        /// The temporary directory that Foundation reports for the process. It cannot be removed, cleared
        /// or moved through Cabinet.
        public static var temporary: Directory {
            Directory(unchecked: FileManager.default.temporaryDirectory)
        }

        /// The Documents directory of the user domain. In an app without a sandbox, this is the user's
        /// own Documents folder. The directory is not created.
        ///
        /// - throws: A Foundation error when the system cannot locate it.
        public static var documents: Directory {
            get throws {
                try Directory(FileManager.default.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: false))
            }
        }

        /// The Caches directory of the user domain. The directory is not created. The system can delete
        /// its contents.
        ///
        /// - throws: A Foundation error when the system cannot locate it.
        public static var caches: Directory {
            get throws {
                try Directory(FileManager.default.url(for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: false))
            }
        }

        /// The Application Support directory of the user domain. The directory is not created, so call
        /// ``create()`` on your subdirectory before you write to it.
        ///
        /// - throws: A Foundation error when the system cannot locate it.
        public static var applicationSupport: Directory {
            get throws {
                try Directory(FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: false))
            }
        }

        /// Returns the location of a file in this directory. The file is not created.
        ///
        /// - throws: ``Cabinet/Error/invalidName(_:)`` when `name` is not a single path component.
        public func file(named name: String) throws -> File {
            try File(self, name)
        }

        /// Returns the location of a child directory. The directory is not created.
        ///
        /// - throws: ``Cabinet/Error/invalidName(_:)`` when `name` is not a single path component.
        public func subdirectory(named name: String) throws -> Directory {
            try Directory(self, name)
        }

        /// Creates intermediate directories. Succeeds if this directory already exists.
        public func create() throws {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            try Cabinet.require(.typeDirectory, at: url)
        }

        /// Reads the current attributes of the directory.
        ///
        /// - throws: ``Cabinet/Error/expectedDirectory(_:)``, or a Foundation error when it is missing or
        ///   cannot be read.
        public func metadata() throws -> Metadata {
            try Cabinet.require(.typeDirectory, at: url)
            return try Cabinet.metadata(at: url)
        }

        /// Lists regular files in deterministic path order, without following symlinks.
        public func files(_ mode: Traversal = .shallow) throws -> [File] {
            try entries(mode, type: .typeRegular).map { try File($0) }
        }

        /// Lists directories in deterministic path order, without following symlinks.
        public func subdirectories(_ mode: Traversal = .shallow) throws -> [Directory] {
            try entries(mode, type: .typeDirectory).map { try Directory($0) }
        }

        /// Sums regular file sizes, recursively by default; symbolic links are excluded.
        public func totalSize(_ mode: Traversal = .recursive) throws -> UInt64 {
            try files(mode).reduce(0) { result, file in
                result + (try file.metadata().size ?? 0)
            }
        }

        /// Tests whether there are any entries, including symlinks or hidden files.
        public func isEmpty() throws -> Bool {
            try Cabinet.require(.typeDirectory, at: url)
            return try FileManager.default.contentsOfDirectory(atPath: path).isEmpty
        }

        /// Removes this directory and its contents, without traversing symlink entries.
        /// Common system and application directories are protected.
        public func remove() throws {
            try checkMutable()
            try FileManager.default.removeItem(at: url)
        }

        /// Removes immediate children. Failure throws; already removed children stay removed.
        public func clear() throws {
            try checkMutable()
            for child in try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil) {
                try FileManager.default.removeItem(at: child)
            }
        }

        /// Moves to an absent destination. Existing directories are never deleted.
        public mutating func move(to destination: Directory) throws {
            try checkMutable()
            guard url.resolvingSymlinksInPath() != destination.url.resolvingSymlinksInPath() else {
                throw Error.sameLocation(url)
            }
            try FileManager.default.moveItem(at: url, to: destination.url)
            url = destination.url
        }

        private func checkMutable() throws {
            try Cabinet.require(.typeDirectory, at: url)
            let standardDirectories: [FileManager.SearchPathDirectory] = [.documentDirectory, .cachesDirectory, .applicationSupportDirectory]
            let applicationPaths = standardDirectories.flatMap {
                FileManager.default.urls(for: $0, in: .userDomainMask).map(\.path)
            }
            let protected = ["/", "/System", "/Library", "/Users", "/Applications", "/Volumes", NSHomeDirectory(), Self.temporary.path] + applicationPaths
            let canonical = url.resolvingSymlinksInPath().standardizedFileURL.path
            guard !protected.contains(where: { URL(fileURLWithPath: $0).resolvingSymlinksInPath().standardizedFileURL.path == canonical }) else {
                throw Error.protectedDirectory(url)
            }
        }

        private func entries(_ mode: Traversal, type: FileAttributeType) throws -> [URL] {
            try Cabinet.require(.typeDirectory, at: url)
            var result: [URL] = []
            var pending = [url]
            while let directory = pending.popLast() {
                for child in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
                    let childType = try Cabinet.attributes(child)[.type] as? FileAttributeType
                    if childType == type {
                        result.append(child)
                    }
                    if mode == .recursive, childType == .typeDirectory {
                        pending.append(child)
                    }
                }
            }
            return result.sorted { $0.path < $1.path }
        }
    }
}
