import Foundation

#if canImport(Darwin)
    public extension Cabinet.File {
        /// Whether the file is excluded from backups. Read failures throw.
        var excludedFromBackup: Bool {
            get throws {
                try Cabinet.require(.typeRegular, at: url)
                return try Cabinet.resourceValues(at: url, forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup ?? false
            }
        }

        /// Sets whether the file is excluded from backups.
        ///
        /// A write with the `replace` policy creates a new file, so set this again after one.
        ///
        /// - throws: ``Cabinet/Error/expectedFile(_:)``, or a Foundation error.
        func setExcludedFromBackup(_ excluded: Bool) throws {
            try Cabinet.require(.typeRegular, at: url)
            var values = URLResourceValues()
            values.isExcludedFromBackup = excluded
            var fileURL = url
            try fileURL.setResourceValues(values)
        }

        /// File protection, where supported by the filesystem and operating system.
        var fileProtection: URLFileProtection? {
            get throws {
                try Cabinet.require(.typeRegular, at: url)
                return try Cabinet.resourceValues(at: url, forKeys: [.fileProtectionKey]).fileProtection
            }
        }

        /// Sets the file protection level. Whether it has an effect depends on the filesystem and
        /// operating system.
        ///
        /// A write with the `replace` policy creates a new file, so set this again after one.
        ///
        /// - throws: ``Cabinet/Error/expectedFile(_:)``, or a Foundation error.
        func setFileProtection(_ protection: URLFileProtection) throws {
            try Cabinet.require(.typeRegular, at: url)
            try (url as NSURL).setResourceValue(protection, forKey: .fileProtectionKey)
        }
    }
#endif
