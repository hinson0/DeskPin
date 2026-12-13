import Foundation

enum LayoutStoreError: LocalizedError {
    case newerVersion(Int)

    var errorDescription: String? {
        switch self {
        case .newerVersion(let version):
            "layouts.json 版本为 \(version)，高于当前 DeskPin 支持的格式版本（\(LayoutLibrary.currentVersion)），请先更新 DeskPin。"
        }
    }
}

struct LayoutStore: Sendable {
    /// v2 library file (`layouts.json`).
    let fileURL: URL
    /// v1 single-layout file (`layout.json`) in the same directory. Read only
    /// for migration and left in place afterwards.
    let legacyFileURL: URL
    /// Optional upstream Realign `layouts.json` to import once on first launch.
    let realignMigrationURL: URL?

    init(fileURL: URL? = nil, realignMigrationURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
            self.realignMigrationURL = realignMigrationURL
        } else {
            let base = FileManager.default.urls(
                for: .applicationSupportDirectory,
                in: .userDomainMask
            ).first ?? FileManager.default.homeDirectoryForCurrentUser
            self.fileURL = base
                .appendingPathComponent("DeskPin", isDirectory: true)
                .appendingPathComponent("layouts.json", isDirectory: false)
            self.realignMigrationURL = realignMigrationURL ?? base
                .appendingPathComponent("Realign", isDirectory: true)
                .appendingPathComponent("layouts.json", isDirectory: false)
        }
        legacyFileURL = self.fileURL
            .deletingLastPathComponent()
            .appendingPathComponent("layout.json", isDirectory: false)
    }

    func save(_ library: LayoutLibrary) throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(library)
        try data.write(to: fileURL, options: .atomic)
    }

    /// Loads the v2 library; if absent, migrates a v1 layout or imports an
    /// existing upstream Realign `layouts.json` without modifying the source.
    /// Returns nil when no layout file exists.
    func load(builtIn: DisplayInfo?) throws -> LayoutLibrary? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let fileManager = FileManager.default

        if fileManager.fileExists(atPath: fileURL.path) {
            var library = try decodeLibrary(at: fileURL, decoder: decoder)
            if library.pruneUnattributedRecords() {
                try? save(library)
            }
            return library
        }

        if fileManager.fileExists(atPath: legacyFileURL.path) {
            let legacy: LegacyLayoutV1
            do {
                legacy = try decoder.decode(
                    LegacyLayoutV1.self,
                    from: Data(contentsOf: legacyFileURL)
                )
            } catch {
                FileHandle.standardError.write(Data(
                    "DeskPin: 忽略无法读取的旧版配置文件 \(legacyFileURL.path): \(error.localizedDescription)\n".utf8
                ))
                return nil
            }
            let anchor = builtIn ?? DisplayInfo(
                uuid: "builtin",
                name: "内建显示器",
                vendor: 0,
                model: 0,
                isBuiltIn: true,
                size: legacy.builtInSize
            )
            return LayoutLibrary(laptop: .migrated(fromV1: legacy, builtIn: anchor))
        }

        if let realignMigrationURL,
           fileManager.fileExists(atPath: realignMigrationURL.path) {
            do {
                var migrated = try decodeLibrary(at: realignMigrationURL, decoder: decoder)
                migrated.pruneUnattributedRecords()
                guard migrated.laptop != nil || !migrated.multiDisplay.isEmpty else {
                    return nil
                }
                try? save(migrated)
                return migrated
            } catch {
                FileHandle.standardError.write(Data(
                    "DeskPin: 忽略无法迁移的 Realign 配置 \(realignMigrationURL.path): \(error.localizedDescription)\n".utf8
                ))
                return nil
            }
        }

        return nil
    }

    private func decodeLibrary(at url: URL, decoder: JSONDecoder) throws -> LayoutLibrary {
        let data = try Data(contentsOf: url)
        let header = try decoder.decode(VersionHeader.self, from: data)
        if let version = header.version, version > LayoutLibrary.currentVersion {
            throw LayoutStoreError.newerVersion(version)
        }
        return try decoder.decode(LayoutLibrary.self, from: data)
    }

    private struct VersionHeader: Decodable {
        var version: Int?
    }
}
