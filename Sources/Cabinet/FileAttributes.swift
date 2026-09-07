import Foundation

#if canImport(Darwin)
    public extension Cabinet.File {
        /// Whether the file is excluded from backups. Read failures throw.
        var excludedFromBackup: Bool {
            get throws {
                try Cabinet.require(.typeRegular, at: url)
                return try url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup ?? false
            }
        }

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
                return try url.resourceValues(forKeys: [.fileProtectionKey]).fileProtection
            }
        }

        func setFileProtection(_ protection: URLFileProtection) throws {
            try Cabinet.require(.typeRegular, at: url)
            try (url as NSURL).setResourceValue(protection, forKey: .fileProtectionKey)
        }
    }
#endif
