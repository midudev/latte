import Foundation

/// Vigila cuándo se escribió por última vez algún transcript de Claude Code.
/// Repasa las carpetas entera cada 30 s y, entre medias, solo los archivos recientes.
nonisolated final class TranscriptWatcher {
    private var directories: Set<String> = []
    private var hot: [String] = []
    private var lastScan = Date.distantPast

    func reset() {
        directories = []
        hot = []
        lastScan = .distantPast
    }

    /// Segundos desde la última escritura (`nil` si no hay transcripts que mirar).
    func secondsSinceLastWrite(in configDirectories: Set<String>) -> TimeInterval? {
        let now = Date()
        if configDirectories != directories || now.timeIntervalSince(lastScan) > 30 {
            directories = configDirectories
            lastScan = now
            hot = Self.scan(configDirectories, newerThan: now.addingTimeInterval(-6 * 3600))
        }
        guard !hot.isEmpty else { return nil }
        let newest = hot.compactMap(Self.modificationDate).max()
        return newest.map { max(0, now.timeIntervalSince($0)) }
    }

    /// `<config>/projects/<proyecto>/<sesión>.jsonl` modificados después de `date`.
    private static func scan(_ configDirectories: Set<String>, newerThan date: Date) -> [String] {
        let files = FileManager.default
        var result: [String] = []
        for config in configDirectories {
            let projects = (config as NSString).appendingPathComponent("projects")
            guard let folders = try? files.contentsOfDirectory(atPath: projects) else { continue }
            for folder in folders {
                let path = (projects as NSString).appendingPathComponent(folder)
                guard let names = try? files.contentsOfDirectory(atPath: path) else { continue }
                for name in names where name.hasSuffix(".jsonl") {
                    let file = (path as NSString).appendingPathComponent(name)
                    if let modified = modificationDate(file), modified > date { result.append(file) }
                }
            }
        }
        return result
    }

    private static func modificationDate(_ path: String) -> Date? {
        var info = stat()
        guard stat(path, &info) == 0 else { return nil }
        let time = info.st_mtimespec
        return Date(timeIntervalSince1970: TimeInterval(time.tv_sec) + TimeInterval(time.tv_nsec) / 1e9)
    }
}
