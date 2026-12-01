import Foundation

/// Folders of deleted profiles, removed before Chromium starts (it keeps a loaded
/// profile's files open for the rest of the session).
enum ProfileCleanup {
    private static var file: JSONStore<[String]> { JSONStore("deleted-profiles.json") }

    static func schedule(_ directoryName: String) {
        file.saveNow(Array(Set(file.load(or: { [] }) + [directoryName])))
    }

    /// Told each folder name removed (WebKit's data for that profile goes too).
    nonisolated(unsafe) static var removed: ((String) -> Void)?

    /// Call before Chromium initializes.
    static func run() {
        let names = file.load(or: { [] })
        guard !names.isEmpty else { return }
        for name in names where name.hasPrefix("Profile ") {
            try? FileManager.default.removeItem(at: AppPaths.chromiumCache.appendingPathComponent(name, isDirectory: true))
            removed?(name)
        }
        file.saveNow([])
    }
}

enum AppPaths {
    static let supportDir: URL = {
        // NICHE_DATA_DIR runs a second, independent Niche (testing next to the installed one).
        // Finder launches have no shell environment. The dev bundle must still stay
        // out of the signed application's profile when opened directly.
        let folder = Bundle.main.bundleIdentifier == "com.niche.browser.dev" ? "NicheDev" : "Niche"
        let base = ProcessInfo.processInfo.environment["NICHE_DATA_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent(folder, isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }()
    static var chromiumCache: URL { supportDir.appendingPathComponent("Chromium", isDirectory: true) }
    static var favicons: URL {
        let u = supportDir.appendingPathComponent("Favicons", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    static var log: URL { supportDir.appendingPathComponent("chromium.log") }
    static func file(_ name: String) -> URL { supportDir.appendingPathComponent(name) }
}

/// Where every JSONStore encodes and writes, one file at a time and in call order. Off the
/// main thread, which is also Chromium's UI thread: encoding a 2000-entry archive.json
/// took ~30 ms there, two to four dropped frames after every tab switch.
private let persistenceQueue = DispatchQueue(label: "com.niche.browser.persistence", qos: .utility)

/// One JSON file, loaded once, saved with a short debounce. Writes are atomic
/// and the previous version is kept as `<name>.bak`, which is what Arc does
/// with its timestamped Storable*.json copies, minus the pile-up.
final class JSONStore<T: Codable> {
    let url: URL
    private var pending: DispatchWorkItem?
    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()
    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    init(_ name: String) { url = AppPaths.file(name) }

    func load(or fallback: () -> T) -> T {
        let fm = FileManager.default
        let bak = url.appendingPathExtension("bak")
        let order = JSONBackupRecovery.sources(primaryExists: fm.fileExists(atPath: url.path),
                                               backupExists: fm.fileExists(atPath: bak.path))
        for source in order {
            let candidate = source == .primary ? url : bak
            guard let data = try? Data(contentsOf: candidate) else { continue }
            do {
                let decoded = try Perf.time(.jsonLoad) { try decoder.decode(T.self, from: data) }
                if source == .backup {
                    NicheLog.fault("\(url.lastPathComponent) recovered from .bak")
                }
                return decoded
            } catch {
                if source == .primary {
                    // Corrupt primary: remove any previous .corrupt so moveItem succeeds, keep aside for forensics, then try .bak.
                    NicheLog.fault("\(url.lastPathComponent) unreadable, set aside as .corrupt: \(error)")
                    let corrupt = url.appendingPathExtension("corrupt")
                    try? fm.removeItem(at: corrupt)
                    try? fm.moveItem(at: url, to: corrupt)
                } else {
                    NicheLog.fault("\(bak.lastPathComponent) unreadable, falling back to default: \(error)")
                }
            }
        }
        return fallback()
    }

    func save(_ value: T, delay: TimeInterval = 0.4) {
        pending?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.write(value) }
        pending = item
        persistenceQueue.asyncAfter(deadline: .now() + delay, execute: item)
    }

    /// Writes before returning (quit, launch-time bookkeeping), after any write in flight.
    func saveNow(_ value: T) {
        pending?.cancel()
        pending = nil
        persistenceQueue.sync { write(value) }
    }

    private func write(_ value: T) {
        let started = Perf.now()
        defer { Perf.time(.jsonSave, ms: Perf.ms(since: started)) }
        let data: Data
        do { data = try encoder.encode(value) } catch {
            NicheLog.fault("\(url.lastPathComponent) not saved, encoding failed: \(error)")
            return
        }
        let fm = FileManager.default
        let bak = url.appendingPathExtension("bak")
        if fm.fileExists(atPath: url.path) {
            try? fm.removeItem(at: bak)
            try? fm.copyItem(at: url, to: bak)
        }
        do {
            try data.write(to: url, options: .atomic)
            Perf.count(.fileSaved, url.lastPathComponent)
        } catch {
            NicheLog.fault("\(url.lastPathComponent) not saved: \(error.localizedDescription)")
        }
    }
}
