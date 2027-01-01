import Foundation

/// A recorded sound. Its file is named by when it starts, so nothing else has to be saved about it.
struct SleepClip: Identifiable, Hashable, Sendable {
    let url: URL
    let start: Date
    var id: URL { url }

    init?(url: URL) {
        guard url.pathExtension == "m4a", let ms = Double(url.deletingPathExtension().lastPathComponent) else { return nil }
        self.url = url
        start = Date(timeIntervalSince1970: ms / 1000)
    }
}

/// The recorded sounds: a folder for each night, on this device only and left out of its backups.
enum SleepClips {
    static let keptFor: TimeInterval = 7 * 86_400
    static let folder = URL.applicationSupportDirectory.appending(path: "SleepClips", directoryHint: .isDirectory)

    static func folder(of night: UUID) -> URL { folder.appending(path: night.uuidString, directoryHint: .isDirectory) }

    static func clips(of night: UUID) -> [SleepClip] {
        ((try? FileManager.default.contentsOfDirectory(at: folder(of: night), includingPropertiesForKeys: nil)) ?? [])
            .compactMap(SleepClip.init).sorted { $0.start < $1.start }
    }

    static func delete(night: UUID) { try? FileManager.default.removeItem(at: folder(of: night)) }

    /// Deletes what is over 7 days old, and everything from nights that are gone.
    static func prune(nights: Set<UUID>, now: Date) {
        for url in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] {
            guard let night = UUID(uuidString: url.lastPathComponent), nights.contains(night) else {
                try? FileManager.default.removeItem(at: url)
                continue
            }
            let all = clips(of: night), old = all.filter { now.timeIntervalSince($0.start) > keptFor }
            old.forEach { try? FileManager.default.removeItem(at: $0.url) }
            if old.count == all.count { delete(night: night) }
        }
    }
}
