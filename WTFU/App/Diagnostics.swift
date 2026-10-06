import Foundation

/// Append-only on-device trace (Application Support/diagnostics.log), pulled with `xcrun devicectl … appDataContainer`.
/// Records alarm state changes, syncs, intents and wake-flow steps so device-only bugs can be reconstructed.
enum Diagnostics {
    static let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("diagnostics.log")
    private static let queue = DispatchQueue(label: "au.kranz.wtfu.diagnostics")
    private static let maxBytes = 512 * 1024

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return f
    }()

    static func log(_ message: String) {
        let line = Data("\(formatter.string(from: .now))  \(message)\n".utf8)
        queue.async {
            if !FileManager.default.fileExists(atPath: url.path) {
                try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                FileManager.default.createFile(atPath: url.path, contents: nil)
            }
            // Throwing APIs: a full disk drops the line instead of raising an Objective-C exception.
            guard let handle = try? FileHandle(forWritingTo: url) else { return }
            defer { try? handle.close() }
            guard let size = try? handle.seekToEnd() else { return }
            try? handle.write(contentsOf: line)
            if size > UInt64(maxBytes), let data = try? Data(contentsOf: url) {
                try? data.suffix(maxBytes / 2).write(to: url, options: .atomic)
            }
        }
    }
}

extension UUID {
    var short: String { String(uuidString.prefix(4)) }
}
